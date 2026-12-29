# Lỗi hay gặp khi cài

| Hiện tượng | Cách sửa |
|---|---|
| `command not found` ngay sau khi cài | mở terminal mới. Vẫn lỗi: tìm file `.exe` trong `%LOCALAPPDATA%\Microsoft\WinGet\Packages`, thêm thư mục đó vào PATH |
| Docker Desktop không khởi động | kiểm tra ảo hoá và `wsl --version` ([01](01-tools.md)); chạy `wsl --update` |
| `port is already allocated` | cổng 8088: đổi `FRONTEND_PORT` trong `.env`. Cổng 8090: đổi `hostPort` trong `infra/kind/cluster.yaml`. Cổng 5001, 8081 hoặc không muốn đổi: tìm chương trình đang giữ cổng bằng PowerShell `Get-Process -Id (Get-NetTCPConnection -LocalPort 5001 -State Listen).OwningProcess`, rồi tắt nó |
| `kind-up.sh` hết thời gian chờ | mạng chậm khi tải image. Chạy lại script, nó làm tiếp phần còn thiếu |
| Pod `ImagePullBackOff` với image `localhost:5001/ticketrush/...` | registry chưa chạy hoặc thiếu image: chạy lại `bash scripts/kind-up.sh` |
| Argo CD báo `no matches for kind "ServiceMonitor"` | chưa cài monitoring: [03](03-kubernetes-kind.md) mục 2 |
| `ticketrush.localtest.me` không mở được | DNS của mạng chặn tên trỏ về máy nội bộ. Thêm `127.0.0.1 ticketrush.localtest.me` vào `C:\Windows\System32\drivers\etc\hosts` |
| Máy rất chậm, pod khởi động lại liên tục | thiếu RAM: chỉ chạy một trong ba: Compose, kind, VMware |
