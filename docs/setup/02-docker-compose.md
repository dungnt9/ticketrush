# 02 — Chạy bằng Docker Compose

```bash
cp .env.example .env
notepad .env                         # đổi POSTGRES_PASSWORD, lưu, đóng Notepad
docker compose up -d --build --wait  # lần đầu vài phút vì phải tải image
bash scripts/smoke-test.sh           # dòng cuối phải là PASS
```
Mở http://localhost:8088.

- Đổi cổng: sửa `FRONTEND_PORT` trong `.env`.
- Dừng: `docker compose down`. Thêm `-v` để xoá cả dữ liệu.

**Tuỳ chọn, Jenkins:** [M1 mục 5](../learn/M1-docker-compose-jenkins.md).

Tiếp: [03 Kubernetes](03-kubernetes-kind.md)
