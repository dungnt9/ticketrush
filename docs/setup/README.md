# Cài đặt từ máy trắng

Dành cho máy Windows 11 chưa có gì. Làm theo thứ tự; dừng ở bước nào cũng có thứ chạy được.

| Bước | Kết quả | RAM trống cần |
|---|---|---|
| [01 Cài công cụ](01-tools.md) | đủ công cụ, có code | — |
| [02 Chạy bằng Docker Compose](02-docker-compose.md) | app chạy ở `localhost:8088` | 3 GB |
| [03 Chạy trên Kubernetes](03-kubernetes-kind.md) | cụm 3 node, monitoring, Argo CD | 6 GB |
| [04 Lab máy ảo VMware](04-vmware-lab.md) (nâng cao) | cụm kubeadm trên 3 VM | 6 GB |
| [05 Cảnh báo Telegram](05-telegram-alerts.md) (tuỳ chọn, sau bước 03) | tin nhắn trên điện thoại khi hệ thống hỏng | như bước 03 |

**Máy tối thiểu:** 16 GB RAM, 4 luồng CPU, trống 60 GB ổ đĩa. Bước 02 chạy được với 8 GB RAM.

**Không cần:** tài khoản AWS (bài M6 chỉ đọc và `validate`), .NET SDK, Node.js, PostgreSQL. Tất cả build trong container.

Bị lỗi: xem [Lỗi hay gặp](troubleshooting.md). Cài xong: học theo [docs/learn](../learn/README.md).
