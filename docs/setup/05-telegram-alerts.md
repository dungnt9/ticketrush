# 05 — Nhận cảnh báo qua Telegram (tuỳ chọn)

Khi database hoặc API hỏng, điện thoại nhận tin nhắn. Miễn phí.

> Trạng thái 2026-12-28: tạo bot, tự tìm chat id và gửi tin thử đã chạy thật. Cảnh báo thật từ cụm (mục 3): **chưa chạy**.

**Cần có trước:** đã xong [03](03-kubernetes-kind.md) mục 1 và 2 (cụm kind và monitoring), và một tài khoản Telegram.
Chưa có Telegram: cài ứng dụng trên điện thoại, đăng ký bằng số điện thoại, rồi mở https://web.telegram.org trên máy tính và quét mã QR.

## 1. Tạo bot
Bot là tài khoản tự động, dùng để gửi tin cho bạn.

1. Trong Telegram, tìm **@BotFather** (có dấu tích xanh), bấm **Start**.
2. Gửi `/newbot`.
3. Gửi tên hiển thị, ví dụ `TicketRush Alerts`.
4. Gửi username: chưa ai dùng và kết thúc bằng `bot`, ví dụ `ticketrush_tenban_bot`.
5. BotFather trả về **token** dạng `123456789:ABC...`. Ai có token đều điều khiển được bot: không gửi cho ai, không đưa vào Git.
6. Bấm vào link `t.me/...` của bot, bấm **Start**, gửi một chữ bất kỳ. Bot chỉ nhắn được cho người đã nhắn nó trước.

## 2. Nối vào hệ thống cảnh báo
Trong Git Bash, tại thư mục `ticketrush`:
```bash
bash scripts/setup-telegram-alerts.sh
```
Dán token (chuột phải → Paste; màn hình không hiện gì là đúng), rồi Enter.
Script kiểm tra token, tự tìm chat id, gửi một tin thử, cất token trong Secret của Kubernetes và cấu hình Alertmanager.

Kết quả đúng: Telegram nhận `TicketRush: the bot can reach you`, màn hình in `Done`.

## 3. Thử cảnh báo thật
Tắt database:
```bash
# Nếu đã cài Argo CD: tạm tắt tự sửa, nếu không nó bật lại database ngay
kubectl -n argocd patch application ticketrush-kind --type merge -p '{"spec":{"syncPolicy":{"automated":{"selfHeal":false}}}}'
kubectl -n ticketrush scale statefulset postgres --replicas=0
```
Chờ 2–3 phút: Telegram nhận tin có `PostgresNotReady`. Sau đó bật lại:
```bash
kubectl -n ticketrush scale statefulset postgres --replicas=1
kubectl -n argocd patch application ticketrush-kind --type merge -p '{"spec":{"syncPolicy":{"automated":{"selfHeal":true}}}}'
```
Vài phút sau có tin `Resolved`. Chưa cài Argo CD thì bỏ qua hai lệnh `patch`.

## 4. Khi có lỗi
| Hiện tượng | Cách sửa |
|---|---|
| `Telegram refused the token` | chép thiếu token. Xem lại: @BotFather → `/mybots` → chọn bot → **API Token** |
| `No message found` | chưa nhắn cho bot: làm lại mục 1 bước 6, rồi chạy lại script |
| `Monitoring is not installed` | làm [03](03-kubernetes-kind.md) mục 2 |
| Có tin thử nhưng không có cảnh báo | `kubectl -n monitoring logs alertmanager-monitoring-kube-prometheus-alertmanager-0 -c alertmanager --tail=20` |
| Lỡ để lộ token | @BotFather → `/revoke` → chọn bot, rồi chạy lại script với token mới |

Tạo lại cụm kind thì chạy lại mục 2, vì token chỉ nằm trong cụm. Cách hoạt động: [M5](../learn/M5-observability.md).
