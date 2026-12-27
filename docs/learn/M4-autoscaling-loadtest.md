# M4 — Autoscaling (HPA) & Load test: hiểu để tự làm lại

## 0. Công cụ
| Công cụ | Phiên bản | Ở đâu | Cài |
|---|---|---|---|
| k6 (Grafana) | 1.x | trên máy | `winget install GrafanaLabs.k6` → `C:\Program Files\k6\k6.exe` |
| metrics-server | chart 3.14.0 / app 0.9.0 | trong cluster | `scripts/kind-up.sh` bước 3 |
| HorizontalPodAutoscaler | autoscaling/v2 | Helm chart | `templates/booking-api/hpa.yaml` |

Chạy lại:
```bash
bash scripts/watch-hpa.sh 330 > loadtest/results/hpa.csv &   # ghi số pod mỗi 10s
k6 run loadtest/flash-sale.js                                 # ~4,5 phút
```

## 1. HPA hoạt động thế nào
```
kubelet (cAdvisor) ──► metrics-server ──► Metrics API ──► HPA controller (mỗi 15s)
                                                           desired = ceil(current × currentCPU / targetCPU)
                                                           ──► sửa spec.replicas của Deployment
```
- % CPU tính trên **requests** (100m), không phải limits. `cpu: 220%/70%` nghĩa là pod dùng trung bình ~220m.
- `behavior.scaleUp`: không chờ, được gấp đôi số pod mỗi 15s (flash sale cần phản ứng nhanh).
- `behavior.scaleDown`: chờ ổn định 120s, bớt tối đa 1 pod/phút (tránh tăng-giảm liên tục — "flapping").
- Khi bật HPA, chart **không set `replicas`** trong Deployment — nếu không, mỗi lần Argo CD sync sẽ kéo số pod về giá trị cũ, đánh nhau với HPA.

## 2. Kịch bản load test (`loadtest/flash-sale.js`)
- Executor `ramping-arrival-rate`: k6 bắn **số request/giây cố định**, không chờ server trả lời — giống người dùng thật. (Ngược lại, executor theo số VU sẽ tự giảm tải khi server chậm → che giấu vấn đề.)
- 5 → 100 iteration/s trong 30s, giữ 3 phút, rồi giảm. Mỗi iteration = 3 request (xem sự kiện, xem sơ đồ ghế, đặt ghế ngẫu nhiên).
- **409 là kết quả nghiệp vụ hợp lệ**, không phải lỗi: `http.setResponseCallback(http.expectedStatuses(200, 409))`.
- Ngưỡng: lỗi thật < 1%, p95 < 800ms.

## 3. Kết quả (2026-12-26, kind 3 node trên laptop i3 4 nhân/16GB, k6 chạy cùng máy)

| Chỉ số | Run 1 — ban đầu | Run 2 — sau tinh chỉnh |
|---|---|---|
| Tổng request | 56.490 (209 req/s) | 63.264 (234 req/s) |
| Lỗi thật (5xx/timeout) | 0% | 0% |
| p95 `GET /api/events` | **2,34 s** ❌ | **384 ms** ✅ |
| p95 `POST reserve` | **2,07 s** ❌ | **328 ms** ✅ |
| Iteration bị bỏ (k6 không đủ VU) | 2.469 | 211 |
| Ghế bán ra / số lần 409 | 200 / 18.630 | 200 / 20.888 |
| Số pod API | 2 → 3 → 6 | 2 → 4 → 6 |
| Pod Ready giữa test | **tụt 6 → 3** | luôn = số replica |

Dữ liệu thô: `loadtest/results/run1-baseline-*`, `run2-tuned-*` (k6 summary JSON, log, CSV HPA).

**Tính đúng đắn dưới tải:** cả 2 lần đều bán **đúng 200/200 ghế**, ~20.000 lần tranh chấp đều trả 409 — không bán trùng.

## 4. Điều tra Run 1 — lỗi dây chuyền (cascading failure)
Triệu chứng: số pod Ready tụt từ 6 xuống 3 giữa test, p95 vọt lên 2s.

```bash
kubectl -n ticketrush get events --sort-by=.lastTimestamp | grep -i unhealthy
# pod/postgres-0  Readiness probe failed: command timed out: "pg_isready ..." timed out after 1s
# pod/booking-api-...  Readiness probe failed: ... context deadline exceeded
```
Chuỗi nhân quả:
1. CPU laptop bão hoà (6 pod API + ingress + k6 cùng 4 nhân). Postgres chỉ có `requests.cpu: 100m` → bị giành CPU.
2. `pg_isready` chạy quá **timeout mặc định 1s** → Postgres bị đánh dấu NotReady → bị gỡ khỏi Service.
3. `/readyz` của API kiểm tra DB → **toàn bộ pod API** cùng NotReady → ingress còn ít pod hơn → càng chậm.

Database **không chết** — chỉ chậm — nhưng probe quá nhạy khiến hệ thống tự cắt traffic của chính mình.

## 5. Các thay đổi và lý do
| Thay đổi | File | Lý do |
|---|---|---|
| `timeoutSeconds: 3` cho mọi probe | `templates/*/deployment.yaml`, `statefulset.yaml` | 1s quá chặt khi CPU tranh chấp |
| Postgres `requests.cpu: 500m` | `values.yaml` | request là phần CPU **được đảm bảo** khi tranh chấp — DB là thành phần dùng chung, phải được ưu tiên |
| Cache danh sách sự kiện 2s | `Data/CachedEventRepository.cs` (decorator) | endpoint gọi nhiều nhất chạy câu `COUNT` mỗi lần; số ghế trống trễ 2s chấp nhận được. Đặt ghế **không** cache |
| `maxPoolSize: 15` | `values.yaml` | 15 × 6 pod = 90 < `max_connections` 100 của Postgres. Với 20 thì 6 pod cần 120 kết nối → lỗi `too many clients` |

## 6. Giới hạn của phép đo (nói rõ khi phỏng vấn)
- k6 và cluster **chạy chung 1 laptop** → con số tuyệt đối không đại diện production; giá trị nằm ở **so sánh trước/sau** và cách điều tra.
- Một Postgres duy nhất là giới hạn tiếp theo. Hướng mở rộng: read replica cho truy vấn đọc, Redis cho cache dùng chung giữa các pod (cache hiện tại là in-memory **mỗi pod**), hàng đợi cho đặt chỗ.
- Còn cảnh báo `connection refused` khi pod mới khởi động: app chưa mở cổng. Có thể thêm `startupProbe` để readiness không chạy trước khi app sẵn sàng.

## 7. Middle DevOps cần nắm
- Requests vs limits; QoS class (Guaranteed / Burstable / BestEffort) quyết định pod nào bị kill trước khi node thiếu RAM.
- CPU limit gây **throttling** (pod chậm chứ không bị kill); memory limit gây **OOMKilled**.
- HPA theo CPU không phải lúc nào cũng đúng — app I/O-bound nên scale theo request rate/queue length (KEDA, custom metrics từ Prometheus).
- Readiness probe kiểm tra dependency là con dao hai lưỡi (chính là sự cố ở trên).

## Tự luyện
1. Đặt lại `timeoutSeconds` 1s và `postgres.requests.cpu: 100m`, chạy lại test → tái hiện sự cố.
2. `EVENTS_CACHE_SECONDS=0` → đo lại p95, so sánh.
3. `kubectl describe hpa booking-api -n ticketrush` trong lúc test, đọc phần Events.
4. Tính: với `maxReplicas: 10` thì `maxPoolSize` tối đa bao nhiêu?
