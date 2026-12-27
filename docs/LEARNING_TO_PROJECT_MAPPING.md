# Bản đồ: Kiến thức trong notebook → TicketRush

Nguồn: OneNote section **DevOps** (18 trang). Đã đọc text + OCR ảnh do OneNote sinh. Mức độ đọc: mục lục và keyword toàn bộ; chi tiết từng dòng chỉ ở các trang Docker, Git-GitlabCI, DevOps. Cột "Trang notebook" để bạn tự mở lại đối chiếu.

| Kiến thức trong notebook | Trang notebook | Bài toán thực tế | Thành phần trong TicketRush | File triển khai | Cách kiểm chứng | Milestone |
|---|---|---|---|---|---|---|
| Dockerfile: multi-stage, non-root, alpine | Docker elroy (Bài 20–22) | Image nhỏ, không chạy root | booking-api, frontend | `app/*/Dockerfile` | `docker images`, `docker run --rm <img> id` | M1 |
| Docker Compose, network | Docker elroy (Bài 23 khoá AWS) | Dev chạy cả hệ thống bằng 1 lệnh; DB không lộ ra ngoài | 3 service, 2 network | `docker-compose.yml` | `docker compose ps`; frontend không ping được postgres | M1 |
| Jenkins pipeline, credential, parameter, approve | Jenkins elroy (Bài 28–31) | Build/test/scan tự động | CI pipeline | `Jenkinsfile` | Build xanh trên Jenkins | M1 |
| Linux: systemd, permission, nohup/ps/kill | Linux elroy, Git-GitlabCI | Chạy Jenkins agent, debug process | Jenkins agent VM | `docs/learn/*` | `systemctl status jenkins` | M1–M2 |
| kubeadm, Calico, HA control plane | K8s elroy (Bài 5), Devops 4 Bzn (Bài 11) | Có cluster lab miễn phí | Lab cluster | `infra/onprem/` (VMware), `infra/kind/cluster.yaml` | `kubectl get nodes` Ready | M2 |
| Deployment, RollingUpdate, Service, Ingress | K8s elroy (Bài 15–23) | Zero-downtime deploy | API, frontend | `deploy/helm/ticketrush/templates/` | `scripts/k8s-zero-downtime-test.sh` | M2 |
| ConfigMap, Secret | K8s elroy (Bài 26–27), DevSecOps (Bài 25) | Tách cấu hình khỏi image | DB_CONNECTION | Helm values | `kubectl exec ... env` | M2 |
| Request/Limit, HPA | K8s elroy (Bài 28–29), DevSecOps (Bài 26) | Chịu flash sale | booking-api | HPA manifest | k6: số pod tăng | M4 |
| StorageClass, PV/PVC, StatefulSet | K8s elroy (Bài 33–35) | DB trong lab cần dữ liệu bền | PostgreSQL lab | chart | xoá pod DB, dữ liệu còn | M4 |
| Helm | K8s elroy (Bài 36), Devops 4 Bzn (Bài 24) | Đóng gói, đa môi trường | chart ticketrush | `deploy/helm/` | `helm upgrade/rollback` | M3 |
| ArgoCD / GitOps | DevSecOps (Bài 28) | Git là nguồn sự thật | CD | `deploy/argocd/` | sync + revert | M3 |
| Prometheus, Grafana, Alertmanager | K8s elroy (Bài 39–40) | Biết khi có sự cố | metrics `/metrics` của API | `deploy/monitoring/` | alert Telegram | M5 |
| ELK/EFK/Loki, Vector, Kibana, cảnh báo Telegram | Monitor Logging elroy (Bài 7–24) | Tra log theo request | log tập trung | `deploy/logging/` | truy vấn theo X-Request-Id | M5 |
| Trivy, Snyk, SonarQube, OWASP ZAP | Pipeline DevSecOps, Devops 4 Bzn (Bài 31–32) | Chặn lỗ hổng trước production | stage scan | `Jenkinsfile` | build fail khi có CVE CRITICAL | M1, M7 |
| Vault | Devops 4 Bzn (Bài 27–28) | Không để secret trong CI | secret DB | — | — | M7 |
| AWS VPC, EC2, ELB/ASG, RDS Multi-AZ, ECR, EKS, IAM, CloudWatch | AWS (SAA), AWS elroy | Production trên cloud | toàn bộ hạ tầng cloud | `infra/terraform/` | `terraform apply` + app chạy | M6 |
| Terraform | IaC (gần trống), AWS elroy (Bài 30–32: chỉ mục lục) | IaC | như trên | như trên | `terraform plan` không drift | M6 |
| Velero | K8s elroy (Bài 42–43) | Khôi phục khi mất dữ liệu | backup namespace | `deploy/velero/` | restore thành công | M8 |
| Galera + MaxScale, Kafka HA | HA elroy | HA database/queue | **Không áp dụng lúc đầu**: trên AWS dùng RDS Multi-AZ (managed) thay vì tự vận hành Galera | — | — | — |
| Kong API Gateway, Rancher, Teleport, Zabbix | Devops 4 Bzn, K8s elroy, Monitor Logging | — | **Không áp dụng**: ingress-nginx đủ cho 2 service; Prometheus thay Zabbix trên K8s; tránh thêm công nghệ chỉ để trông phức tạp | — | — | — |

## Khoá học vs Project (cải tiến và lý do)

| Chủ đề | Cách làm trong bài học | Cách làm trong TicketRush | Lý do |
|---|---|---|---|
| CI deploy | Runner shell, `cp` jar + `kill -9` + `nohup java -jar` | Build image bất biến (tag = commit SHA), deploy bằng K8s/ArgoCD | Rollback được, không phụ thuộc trạng thái server |
| Image tag | `latest` / version thủ công | Commit SHA | Truy vết image ↔ code |
| Secret | Gõ trong file cấu hình/pipeline | `.env` git-ignored → K8s Secret → Secrets Manager/Vault | Không lộ secret trong Git |
| Database HA | Tự dựng Galera/MaxScale | Lab: StatefulSet đơn; AWS: RDS Multi-AZ | Ít vận hành hơn, đúng thực tế doanh nghiệp dùng AWS |
| Healthcheck | Không có / kiểm tra bằng tay | `/healthz` (liveness), `/readyz` (readiness check DB) | K8s chỉ gửi traffic khi pod sẵn sàng |
