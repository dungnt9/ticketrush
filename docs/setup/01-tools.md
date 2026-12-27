# 01 — Cài công cụ

## 1. Bật ảo hoá
Mở **Task Manager → Performance → CPU**. Dòng **Virtualization** phải là `Enabled`.
Nếu `Disabled`: khởi động lại, vào BIOS (thường F2 hoặc Del), bật *Intel VT-x* hoặc *AMD SVM*.

## 2. WSL 2 (Docker Desktop cần)
Mở **PowerShell bằng quyền admin**:
```powershell
wsl --install --no-distribution
```
Khởi động lại Windows, rồi kiểm tra: `wsl --version`.

## 3. Công cụ
Trong PowerShell (`winget` có sẵn trên Windows 11):
```powershell
winget install -e --id Git.Git
winget install -e --id Docker.DockerDesktop
winget install -e --id Kubernetes.kubectl
winget install -e --id Kubernetes.kind
winget install -e --id Helm.Helm
winget install -e --id Microsoft.VisualStudioCode   # tuỳ chọn
```
Mở **Docker Desktop**, chấp nhận điều khoản, chờ tới khi báo *Running*. Không cần đăng nhập.

| Công cụ | Để làm gì | Bản đã dùng |
|---|---|---|
| Git (kèm **Git Bash**) | lấy code, chạy script `.sh` | 2.56 |
| Docker Desktop | build và chạy container | Engine 29.9 |
| kubectl | điều khiển Kubernetes | v1.36 |
| kind | tạo cụm Kubernetes bằng container | v0.33.0 |
| Helm | cài ứng dụng lên Kubernetes | v4.3.3 |

Cài khi học tới: `GrafanaLabs.k6` (M4), `Hashicorp.Terraform` và `Amazon.AWSCLI` (M6).

## 4. Lấy code và kiểm tra
Mở **Git Bash** mới (terminal cũ chưa nhận công cụ vừa cài):
```bash
git clone https://github.com/dungnt9/ticketrush.git
cd ticketrush
bash scripts/check-tools.sh      # phải in READY
```
Từ đây mọi lệnh chạy trong Git Bash, tại thư mục `ticketrush`, trừ chỗ ghi PowerShell.

Tiếp: [02 Docker Compose](02-docker-compose.md)
