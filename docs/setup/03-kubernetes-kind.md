# 03 — Chạy trên Kubernetes (kind)

Dừng Compose trước để đỡ tốn RAM: `docker compose down`.

## 1. Cụm và ứng dụng
```bash
bash scripts/kind-up.sh                                          # 10-20 phút lần đầu
bash scripts/smoke-test.sh http://ticketrush.localtest.me:8090   # PASS
bash scripts/k8s-zero-downtime-test.sh                           # PASS
```
Mở http://ticketrush.localtest.me:8090.

## 2. Monitoring (phải có trước Argo CD)
```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
kubectl create namespace monitoring
kubectl -n monitoring create secret generic grafana-admin \
  --from-literal=admin-user=admin --from-literal=admin-password="$(openssl rand -base64 24)"
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --version 96.10.0 -n monitoring \
  -f deploy/monitoring/kube-prometheus-stack-values.yaml --wait --timeout 10m
```
`values-kind.yaml` bật ServiceMonitor, mà loại tài nguyên này chỉ có sau khi cài monitoring. Bỏ bước này thì Argo CD báo lỗi sync.

## 3. Argo CD
```bash
kubectl create namespace argocd
kubectl apply -n argocd --server-side --force-conflicts \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/manifests/install.yaml
kubectl -n argocd rollout status deploy/argocd-server --timeout=600s
helm uninstall ticketrush -n ticketrush      # Argo CD tiếp quản; dữ liệu và mật khẩu DB giữ nguyên
kubectl apply -f deploy/argocd/ticketrush-kind.yaml
kubectl -n argocd get application -w          # chờ Synced, Healthy rồi bấm Ctrl+C
```
Argo CD đọc nhánh `main` của `github.com/dungnt9/ticketrush`. Chỉ xem và học thì dừng ở đây là đủ.

### Release phiên bản mới (tuỳ chọn, cần Jenkins)
Release là một commit, nên bạn cần quyền push vào repo.

1. Khai báo tên cho Git (một lần trên máy mới):
   ```bash
   git config --global user.name "Tên bạn"
   git config --global user.email "email@cua-ban"
   ```
2. **Không phải chủ repo:** bấm **Fork** trên GitHub, rồi thay `TEN_BAN` và chạy:
   ```bash
   git remote set-url origin https://github.com/TEN_BAN/ticketrush.git
   sed -i 's#github.com/dungnt9/#github.com/TEN_BAN/#' deploy/argocd/ticketrush-kind.yaml infra/jenkins/casc.yaml
   git commit -am "Use my fork" && git push        # lần đầu: đăng nhập GitHub trên trình duyệt
   kubectl apply -f deploy/argocd/ticketrush-kind.yaml
   ```
3. Bật Jenkins: [M1 mục 5](../learn/M1-docker-compose-jenkins.md). Mở job `ticketrush`, chờ build `main` xanh.
4. Chạy `bash scripts/release-kind.sh`. Script chỉ chọn image đã qua CI, ghi tag vào Git; Argo CD deploy sau khoảng 3 phút.
5. Quay lại bản cũ, khi commit mới nhất là commit release: `git revert --no-edit HEAD && git push`.

Máy 16 GB: chờ build xong thì `docker compose -f infra/jenkins/docker-compose.yml stop` để trả RAM.

## 4. Mở giao diện
Lệnh `port-forward` phải chạy suốt lúc xem: mỗi lệnh một cửa sổ Git Bash, tắt bằng Ctrl+C. Argo CD dùng chứng chỉ tự ký, nên trình duyệt cảnh báo: chọn **Advanced → Proceed**.

| Trang | Lệnh | Địa chỉ | Mật khẩu (user `admin`) |
|---|---|---|---|
| Argo CD | `kubectl -n argocd port-forward svc/argocd-server 8082:443` | https://localhost:8082 | `kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' \| base64 -d` |
| Grafana | `kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80` | http://localhost:3000 | `kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' \| base64 -d` |

## 5. Tạm dừng và xoá
```bash
docker stop ticketrush-worker ticketrush-worker2 ticketrush-control-plane    # trả RAM, giữ dữ liệu
docker start ticketrush-control-plane ticketrush-worker ticketrush-worker2   # chạy tiếp
kind delete cluster --name ticketrush                                        # xoá hẳn
docker compose -f infra/registry/docker-compose.yml down -v                  # xoá registry
```
Backup và chaos test: [M8](../learn/M8-backup-chaos.md).

Tiếp: [05 Cảnh báo Telegram](05-telegram-alerts.md) (tuỳ chọn), [04 VMware](04-vmware-lab.md) (nâng cao)
