# M7 — DevSecOps: quét lỗ hổng, quét secret, hardening (hiểu để tự làm lại)

## 0. Công cụ (đều chạy bằng Docker, không cài gì trên Windows)
| Công cụ | Phiên bản | Quét gì | Lệnh |
|---|---|---|---|
| Trivy | 0.77.0 (`aquasec/trivy`) | CVE trong image (gói OS + thư viện), cấu hình sai trong Terraform/Helm | mục 2 |
| gitleaks | v8.30.1 (`zricethezav/gitleaks`) | Secret (token, key, password) trong **toàn bộ lịch sử Git** | mục 2 |

Mẹo: tạo volume cache để không phải tải lại DB lỗ hổng: `docker volume create trivy-cache`.

## 1. Vì sao "shift left"
Lỗi bảo mật phát hiện ở CI chỉ tốn một commit để sửa. Phát hiện sau khi lên production thì tốn một sự cố. Pipeline có 3 cổng bảo mật, chạy theo thứ tự:
- `gitleaks`: dừng ngay nếu lộ secret.
- `trivy config`: kiểm tra cấu hình hạ tầng.
- `trivy image`: chặn image có CVE HIGH/CRITICAL **đã có bản vá** (`--ignore-unfixed`, vì CVE chưa có bản vá thì chặn cũng không sửa được).

## 2. Lệnh (Git Bash, ở thư mục repo)
```bash
# Image
MSYS_NO_PATHCONV=1 docker run --rm -v //var/run/docker.sock:/var/run/docker.sock -v trivy-cache:/root/.cache \
  aquasec/trivy:0.77.0 image --exit-code 1 --ignore-unfixed --severity HIGH,CRITICAL ticketrush/frontend:local
# IaC (mỗi lần một thư mục)
MSYS_NO_PATHCONV=1 docker run --rm -v "$PWD:/repo" -v trivy-cache:/root/.cache aquasec/trivy:0.77.0 config \
  --exit-code 1 --severity HIGH,CRITICAL --ignorefile /repo/.trivyignore --skip-dirs '**/.terraform' /repo/infra
# Secret trong lịch sử Git
MSYS_NO_PATHCONV=1 docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:v8.30.1 git /repo --redact
```
`MSYS_NO_PATHCONV=1`: chặn Git Bash tự đổi `/repo` thành đường dẫn Windows.

## 3. Kết quả thật (2026-12-26)
| Quét | Trước | Đã làm | Sau |
|---|---|---|---|
| Image booking-api | 13 HIGH (busybox, openssl) | `apk upgrade` trong runtime stage | **0** |
| Image frontend | 75 HIGH + 3 CRITICAL (nginx 1.27 cũ: openssl, brotli, musl, curl...) | nginx-unprivileged 1.31.7 + `apk upgrade` | **0** |
| Runtime | **.NET 8 hết hỗ trợ 11/2026**, Node 20 hết hỗ trợ 04/2026 | lên .NET 10 LTS (Npgsql 10.0.4), Node 24 LTS | smoke test PASS trên Compose và kind |
| Helm | KSV-0014 (root FS ghi được) ×3, KSV-0118 (Postgres không có securityContext) | `readOnlyRootFilesystem: true` + emptyDir `/tmp`; Postgres chạy thẳng uid 70 (không qua root → gosu) | **0** |
| Terraform | AWS-0041 (EKS API mở cho 0.0.0.0/0) | biến bắt buộc `cluster_admin_cidrs`, có validation cấm 0.0.0.0/0; bật private endpoint | sửa xong |
| Terraform (chấp nhận rủi ro) | AWS-0040, AWS-0104, AWS-0132 | ghi lý do trong `.trivyignore` | exit 0 |
| gitleaks | — | — | 19 commit, **no leaks found** |

Kiểm chứng trên cluster:
- `touch /x` trả về `Read-only file system`, còn `/tmp` vẫn ghi được.
- Postgres chạy với `uid=70`; dữ liệu cũ vẫn còn (200 ghế).
- Zero-downtime khi đổi image: 313 request, 0 lỗi.
- Argo CD `Synced Healthy`.

## 4. Bài học
- **Base image cũng có ngày hết hạn.** Không quét thì không biết frontend có 3 CRITICAL. Nên quét lại định kỳ (cron), không chỉ khi có commit, vì CVE mới xuất hiện hằng ngày.
- **Chấp nhận rủi ro là hợp lệ nếu có ghi chép.** Mỗi dòng trong `.trivyignore` kèm lý do và điều kiện để xem lại. Phỏng vấn hay hỏi: "Làm gì khi scanner báo lỗi mà không sửa được?"
- **Đừng tin tên phiên bản trong blog.** Lấy tag mới nhất thật từ registry (Docker Hub API), rồi build và chạy test.
- Smoke test trên kind từng FAIL vì hết ghế sau load test. Đó là lỗi **dữ liệu test**, không phải lỗi mới. Phải đọc output trước khi kết luận.

## 5. Chưa làm
- SonarQube (phân tích chất lượng code, SAST).
- External Secrets / Sealed Secrets: secret DB hiện tạo bằng `kubectl create secret` lúc deploy, chưa quản lý trong Git dưới dạng mã hoá.
- Ký image (cosign) và chỉ cho chạy image đã ký (Kyverno).

## Tự luyện
1. Cố ý commit một chuỗi giống AWS key (`AKIA...`) lên một branch thử, xem gitleaks bắt được không, rồi học cách xoá khỏi lịch sử.
2. Bỏ `apk upgrade` khỏi Dockerfile, build lại và quét. Đếm số CVE quay lại.
3. Bỏ emptyDir `/tmp` của frontend. Xem pod lỗi thế nào (`kubectl logs`) và giải thích.
