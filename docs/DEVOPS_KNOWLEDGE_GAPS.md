# Khoảng cách kiến thức (so với JD Middle DevOps / AWS Cloud Engineer)

> Phân loại dựa trên **nội dung notebook**, không phải đánh giá bạn đã thành thạo. "Có trong notebook" ≠ "đã làm được". Bạn tự chuyển mục sang nhóm 1 sau khi tự làm lại không cần nhìn hướng dẫn.

Căn cứ JD: các tin tuyển Middle DevOps tại Việt Nam (Saigon Technology, KMS, SmartDev, giftee, ...) thường yêu cầu AWS + Terraform + Kubernetes/EKS + CI/CD + Bash; bảng "Middle 2–4 YOE" bạn tự ghi trong trang **DevOps** của notebook khớp với điều này.

## 1. Đã học và áp dụng ngay được trong TicketRush
- Docker / Dockerfile tối ưu / Compose
- Git workflow, tag, protected branch
- Jenkins pipeline cơ bản, credentials, parameters

## 2. Đã học nhưng chưa áp dụng (sẽ áp dụng ở M2–M8)
- K8s core: Deployment, Service, Ingress, ConfigMap, Secret, probes, requests/limits, HPA, PV/PVC
- Helm, ArgoCD
- Prometheus/Grafana, ELK/Vector, cảnh báo Telegram
- Trivy, SonarQube, Vault
- Velero

## 3. Mới hiểu một phần — cần thực hành thêm
- **Terraform**: notebook chỉ có định nghĩa + mục lục bài học. JD gần như luôn yêu cầu → **ưu tiên số 1**.
- **AWS thực hành**: ghi chú SAA rất tốt về lý thuyết, nhưng chưa có lab VPC/EKS/IAM bằng code.
- **Ansible**: chỉ có định nghĩa.
- **Bash scripting** (vòng lặp, điều kiện, `set -euo pipefail`, xử lý lỗi): nằm rải rác.
- Networking trong K8s (CNI, DNS nội bộ, NetworkPolicy): NetworkPolicy chỉ nhắc 3 lần.

## 4. Chưa học nhưng cần cho project / JD
- Terraform module, remote state (S3 + DynamoDB lock), workspace/đa môi trường
- EKS: IRSA, AWS Load Balancer Controller, managed node group, cluster autoscaler/Karpenter
- AWS Secrets Manager / SSM Parameter Store, KMS
- CloudWatch alarm, AWS Budgets bằng code
- Load testing (k6), đọc p95/p99
- SLI/SLO cơ bản, viết post-mortem

## 5. Nâng cao — học sau khi có việc
- Service mesh (Istio/Linkerd), OpenTelemetry tracing đầy đủ
- Policy-as-code (Kyverno/OPA), Karpenter nâng cao
- Multi-account (AWS Organizations, Control Tower), Backstage/IDP

## Chứng chỉ gợi ý (theo bảng trong notebook)
1. **AWS SAA-C03** — bạn đã có ghi chú khoá học, gần nhất để thi.
2. **CKA** (hoặc CKAD, bạn đã bắt đầu ghi chú 8/2026).
3. Terraform Associate — sau M6.
