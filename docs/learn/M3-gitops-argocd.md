# M3 — GitOps với Argo CD: hiểu để tự làm lại

Công cụ: **Argo CD v3.6.7** (cài vào cluster, không cài trên máy), kubectl, Git. Lệnh cài: [docs/setup/03](../setup/03-kubernetes-kind.md) mục 3.

## 1. GitOps là gì, giải quyết vấn đề gì?
Ở M2, deploy bằng `helm upgrade` từ laptop. Vấn đề trong thực tế:
- Không biết cluster đang chạy *chính xác* phiên bản nào, ai deploy, lúc nào.
- Ai đó `kubectl edit` trên production → cluster lệch khỏi code (drift), không ai biết.
- CI phải giữ kubeconfig/quyền admin cluster → rủi ro bảo mật.

GitOps: **Git là nguồn sự thật duy nhất**. Một agent *trong* cluster (Argo CD) liên tục so sánh cluster với Git và kéo cluster về đúng trạng thái trong Git (mô hình **pull**). Deploy = commit. Rollback = `git revert`. Lịch sử deploy = `git log`.

## 2. Luồng trong TicketRush
```
 developer push code
        │
        ▼
 CI: Jenkins (M1)
   test + quét bảo mật ──► đẩy image, tag = commit SHA, vào registry localhost:5001
        │
        ▼
 Release: scripts/release-kind.sh (người bấm)
   chỉ nhận tag đã có trong registry ──► sửa tag trong values-kind.yaml ──► git commit + push
        │
        ▼
 Argo CD (trong cluster) poll Git ~3 phút
   render Helm chart (values.yaml + values-kind.yaml)
   so sánh với cluster ──► apply phần khác biệt
```
File quan trọng:
| File | Vai trò |
|---|---|
| `deploy/argocd/ticketrush-kind.yaml` | Application: repo, branch, path chart, values file, namespace đích |
| `deploy/helm/ticketrush/values-kind.yaml` | giá trị riêng môi trường kind — **chỉ** file này đổi khi release |
| `infra/registry/docker-compose.yml` | registry nội bộ: Jenkins đẩy vào, node kind kéo ra |
| `scripts/release-kind.sh` | chọn image đã qua CI rồi commit tag. **Không build** |

**Vì sao release không tự build?** Nếu build lại thì image chạy trong cụm không phải image Trivy đã quét, và cổng bảo mật của CI thành vô nghĩa. Build một lần, dùng đúng image đó ở mọi bước.

**Vì sao Jenkins không tự commit tag?** Như vậy Jenkins không cần quyền ghi vào Git hay vào cụm, và người vẫn quyết định lúc nào release (continuous delivery).

`syncPolicy.automated`:
- `prune: true` — xoá khỏi Git thì Argo CD xoá khỏi cluster.
- `selfHeal: true` — sửa tay trên cluster thì Argo CD đưa về như Git.

## 3. Kiểm thử thật (2026-12-26)
| Test | Cách làm | Kết quả |
|---|---|---|
| Self-heal | `kubectl scale deploy/booking-api --replicas=5` | sau ~10s Argo CD đưa về 2 |
| Release qua Git | `bash scripts/release-kind.sh` | cluster chạy image `eafe4bf`, revision Argo = commit `4db16c6` (mã cũ: lịch sử Git đã gộp lại ngày 2026-12-27, commit này không còn trên GitHub), smoke test PASS |
| Rollback | `git revert HEAD && git push` | cluster về image `local`; lịch sử Argo có 3 revision |
| **Từ CI tới cụm** (2026-12-28) | Jenkins xanh trên `main` → `bash scripts/release-kind.sh` | Argo CD `Synced Healthy` sau 61 s. Digest của 6 pod trùng digest Jenkins đã đẩy (`d4abdf5b…`, `b8ee48ff…`); smoke PASS; rollout 400 request, 0 lỗi |
| Tag chưa qua CI | `bash scripts/release-kind.sh deadbee` | bị từ chối, Git không đổi |
| Tiếp quản từ Helm | `helm uninstall` rồi tạo Application | PVC cũ được gắn lại, dữ liệu còn |

Xem lịch sử deploy:
```bash
kubectl -n argocd get application ticketrush-kind \
  -o jsonpath='{range .status.history[*]}{.id} {.revision} {.deployedAt}{"\n"}{end}'
```

## 4. Sự cố thật: đổi selector label khi Argo CD đang self-heal
Bối cảnh: refactor Helm chart, đổi selector từ `app: booking-api` sang `app.kubernetes.io/name: booking-api`.

1. `spec.selector` của Deployment **không sửa được** sau khi tạo → phải xoá Deployment để tạo lại.
2. Xoá Deployment ngay sau khi push → Argo CD (self-heal) **tạo lại ngay từ manifest cũ** còn trong cache (chưa kịp đọc commit mới).
3. Sync tiếp theo dùng manifest mới → patch selector lên object cũ → lỗi:
   ```
   Deployment.apps "booking-api" is invalid: spec.selector: ... field is immutable
   ```
4. Pod API cũ (label `app`) bị NetworkPolicy mới của Postgres (chọn theo `app.kubernetes.io/name`) chặn → `0/1 Ready`.

Điều tra:
```bash
kubectl -n argocd get application ticketrush-kind -o jsonpath='{.status.operationState.message}'
kubectl -n argocd get application ticketrush-kind -o jsonpath='{.status.sync.revision}'   # so với git rev-parse HEAD
```
Khắc phục: khi revision của Argo CD đã bằng HEAD, xoá Deployment lần nữa → Argo CD tạo mới với selector mới.

**Cách làm đúng trong production** (bài học):
- Tạm tắt auto-sync (`kubectl -n argocd patch application ... --type merge -p '{"spec":{"syncPolicy":{"automated":null}}}'`), hoặc
- Dùng sync option `Replace=true` / annotation `argocd.argoproj.io/sync-options: Replace=true` cho resource đó, hoặc
- Tránh đổi selector: chọn label chuẩn ngay từ đầu.

## 5. Mở giao diện Argo CD
```bash
kubectl -n argocd port-forward svc/argocd-server 8081:443
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
```
Mở https://localhost:8081 (chấp nhận cảnh báo chứng chỉ tự ký), user `admin`.

## 6. Middle DevOps cần nắm
- Push vs pull deployment, vì sao pull an toàn hơn (CI không cần quyền vào cluster).
- Tách **repo code** và **repo cấu hình** (ở đây gộp chung cho đơn giản; thực tế hay tách để CI chỉ có quyền ghi repo cấu hình).
- Secret **không** commit vào Git: dùng Sealed Secrets / External Secrets Operator (M7).
- App-of-apps / ApplicationSet khi có nhiều môi trường (dev/staging/prod).

## Tự luyện
1. Mở UI Argo CD, xem cây resource của `ticketrush-kind`.
2. Đổi `frontend.replicas` trong `values-kind.yaml` thành 3, commit, push → quan sát Argo CD.
3. Thử `kubectl -n ticketrush delete svc frontend` → Argo CD làm gì?
4. Tắt `selfHeal`, sửa tay replicas → app chuyển `OutOfSync` nhưng không tự sửa. Giải thích khác biệt.
