# M5 — Observability (Prometheus, Grafana, Alertmanager): hiểu để tự làm lại

## 0. Công cụ
| Công cụ | Phiên bản | Dùng để làm gì | Cài thế nào |
|---|---|---|---|
| kube-prometheus-stack (Helm chart) | 96.10.0 (Prometheus Operator v0.96.0) | Cài trọn bộ: Prometheus, Alertmanager, Grafana, kube-state-metrics, node-exporter, CRD `ServiceMonitor`/`PrometheusRule` | `helm repo add prometheus-community https://prometheus-community.github.io/helm-charts` rồi lệnh ở mục 2 |
| Grafana | 12.4.18 (ghim lại, xem mục 6) | Vẽ dashboard từ dữ liệu Prometheus | đi kèm chart |
| prometheus-net.AspNetCore | 8.2.1 | Thư viện trong app .NET, mở endpoint `/metrics` | đã có trong `BookingApi.csproj` |

Không cần cài thêm gì trên Windows. Mọi thứ chạy trong cluster kind.

## 1. Bức tranh tổng thể
```
booking-api /metrics ──scrape 15s──> Prometheus ──rule──> Alertmanager ──> Telegram (tuỳ chọn)
kube-state-metrics (trạng thái K8s) ─┘      │
node-exporter (CPU/RAM node) ────────┘      └──> Grafana (dashboard "TicketRush")
```
- **Pull model:** Prometheus tự đi lấy (scrape) số liệu, app không đẩy số liệu đi đâu cả.
- **Prometheus Operator:** bạn không sửa `prometheus.yml` bằng tay. Bạn tạo object K8s:
  - `ServiceMonitor` cho biết cần scrape Service nào, port nào, path nào.
  - `PrometheusRule` khai báo các luật cảnh báo.
  - Operator sinh ra cấu hình và reload Prometheus.
- `*SelectorNilUsesHelmValues: false` trong file values giúp Prometheus nhận ServiceMonitor/Rule ở **mọi namespace**, không chỉ những cái có label của release `monitoring`.

## 2. Cài đặt (đã chạy thật 2026-12-26)
```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
kubectl create namespace monitoring
# Mật khẩu Grafana sinh ngẫu nhiên, KHÔNG commit vào Git:
kubectl -n monitoring create secret generic grafana-admin \
  --from-literal=admin-user=admin \
  --from-literal=admin-password="$(openssl rand -base64 24)"
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --version 96.10.0 -n monitoring \
  -f deploy/monitoring/kube-prometheus-stack-values.yaml --wait --timeout 10m
```
Phần của app nằm trong chart `deploy/helm/ticketrush/templates/monitoring/`. Bật bằng `monitoring.enabled: true` (đã bật trong `values-kind.yaml`). Argo CD tự deploy:

| File | Vai trò |
|---|---|
| `servicemonitor.yaml` | Scrape `booking-api` port `http`, path `/metrics` |
| `prometheusrule.yaml` | 4 cảnh báo (mục 3) |
| `networkpolicy-prometheus.yaml` | Cho namespace `monitoring` vào port 8080. **Thiếu file này thì scrape bị NetworkPolicy chặn** |
| `dashboard-configmap.yaml` + `files/dashboard.json` | Sidecar Grafana tự nạp ConfigMap có label `grafana_dashboard: "1"` |

Mặc định `monitoring.enabled: false` vì nếu cluster chưa có CRD `ServiceMonitor` thì `helm install` sẽ lỗi.

## 3. Cảnh báo, và vì sao chọn những cảnh báo này
Ưu tiên cảnh báo theo **triệu chứng** (người dùng cảm nhận được), không theo nguyên nhân (CPU cao). Đây là tư tưởng của Google SRE book, chương "Monitoring Distributed Systems".

| Alert | Biểu thức (rút gọn) | `for` | Lý do |
|---|---|---|---|
| BookingApiDown | `absent(up{service="booking-api"} == 1)` | 1m | Không còn pod nào trả lời, kể cả khi không còn pod nào để scrape |
| BookingApiHigh5xxRate | tỉ lệ 5xx / tổng > 5% | 2m | Người dùng gặp lỗi |
| BookingApiHighLatencyP95 | `histogram_quantile(0.95, ...) > 0.8` | 5m | Lấy SLO 800ms từ load test M4 |
| PostgresNotReady | `kube_statefulset_status_replicas_ready{statefulset="postgres"} < 1` | 1m | Không đặt vé được |

**Bẫy `sum(up) == 0`:** luật cũ dùng biểu thức này. Khi mọi pod biến mất, Prometheus không còn series `up` nào, `sum()` trả về rỗng (không phải 0) nên cảnh báo **im lặng đúng lúc cần nhất**. `absent(...)` xử lý được cả hai trường hợp. Đã kiểm chứng bằng `promtool test rules` (2026-12-28): mất hết pod → luật cũ không báo, luật mới báo; hỏng 1 trong 2 pod → không báo.

`for` giúp tránh báo động giả khi chỉ chập chờn vài giây. Alert đi qua các trạng thái `inactive` → `pending` (điều kiện đúng nhưng chưa đủ thời gian `for`) → `firing`.

## 4. Kiểm thử (2026-12-26)
| Kiểm tra | Lệnh | Kết quả |
|---|---|---|
| Prometheus scrape được app | `curl localhost:9090/api/v1/query --data-urlencode 'query=up{service="booking-api"}'` (sau `kubectl port-forward svc/monitoring-kube-prometheus-prometheus 9090`) | 2 pod, `up=1` |
| Metric nghiệp vụ | `sum(ticketrush_reservations_total)` | 7477 |
| Rule nạp đúng | `/api/v1/rules` | 4 rule `health: ok` |
| **Tắt DB → alert** | tắt selfHeal Argo CD, `kubectl scale sts postgres --replicas=0` | Tắt lúc 11:11:17 UTC → `activeAt` 11:11:57 (40s, gồm scrape + evaluation) → **firing sau ~1m40s** (cộng `for: 1m`). Có trong Alertmanager (`:9093/api/v2/alerts`). **PASS (< 2 phút)** |
| **Mất hết pod API** (2026-12-28) | tắt auto-sync, `kubectl scale deploy/booking-api --replicas=0` | `BookingApiDown` pending sau 54 s, sau đó firing và có trong Alertmanager. Cùng lúc, biểu thức cũ trả về rỗng. **PASS** |
| Ảnh hưởng tới người dùng khi DB tắt | `POST /api/seats/1/reserve` | `502`: `/readyz` fail nên API pod bị rút khỏi Service. Đúng thiết kế |
| Phục hồi | scale lại 1, bật selfHeal | `/api/events` 200, alert tự hết, Argo `Synced Healthy` |
| Dashboard | Grafana `/api/search?query=TicketRush` | `uid: ticketrush`, datasource query `success` |
| **Cảnh báo tới Telegram** (2026-12-28) | [hướng dẫn](../setup/05-telegram-alerts.md) mục 3 | DB tắt 19:18:49 → Alertmanager có `PostgresNotReady` sau 115 s → tin Telegram lúc 19:21 (thêm `group_wait: 30s`). **PASS** |

Vì sao phải tắt selfHeal khi test: Argo CD sẽ thấy `replicas=0` khác Git và kéo về 1 ngay. Bản thân self-heal cũng là một lớp tự phục hồi.

Mở Grafana: `kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80`, vào http://localhost:3000. Mật khẩu lấy bằng `kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d`.

## 5. Chưa làm
- **Log tập trung (Loki):** chưa cài. Hiện phải xem log bằng `kubectl logs`.
- Grafana không có PVC: chỉnh sửa dashboard trên UI sẽ mất khi pod restart. Đây là chủ ý, vì dashboard là code trong Git.

## 6. Sự cố gặp khi cài
1. **Grafana 13.4.1 (mặc định của chart) bị liveness kill liên tục.**
   - Triệu chứng: `2/3 Running`, `Liveness probe failed ... connection refused`, exit 137.
   - Điều tra:
     - `kubectl top pod` cho thấy Grafana dùng 3,2–3,8 CPU.
     - Log cho thấy tải plugin `grafana-advisor-app`, `grafana-lokiexplore-app` và chạy migration.
   - Đã thử:
     - nới liveness lên 300s;
     - `GF_PLUGINS_PREINSTALL_DISABLED=true`;
     - strategy `Recreate`.
     
     Cả ba đều chưa đủ: sau 10 phút vẫn không mở port 3000.
   - Khắc phục: ghim `grafana.image.tag: 12.4.18`. Pod Ready trong khoảng 2 phút, dùng 18m CPU.
   - Bài học: **ghim phiên bản** mọi thành phần; bản major mới chưa chắc hợp với môi trường nhỏ.
2. **Đổi strategy sang `Recreate` bị lỗi** `spec.strategy.rollingUpdate: Forbidden`. Server-side apply giữ lại trường cũ. Sửa bằng cách xoá Deployment để Helm tạo lại (Grafana không có dữ liệu cần giữ).
3. **Helm release kẹt `pending-upgrade`** sau khi dừng lệnh `--wait` giữa chừng. Sửa bằng `helm rollback monitoring 1` rồi upgrade lại.
4. **Tắt DB để thử cảnh báo nhưng DB tự bật lại** (2026-12-28), dù đã đặt `selfHeal: false`.
   - Nguyên nhân: `main` có commit mới mà cụm chưa đồng bộ. `selfHeal: false` chỉ chặn việc sửa lệch trên cùng một commit; gặp commit mới, Argo CD vẫn tự đồng bộ và đưa `replicas` về 1.
   - Khắc phục: tạm bỏ hẳn `syncPolicy.automated`, thử xong `kubectl apply -f deploy/argocd/ticketrush-kind.yaml`.
5. **Kết nối tới `api.telegram.org` thỉnh thoảng bị ngắt** (2026-12-28). IPv6 bị `Connection was reset`; IPv4 có lần hết giờ chờ. Script dùng `curl -4` và tự thử lại.
6. **Grafana chiếm gần 5 CPU, `2/3 Running`** (2026-12-28), khoảng 30 phút sau khi bật lại cụm; lệnh `helm upgrade --wait` đứng chờ.
   - Đã thấy: `kubectl top pods -n monitoring` cho 4981m; log có `failed to fetch initial list`, `Post-timeout activity`; máy đang 100 % CPU và còn 1,6 GB RAM.
   - Khắc phục: `kubectl -n monitoring delete pod -l app.kubernetes.io/name=grafana`. Pod mới `3/3` sau 35 giây. Dashboard không mất vì nằm trong Git. Nguyên nhân gốc: chưa xác định.

## 7. Middle DevOps cần nắm
- Phân biệt metrics, logs, traces. Biết RED (Rate, Errors, Duration) cho service và USE (Utilization, Saturation, Errors) cho tài nguyên.
- Kiểu counter, gauge, histogram. Vì sao `rate()` chỉ dùng với counter. Vì sao p95 tính bằng `histogram_quantile` trên bucket.
- Cardinality: không gắn label có giá trị vô hạn (user id, seat id) vào metric.
- Đường đi của alert: rule → pending → firing → Alertmanager (group, inhibit, silence) → receiver.
- Watchdog alert, luôn ở trạng thái firing, để chứng minh đường cảnh báo còn sống.

## Tự luyện
1. Viết thêm alert `BookingApiNoReadyPods` dùng `kube_deployment_status_replicas_ready`. Thử bằng cách scale về 0.
2. Thêm panel "HPA replicas" (`kube_horizontalpodautoscaler_status_current_replicas`).
3. Chạy lại `scripts/load-test.sh`, xem dashboard và kiểm tra p95 có khớp số k6 báo không.
4. Tạo bot Telegram của bạn, tắt DB và nhận tin trên điện thoại: [hướng dẫn](../setup/05-telegram-alerts.md).
