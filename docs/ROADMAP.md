# TicketRush — Lộ trình triển khai

Bài toán: mở bán vé concert/flash sale → traffic tăng đột biến trong vài phút, **không được bán trùng ghế**, không được sập, phải biết ngay khi có sự cố.

Mỗi milestone có **tiêu chí nghiệm thu** đo được. Chỉ chuyển milestone khi tiêu chí đạt.

| # | Milestone | Công nghệ | Tiêu chí nghiệm thu | Trạng thái |
|---|---|---|---|---|
| M1 | App + container hoá + CI cơ bản | .NET 10, React, PostgreSQL, Docker multi-stage, Compose, Jenkins, Trivy | `docker compose up` chạy; 50 request song song vào 1 ghế → đúng 1 thành công; Jenkins pipeline xanh | **Xong**: Jenkins as code (infra/jenkins), build #6 SUCCESS |
| M2 | Kubernetes lab + Helm | kind (1 master + 2 worker), sau đó kubeadm + Calico trên VMware; ingress-nginx, Deployment/Service/Ingress, ConfigMap/Secret, probes, requests/limits, StatefulSet + PVC, NetworkPolicy, PDB, Helm chart | `kubectl rollout restart` không gây lỗi request (zero-downtime) | **Xong trên kind** (256 req / 0 lỗi). kubeadm VMware: chờ nâng RAM |
| M3 | GitOps | Argo CD, registry nội bộ, `release-kind.sh` ghi image tag vào values-kind.yaml | Merge vào main → Argo CD tự sync; rollback bằng `git revert` | **Xong** (self-heal, release, rollback đã test). Chỉ image đã qua Jenkins mới release được |
| M4 | Chịu tải | HPA, metrics-server, k6 | Báo cáo load test: RPS, p95 latency, số pod trước/sau scale | **Xong**: 234 req/s, p95 384ms, 2→6 pod (docs/learn/M4) |
| M5 | Observability | kube-prometheus-stack, Grafana dashboard, Alertmanager → Telegram, Loki hoặc ELK/Vector | Tắt DB → alert tới Telegram < 3 phút | **Xong (trừ Loki)**: alert firing ~1m40s tới Alertmanager, dashboard. tin Telegram sau ~2,5 phút; Loki bỏ có chủ ý (docs/PROJECT_CONTEXT.md mục 9) |
| M6 | AWS bằng Terraform | VPC 3 AZ, EKS managed node group, RDS Multi-AZ, ECR, S3 remote state + DynamoDB lock, IRSA, AWS LB Controller | `terraform apply` từ 0 → app chạy trên EKS; `terraform destroy` sạch; có ước tính chi phí | Code xong, `terraform validate` PASS. **Chưa apply** (cần tài khoản AWS + đồng ý chi phí) |
| M7 | DevSecOps | SonarQube, Trivy (image + IaC), secret scanning, Vault hoặc AWS Secrets Manager | Pipeline chặn image có CVE CRITICAL; không còn secret dạng plaintext | **Phần lớn xong**: Trivy image+IaC, gitleaks, read-only FS (docs/learn/M7). SonarQube, Sealed Secrets bỏ có chủ ý vì quy mô nhỏ (PROJECT_CONTEXT mục 9) |
| M8 | Vận hành & sự cố | Velero backup/restore, runbook, chaos (xoá pod, xoá node, đầy disk) | 3 bài post-mortem viết theo mẫu; restore namespace thành công | **Xong**: RTO 39 s, 3 post-mortem, 2 runbook, chaos tắt node (docs/learn/M8) |

Nguyên tắc chi phí AWS: chỉ bật EKS khi làm M6 và các buổi kiểm thử, `terraform destroy` sau mỗi buổi, đặt AWS Budgets alert trước khi tạo tài nguyên.
