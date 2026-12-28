# Tiến độ học tập

Trạng thái: NOT STARTED → ANALYZED → IMPLEMENTED → TESTED → UNDERSTOOD

Quy tắc:
- **TESTED** chỉ khi có lệnh kiểm chứng và output thật (ghi ngày + bằng chứng).
- **UNDERSTOOD** chỉ do **bạn** tự đánh dấu, sau khi tự làm lại từ đầu mà không xem code mẫu và giải thích được cho người khác.

| Chủ đề | Trạng thái | Bằng chứng | Bạn đã tự thực hành? |
|---|---|---|---|
| Dockerfile multi-stage, non-root | TESTED (2026-12-25) | api 162MB, frontend 74MB; `id` → uid=1654(app) | Chưa |
| Docker Compose, network tách lớp, healthcheck | TESTED (2026-12-25) | 3 service healthy; frontend → postgres: `bad address` (cách ly đúng) | Chưa |
| Unit test API (xUnit v3 + WebApplicationFactory, 8 test) | TESTED (2026-12-26) | `dotnet test`: 8/8; Jenkins build #9 có stage Unit tests | Chưa |
| Chống bán trùng (concurrency test) | TESTED (2026-12-25) | 50 request song song: 200=1, 409=49, PASS | Chưa |
| Jenkins pipeline (JCasC + dind, multibranch) | TESTED (2026-12-26) | build #6 SUCCESS: lint, gitleaks, Trivy IaC + image (0 CVE), smoke 1/49; 4 lỗi thật tìm ra qua build #1–#5 | Chưa |
| Trivy image + IaC scan | TESTED (2026-12-26, chạy bằng Docker, chưa qua Jenkins) | frontend 78 → 0, api 13 → 0 HIGH/CRITICAL; Helm 0; Terraform 0 sau sửa + `.trivyignore` | Chưa |
| gitleaks (secret trong lịch sử Git) | TESTED (2026-12-26) | 19 commit, no leaks found | Chưa |
| Hardening pod (read-only root FS, non-root Postgres) | TESTED (2026-12-26) | `touch /x` → Read-only; postgres uid=70; zero-downtime 313/0 | Chưa |
| Prometheus metrics trong app | TESTED (2026-12-26) | Prometheus scrape 2 pod `up=1`; `ticketrush_reservations_total` = 7477 | Chưa |
| K8s Deployment, RollingUpdate, probes, PDB | TESTED (2026-12-25) | zero-downtime: 256 req / 0 lỗi; drain worker2 → API vẫn 200 | Chưa |
| K8s Service, Ingress (ingress-nginx) | TESTED (2026-12-25) | smoke test qua `ticketrush.localtest.me:8090` PASS | Chưa |
| K8s ConfigMap, Secret | TESTED (2026-12-25) | API kết nối DB bằng secret tạo lúc deploy | Chưa |
| K8s StatefulSet, PVC | TESTED (2026-12-25) | xoá `postgres-0` → ghế 1 vẫn `RESERVED|buyer1` | Chưa |
| K8s NetworkPolicy | TESTED (2026-12-25) | frontend → postgres bị chặn; api → postgres `open` | Chưa |
| Helm chart | TESTED (2026-12-25) | `helm upgrade --install` → deployed; `kind-up.sh` chạy lại vẫn PASS | Chưa |
| kubeadm trên VMware (Calico) | TESTED (2026-12-27) | 3 node Ready; smoke PASS; tắt/bật cả lab → tự lên sau 244 s (`docs/learn/M9`) | Chưa |
| Argo CD GitOps (auto-sync, self-heal, prune) | TESTED (2026-12-26) | scale 5 → tự về 2; release `eafe4bf` qua Git; `git revert` rollback | Chưa |
| kubeadm scripts (infra/onprem) | TESTED (2026-12-27) | tạo VM, dựng cụm, deploy; chạy lại `bootstrap-cluster.sh` không đổi gì | Chưa |
| HPA + metrics-server | TESTED (2026-12-26) | scale 2 → 6 dưới tải; scaleDown chậm theo behavior | Chưa |
| Load test k6 + tinh chỉnh | TESTED (2026-12-26) | p95 2,34s → 384ms; 0% lỗi; 200/200 ghế, không bán trùng | Chưa |
| Observability stack (kube-prometheus-stack, ServiceMonitor, PrometheusRule, dashboard) | TESTED (2026-12-26) | tắt Postgres → `PostgresNotReady` firing sau ~1m40s, có trong Alertmanager; dashboard nạp từ ConfigMap | Chưa |
| Alertmanager → Telegram (Loki: bỏ có chủ ý) | TESTED (2026-12-28) | tắt Postgres → tin Telegram sau ~2,5 phút (`docs/setup/05-telegram-alerts.md`) | Chưa |
| Terraform (VPC, EKS, RDS, ECR, Budget, S3 state) | IMPLEMENTED — `validate` PASS, **chưa apply** | `terraform validate` 2 stack | Chưa |
| DevSecOps nâng cao (SonarQube, Sealed/External Secrets, cosign) | ANALYZED | — | Chưa |
| Velero backup/restore (DR test xoá namespace) | TESTED (2026-12-26) | RTO 39 s, dữ liệu đánh dấu quay lại, smoke PASS | Chưa |
| Chaos test (tắt node) + retry ingress/nginx | TESTED (2026-12-26) | 22/50 lỗi → 1/~300; node Postgres: 100 % lỗi (SPOF, đã ghi lại) | Chưa |
| Runbook + post-mortem | IMPLEMENTED | `docs/runbooks/`, `docs/postmortems/` (3 bài) | Chưa |
| CI nối CD: Jenkins → registry → `release-kind.sh` → Argo CD | TESTED (2026-12-28) | Jenkins `main` #2 SUCCESS; digest đang chạy = digest CI đã quét | Chưa |

## Nhật ký sự cố thật trong quá trình làm
- **2026-12-28 — Image đang chạy không phải image đã quét:** script release cũ tự build lại. Sửa: chỉ release image có trong registry của CI (`docs/learn/M3`).
- **2026-12-28 — `BookingApiDown` im lặng khi mất hết pod:** `sum(up) == 0` trả về rỗng khi không còn target. Sửa: `absent(... == 1)` (`docs/learn/M5`).
- **2026-12-25 — Port 8080 bị chiếm:** smoke test FAIL ở bước `events API`. `curl localhost:8080/api/events` trả về HTML của container `portfolio` khác. Điều tra: `docker ps --format '{{.Names}} {{.Ports}}' | grep 8080` → `portfolio 0.0.0.0:8080->80/tcp`. Khắc phục: host port cấu hình qua `FRONTEND_PORT` (mặc định 8088). Bài học: không hardcode host port; test phải kiểm tra nội dung trả về chứ không chỉ HTTP 200.
- **2026-12-25 — K8s `CreateContainerConfigError`:** `runAsNonRoot` + `USER app` (tên, không phải UID số) → kubelet không xác minh được. Sửa Dockerfile → `USER 1654`. Chi tiết: `docs/learn/M2-kubernetes.md` mục 6.
- **2026-12-25 — Ingress không truy cập được (`000`):** controller bị xếp lên worker, không phải node có port mapping. Sửa: patch nodeSelector `ingress-ready=true` (đã đưa vào `scripts/kind-up.sh`).
- **2026-12-26 — Argo CD sync lỗi `spec.selector: field is immutable`:** đổi selector label, xoá Deployment nhưng Argo CD self-heal tạo lại từ manifest cũ trong cache. Chi tiết và cách làm đúng: `docs/learn/M3-gitops-argocd.md` mục 4.
- **2026-12-26 — Load test: pod Ready tụt 6 → 3 (cascading failure):** `pg_isready` quá timeout 1s khi CPU bão hoà → Postgres NotReady → mọi API pod NotReady. Sửa: probe timeout 3s, Postgres CPU request 500m, cache event list 2s. p95 2,34s → 384ms. Chi tiết: `docs/learn/M4-autoscaling-loadtest.md`.
- **2026-12-26 — Grafana 13.4.1 bị liveness kill liên tục (3+ CPU, không mở port 3000 sau 10 phút):** ghim `12.4.18` → Ready ~2 phút, 18m CPU. Chi tiết: `docs/learn/M5-observability.md` mục 6.
- **2026-12-26 — Trivy: frontend 3 CRITICAL + 75 HIGH, .NET 8 đã EOL:** nâng nginx 1.31.7, .NET 10, Node 24, `apk upgrade` → 0. Chi tiết: `docs/learn/M7-devsecops.md`.
- **2026-12-26 — Velero bỏ qua volume Postgres (hostPath), restore kẹt vì `restore-wait` chạy user `cnb`:** chuyển sang pg_dump vào emptyDir + opt-in volume. Chi tiết: `docs/learn/M8-backup-chaos.md`.
- **2026-12-26 — Node chết, 44 % request lỗi khoảng 50 s:** thêm connect timeout 1 s + retry ở ingress và nginx → 1/~300. Post-mortem: `docs/postmortems/2026-12-26-dead-node-traffic.md`.
- **2026-12-26 — Jenkins chạy thật lần đầu, 4 lỗi:** `.env` tạo sau stage build; mirror Alpine lỗi tạm thời; Trivy tải lại DB mỗi lần và chạm timeout; mật khẩu CI lộ trong log (`sh -x`). Đã sửa hết, build #6 xanh. Chi tiết: `docs/learn/M1-docker-compose-jenkins.md` mục 5.
- **2026-12-27 — Script lab VMware chưa từng chạy, thử từng phần không cần VM ra 7 lỗi:** `"$conf:"` làm hỏng cú pháp module; đọc thuộc tính của registry key không tồn tại dưới StrictMode; `vmnetnat.conf` ghi `ip = x/24`, không có dòng `netmask`; `$env:` không dùng được trong `.psd1`; `2>$null` với `ssh.exe` thành lỗi dừng script trong PowerShell 5.1; placeholder nhiều dòng nằm trong chú thích làm hỏng YAML cloud-init; Calico v3.33.1 tách CRD ra `operator-crds.yaml`. Bài học: render template rồi parse kết quả, không chỉ đọc template.
- **2026-12-27 — Tắt/bật VM xong cụm Kubernetes không tự hồi phục (48 phút):** đồng hồ VM lệch 7 giờ lúc khởi động (`rtc.diffFromUTC`). Chi tiết và các lỗi khác khi dựng: `docs/learn/M9-kubeadm-onprem.md` mục 5.
