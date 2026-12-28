# M2 — Kubernetes: hiểu để tự làm lại

Chạy toàn bộ lab: `bash scripts/kind-up.sh` → http://ticketrush.localtest.me:8090

## 0. Bức tranh tổng thể

```
laptop:8090 ──► [control-plane] ingress-nginx ──► Service frontend ──► Pod frontend (x2, nginx)
                                                                         │ /api (DNS: booking-api)
                                                    Service booking-api ◄┘
                                                         │
                                                   Pod booking-api (x2, rải trên 2 worker)
                                                         │  NetworkPolicy: chỉ API được vào DB
                                                   Service postgres ──► StatefulSet postgres-0 ──► PVC 1Gi
```

| Thành phần | File | Notebook |
|---|---|---|
| Cluster 1 master + 2 worker | `infra/kind/cluster.yaml` | K8s elroy Bài 5 (kubeadm) |
| Deployment, RollingUpdate, PDB | `templates/booking-api/deployment.yaml`, `poddisruptionbudget.yaml` | Bài 15–17 |
| Service ClusterIP | `templates/booking-api/service.yaml`, `templates/frontend/service.yaml` | Bài 18, 21 |
| Ingress | `templates/frontend/ingress.yaml` | Bài 22 |
| ConfigMap / Secret | `templates/booking-api/configmap.yaml`, secret tạo bằng lệnh | Bài 26–27 |
| Requests/Limits | `values.yaml` | Bài 28 |
| StatefulSet + PVC | `templates/postgres/statefulset.yaml` | Bài 33–35 |
| Helm chart | `deploy/helm/ticketrush/` | Bài 36, Devops 4 Bzn Bài 24 |
| NetworkPolicy | `templates/booking-api/networkpolicy.yaml`, `templates/postgres/networkpolicy.yaml` | (notebook chỉ nhắc tên) |

## 1. kind là gì và khác kubeadm thế nào?
kind = **K**ubernetes **in** **D**ocker: mỗi "node" là 1 container chạy kubelet + containerd. Bên trong, kind **dùng chính kubeadm** để init/join (bạn sẽ thấy log `kubeadm init` khi tạo cluster). Khác biệt so với lab VMware:

| | kind | kubeadm trên VM |
|---|---|---|
| Node | container | VM thật, kernel riêng |
| CNI | kindnet (có sẵn) | tự cài Calico |
| Expose ra ngoài | `extraPortMappings` | IP VM / NodePort / MetalLB |
| Học được | object K8s, Helm, vận hành app | + cài đặt cluster, OS, mạng node |

→ Manifest/Helm chart **giống hệt** giữa hai môi trường. Khi có RAM, bạn chỉ thay bước 1–2.

## 2. Deployment & zero-downtime
Cấu hình trong `templates/booking-api/deployment.yaml` và lý do:

| Cấu hình | Tác dụng | Nếu thiếu |
|---|---|---|
| `maxUnavailable: 0, maxSurge: 1` | luôn đủ 2 pod chạy trong lúc deploy | có lúc chỉ còn 1 pod / 0 pod |
| `readinessProbe /readyz` (kiểm tra DB) | pod mới chỉ nhận traffic khi đã kết nối được DB | request vào pod chưa sẵn sàng → 502 |
| `livenessProbe /healthz` (KHÔNG kiểm tra DB) | chỉ restart khi process treo | DB chết → K8s restart toàn bộ API vô ích (cascading failure) |
| `preStop: sleep 5` | chờ ingress/kube-proxy xoá endpoint trước khi tắt | request đang bay vào pod đang tắt → lỗi |
| `topologySpreadConstraints` | 2 replica nằm trên 2 node khác nhau | 1 node chết = API chết |
| `PodDisruptionBudget minAvailable: 1` | `kubectl drain` không được đuổi pod API cuối cùng | bảo trì node làm sập dịch vụ |

**Câu hỏi phỏng vấn kinh điển:** *"Liveness và readiness khác nhau thế nào? Liveness có nên check database không?"* → Không. Xem dòng 3 bảng trên.

## 3. ConfigMap, Secret và biến môi trường phụ thuộc
- ConfigMap `booking-api-config`: host, db name, user (không nhạy cảm).
- Secret `ticketrush-db`: **tạo bằng lệnh, không nằm trong Git/Helm values**.
- Connection string ghép lúc chạy bằng `$(VAR)` — tính năng dependent env var của K8s.
- Annotation `checksum/config`: đổi ConfigMap → hash đổi → pod tự rolling restart (env var không tự reload).

```bash
kubectl -n ticketrush get secret ticketrush-db -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d
```
⚠️ Secret chỉ là **base64, không phải mã hoá**. Ai có quyền `get secret` là đọc được → cần RBAC, và ở M6/M7 dùng AWS Secrets Manager.

## 4. StatefulSet + PVC
`postgres-0` có tên cố định và PVC `data-postgres-0` riêng. Xoá pod → pod mới cùng tên gắn lại đúng PVC → dữ liệu còn. Trên kind, StorageClass `standard` (local-path) lưu trên disk của node; trên EKS sẽ là EBS gp3.

## 5. Kết quả kiểm thử thật (2026-12-25, kind v0.33, K8s v1.37)
| Test | Lệnh | Kết quả |
|---|---|---|
| App qua Ingress + chống bán trùng | `smoke-test.sh http://ticketrush.localtest.me:8090` | 200=1, 409=49, PASS |
| Zero-downtime rollout | `k8s-zero-downtime-test.sh` | 256 request, 0 lỗi, PASS |
| NetworkPolicy | `kubectl exec deploy/frontend -- nc -zv -w3 postgres 5432` | bị chặn; từ booking-api thì `open` |
| Dữ liệu bền | xoá `postgres-0`, đọc lại ghế 1 | `1|RESERVED|buyer1` |
| Bảo trì node | `kubectl drain ticketrush-worker2` | pod dời sang worker, API vẫn 200 |

## 6. Sự cố thật gặp phải khi làm (đọc kỹ — đây là "kinh nghiệm" để kể khi phỏng vấn)

**Sự cố 1 — `CreateContainerConfigError`**
```bash
kubectl -n ticketrush get pods                       # booking-api CreateContainerConfigError
kubectl -n ticketrush get events --field-selector reason=Failed
# container has runAsNonRoot and image has non-numeric user (app), cannot verify user is non-root
```
Nguyên nhân: Dockerfile `USER app` (tên). Kubelet chỉ xác minh được non-root khi UID là **số**. Sửa: `USER 1654` trong Dockerfile (sửa ở image, không sửa ở chart → image đúng ở mọi nơi). Docker Compose không phát hiện ra lỗi này vì Docker không bắt buộc `runAsNonRoot`.

**Sự cố 2 — Ingress không truy cập được (curl trả `000`)**
```bash
kubectl -n ingress-nginx get pods -o wide            # controller chạy trên worker2
```
Nguyên nhân: port 8090 của laptop chỉ map vào node control-plane, nhưng manifest ingress-nginx cho kind không còn `nodeSelector` → controller bị xếp lên worker. Sửa: patch `nodeSelector: ingress-ready=true` + toleration control-plane (đã đưa vào `kind-up.sh`).

**Sự cố 3 — Helm release `failed` dù pod đã chạy**: lần `helm install --wait` đầu hết thời gian chờ do sự cố 1. Sửa xong chỉ cần `helm upgrade` → release về `deployed`. Bài học: `helm status`/`helm history` cho biết trạng thái release, độc lập với trạng thái pod.

**Quan sát 4 — Sau `uncordon`, pod không quay lại worker2.** Scheduler chỉ quyết định khi pod được *tạo*; pod đang chạy không tự di chuyển, và `topologySpreadConstraints` kiểu `ScheduleAnyway` cũng không cân bằng lại. Cách xử lý: `kubectl -n ticketrush rollout restart deploy/booking-api`, hoặc cài [descheduler](https://github.com/kubernetes-sigs/descheduler).

## 7. Troubleshooting cheat sheet
| Trạng thái pod | Lệnh đầu tiên | Nguyên nhân hay gặp |
|---|---|---|
| `Pending` | `kubectl describe pod` → Events | thiếu CPU/RAM theo requests, PVC chưa bound |
| `ImagePullBackOff` | `describe pod` | sai tag; registry chưa chạy hoặc chưa có tag đó: `curl localhost:5001/v2/ticketrush/booking-api/tags/list` |
| `CreateContainerConfigError` | `get events` | thiếu Secret/ConfigMap, lỗi securityContext |
| `CrashLoopBackOff` | `kubectl logs <pod> --previous` | app lỗi khi start, sai biến môi trường |
| `Running` nhưng `0/1 READY` | `describe pod` → Readiness probe failed | DB không kết nối được (sai password, NetworkPolicy chặn) |
| 502/503 từ ingress | `kubectl get endpoints booking-api` | Service selector sai → không có endpoint |

## 8. Ghi chú về ingress-nginx
Dự án Kubernetes đã thông báo ngừng phát triển (retire) ingress-nginx; hướng thay thế là **Gateway API**. Notebook dạy ingress-nginx nên lab dùng nó. Khi phỏng vấn, nói được điều này + hướng chuyển sang Gateway API là điểm cộng. (Kiểm tra lại thông báo chính thức trên kubernetes.io/blog trước khi trích dẫn.)

## Tự luyện (không nhìn code)
1. Xoá `preStop` và đặt `maxUnavailable: 1`, chạy lại `k8s-zero-downtime-test.sh` → quan sát có request lỗi. Giải thích vì sao.
2. Đổi `USER 1654` về `USER app`, deploy lại, tự điều tra lỗi chỉ bằng `get pods/events`.
3. Xoá NetworkPolicy, chứng minh frontend lại vào được postgres.
4. Viết từ đầu một Deployment + Service cho `frontend` bằng `kubectl create deployment --dry-run=client -o yaml` (kỹ năng thi CKA/CKAD).
5. `helm rollback ticketrush 1` rồi `helm history ticketrush -n ticketrush`.
