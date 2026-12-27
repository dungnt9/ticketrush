# M8 — Backup/restore (Velero), chaos test, runbook, post-mortem: hiểu để tự làm lại

## 0. Công cụ (trong cluster, không cài gì trên Windows)
| Công cụ | Phiên bản | Vai trò |
|---|---|---|
| Velero (Helm chart `vmware-tanzu/velero`) | chart 12.2.6, Velero 1.18.2 | Backup/restore object K8s + dữ liệu volume |
| velero-plugin-for-aws | v1.14.5 (bảng tương thích: 1.14.x ↔ Velero 1.18.x) | Ghi backup vào storage chuẩn S3 |
| SeaweedFS | 4.59 (`chrislusf/seaweedfs`) | Storage S3 trong lab. MinIO đã ngừng phát hành image Docker, nên không dùng được |
| kopia (có sẵn trong Velero node-agent) | — | Copy file của volume, có khử trùng lặp |

Không cần CLI `velero`. Mọi thao tác dùng CRD `Backup`, `Restore`, `Schedule` qua `kubectl`.

Cài đặt: `./scripts/backup-up.sh`. Script này chạy lại nhiều lần vẫn an toàn (idempotent) và tự sinh key S3 vào Secret.

## 1. Velero hoạt động thế nào
```
Backup CR ─> velero server ─> đọc object K8s (JSON) ──────────────> S3 bucket "velero"
                         └─> pre-hook: pg_dump trong postgres-0
                         └─> node-agent (DaemonSet, hostPath /var/lib/kubelet/pods)
                                └─ kopia copy volume được opt-in ──> S3
Restore CR ─> tạo lại object ─> chèn init container "restore-wait" ─> node-agent ghi lại dữ liệu ─> app chạy
```
Có 2 cách backup volume:
- **Snapshot:** EBS hoặc CSI snapshot. Nhanh, chụp ở mức đĩa.
- **File-system backup:** copy từng file.

kind không có snapshot, nên dùng cách thứ hai.

## 2. GitOps không thay được backup
Argo CD dựng lại được **cấu hình** từ Git, nhưng **dữ liệu** thì không. Nếu xoá namespace mà không có backup, Argo tạo lại app với DB rỗng và 200 ghế "AVAILABLE": nhìn thì có vẻ chạy, thật ra đã mất hết đơn hàng. Vì vậy `dr-restore.sh` phải **tạm dừng Argo CD auto-sync** trong lúc restore.

## 3. Kết quả kiểm thử (2026-12-26)
| Test | Kết quả |
|---|---|
| BackupStorageLocation | `Available` |
| Backup lần 1 | `Completed` nhưng **thiếu volume data**. Xem sự cố 1 |
| Backup lần 3 (sau khi sửa) | Completed trong 16 s; volume `postgres-0/backup` (dump 8 KB); `hooksAttempted: 1` |
| **DR: xoá namespace `ticketrush`** | app trả về 404. Chạy `dr-restore.sh dr-test-3`: restore Completed sau 27 s, **RTO 39 s**. Dòng đánh dấu `5|RESERVED|dr-marker` và `7|RESERVED|dr-marker-2` đã quay lại; smoke test PASS; Argo `Synced Healthy` |
| Chaos: tắt worker2 (có API pod), chưa sửa | 22/50 lỗi trong khoảng 50 s |
| Sau khi thêm retry ở frontend nginx | 14/50 lỗi |
| Sau khi thêm retry ở ingress | **1 lỗi / ~300 request** (node chết có 1 frontend + 2 API pod) |
| Chaos: tắt node chứa Postgres | **100 % lỗi** khi node tắt (SPOF, có post-mortem) |

Bằng chứng nằm ở `loadtest/results/chaos-*.txt`.

## 4. Sự cố gặp khi làm
1. **Volume `data` của Postgres không được backup.** PV do local-path của kind cấp là kiểu `hostPath`, mà Velero file-system backup **không hỗ trợ hostPath**. Sửa: pre-hook ghi `pg_dump -Fc` vào một emptyDir `/backup`, và chỉ opt-in volume đó (`backup.velero.io/backup-volumes: backup`).
   - Bài học: dump logic cũng tốt hơn copy file của DB đang chạy (copy file có thể lấy phải trạng thái ghi dở).
2. **Restore kẹt hơn 8 phút, pod báo `Init:CreateContainerConfigError`.** Init container `restore-wait` của Velero chạy bằng user `cnb` (tên, không phải số), xung đột với `runAsNonRoot`. Đây đúng là lỗi đã gặp ở M2.
   - Postgres không bị vì pod có `runAsUser: 70`.
   - Sửa: chỉ backup volume cần thiết. Pod không có volume restore thì không bị chèn init container.
3. **Smoke test báo FAIL sau load test** chỉ vì hết ghế. Phải đọc output trước khi kết luận.

## 5. Middle DevOps cần nắm
- **RPO** (mất tối đa bao nhiêu dữ liệu) và **RTO** (mất bao lâu để chạy lại): phải *đo* bằng test, không phải đoán.
- Backup chưa từng restore thử thì coi như chưa có backup.
- Quy tắc 3-2-1: 3 bản, 2 loại phương tiện, 1 bản ở nơi khác. Ở đây SeaweedFS nằm **trong cùng cluster**, nên cluster mất là backup mất theo. Trên AWS phải dùng S3 ở account/region khác, bật versioning + Object Lock.
- Chaos engineering: đặt giả thuyết → tạo lỗi có kiểm soát → đo → sửa → đo lại.
- Post-mortem không đổ lỗi cho người (blameless), phải có số liệu và action item.

## Tự luyện
1. Chạy `./scripts/chaos-node-down.sh ticketrush-worker2 90` khi chưa có annotation ở ingress (dùng `git revert` trên nhánh thử). So sánh số lỗi.
2. Xoá riêng bảng `seats` (`DROP TABLE seats CASCADE`), rồi restore chỉ bằng `pg_restore`, không dùng Velero.
3. Tính RPO thật nếu schedule chạy lúc 02:00 và sự cố xảy ra lúc 01:59.
4. Viết post-mortem cho sự cố Grafana ở M5 theo mẫu trong `docs/postmortems/README.md`.
