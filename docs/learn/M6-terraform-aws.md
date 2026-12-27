# M6 — AWS bằng Terraform: hiểu để tự làm lại

> **Trạng thái:** code đã viết và kiểm tra bằng `terraform fmt` / `terraform validate`.
> **Chưa `terraform apply` lên AWS thật** — cần tài khoản AWS của bạn và sẽ phát sinh chi phí.

## 0. Cần cài / chuẩn bị
| Công cụ | Cài | Kiểm tra |
|---|---|---|
| Terraform ≥ 1.10 | `winget install Hashicorp.Terraform` | `terraform version` |
| AWS CLI v2 | `winget install Amazon.AWSCLI` | `aws --version` |
| Tài khoản AWS | https://aws.amazon.com/free — bật **MFA cho root**, tạo IAM user/Identity Center cho công việc hằng ngày | `aws sts get-caller-identity` |

Không dùng root account để chạy Terraform. Cấu hình credential: `aws configure sso` (khuyến nghị) hoặc `aws configure`.

## 1. Kiến trúc
```
                       Internet
                          │
                ┌─────────┴─────────┐  VPC 10.20.0.0/16, 3 AZ (ap-southeast-1a/b/c)
                │  public subnets   │  ALB (do AWS Load Balancer Controller tạo), NAT Gateway
                ├───────────────────┤
                │  private subnets  │  EKS managed node group (t3.medium SPOT)
                ├───────────────────┤
                │ database subnets  │  RDS PostgreSQL 16 (Multi-AZ: tuỳ chọn)
                └───────────────────┘
  ECR: ticketrush/booking-api, ticketrush/frontend (tag immutable, scan on push)
  Secrets Manager: mật khẩu DB do RDS tự sinh
  AWS Budgets: email khi chi phí vượt ngưỡng
```

## 2. Cấu trúc code
```
infra/terraform/
├── bootstrap/            # chạy 1 lần: S3 bucket chứa state (versioning, encryption, block public)
└── envs/dev/
    ├── versions.tf       # phiên bản Terraform/provider, default_tags
    ├── backend.tf        # state trên S3, khoá bằng S3 lockfile
    ├── variables.tf      # mọi tham số có description + giá trị mặc định
    ├── network.tf        # module VPC
    ├── eks.tf            # module EKS + add-on + node group + Pod Identity cho EBS CSI
    ├── rds.tf            # security group + module RDS
    ├── ecr.tf            # repository + lifecycle policy
    ├── budget.tf         # AWS Budgets
    ├── outputs.tf
    └── terraform.tfvars.example
```
Mỗi file một mảng hạ tầng — người review mở đúng file cần xem.
Dùng module cộng đồng [terraform-aws-modules](https://github.com/terraform-aws-modules) (VPC, EKS, RDS): đây là cách phần lớn team làm thay vì tự viết hàng trăm resource.

## 3. Các quyết định thiết kế (và câu hỏi phỏng vấn tương ứng)
| Quyết định | Lý do | Đánh đổi |
|---|---|---|
| State trên S3 + `use_lockfile` | làm việc nhóm, không mất state khi đổi máy; khoá tránh 2 người apply cùng lúc | phải bootstrap bucket trước |
| Bucket state `prevent_destroy` + versioning | mất state = Terraform "quên" toàn bộ hạ tầng | — |
| Worker node ở private subnet | node không có IP public | cần NAT Gateway (~tốn tiền nhất trong dev) |
| `single_nat_gateway = true` | rẻ hơn ~3 lần | 1 AZ chết → node ở AZ khác mất outbound |
| Node SPOT | rẻ hơn nhiều | AWS có thể thu hồi node (app phải chịu được — đã có PDB, nhiều replica) |
| RDS thay StatefulSet | backup, patch, failover do AWS lo | tốn tiền; `postgres.enabled=false` trong Helm |
| `manage_master_user_password` | mật khẩu do RDS sinh, nằm trong Secrets Manager — không có trong Git hay tfvars | app cần đọc từ Secrets Manager (External Secrets Operator — M7) |
| ECR `IMMUTABLE` | tag commit SHA luôn trỏ đúng 1 image | không ghi đè được tag |
| EKS Pod Identity | pod nhận quyền IAM mà không cần access key | — |

## 4. Quy trình chạy (khi bạn sẵn sàng tốn tiền)
```bash
# 1) Bootstrap state bucket (1 lần)
cd infra/terraform/bootstrap
terraform init
terraform apply -var="state_bucket_name=ticketrush-tfstate-<số ngẫu nhiên>"

# 2) Môi trường dev
cd ../envs/dev
cp terraform.tfvars.example terraform.tfvars      # điền email nhận cảnh báo chi phí
terraform init -backend-config="bucket=ticketrush-tfstate-<...>"
terraform plan -out=tfplan                         # ĐỌC KỸ plan trước khi apply
terraform apply tfplan                             # ~15-20 phút (EKS lâu nhất)

aws eks update-kubeconfig --name ticketrush-dev --region ap-southeast-1
kubectl get nodes

# 3) Kết thúc buổi học — BẮT BUỘC
terraform destroy
```

## 5. Chi phí (ước tính — kiểm tra lại bằng https://calculator.aws trước khi apply)
Thành phần tốn tiền chính khi chạy: EKS control plane (tính theo giờ), NAT Gateway (theo giờ + GB), node EC2, RDS, EBS, ALB. **Chạy vài giờ mỗi buổi rồi `destroy`** thay vì để 24/7. Budget alert nằm ngay trong stack.

## 6. Troubleshooting
| Lỗi | Nguyên nhân | Cách xử lý |
|---|---|---|
| `Error acquiring the state lock` | lần apply trước bị ngắt | chắc chắn không ai đang chạy → `terraform force-unlock <ID>` |
| `AccessDenied` | IAM user thiếu quyền | `aws sts get-caller-identity` kiểm tra đúng tài khoản/role |
| `kubectl: You must be logged in` | chưa có access entry / sai profile | `aws eks update-kubeconfig ...`, kiểm tra `AWS_PROFILE` |
| `destroy` treo ở VPC/subnet | còn ALB/ENI do controller trong cluster tạo | xoá Ingress/Service LoadBalancer trước khi destroy |
| Node `NotReady` sau khi tạo | vpc-cni chưa sẵn sàng | add-on `before_compute = true` (đã cấu hình) |

## Tự luyện
1. Đọc output `terraform plan` và đếm số resource sẽ tạo; giải thích 5 resource bất kỳ.
2. Đổi `single_nat_gateway = false`, chạy `plan` → thấy thêm gì? Chi phí đổi thế nào?
3. Viết lại `ecr.tf` thành một module riêng `modules/ecr` có `variables.tf`/`outputs.tf`.
