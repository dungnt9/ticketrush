# M1 — Docker, Compose, Jenkins: hiểu để tự làm lại

## 1. Docker multi-stage build

**Là gì:** một Dockerfile có nhiều `FROM`. Stage đầu có SDK để build, stage cuối chỉ có runtime + file đã build.

**Giải quyết gì:** image .NET SDK ~800MB, chứa compiler và công cụ thừa (tăng bề mặt tấn công). Runtime alpine ~110MB.

**Trong TicketRush:** `app/booking-api/Dockerfile`
- `COPY BookingApi.csproj` + `dotnet restore` **trước** `COPY . .` → sửa code không phải tải lại NuGet (layer cache). Giống như bạn đã ghi ở notebook mẫu Node: `COPY package*.json` trước.
- `USER app`: image .NET chính thức có sẵn user không phải root (UID 1654). Notebook (Bài 21) tự tạo user — cả hai đều đúng.

**Kiểm chứng:**
```bash
docker images ticketrush/booking-api          # SIZE ~ 110-130MB
docker run --rm --entrypoint id ticketrush/booking-api:local
# uid=1654(app) gid=1654(app)   <- không phải root
docker history ticketrush/booking-api:local   # xem từng layer
```

**Lỗi hay gặp:**
| Triệu chứng | Nguyên nhân | Cách xử lý |
|---|---|---|
| `Permission denied` khi app ghi file | chạy non-root, thư mục thuộc root | `chown` trong Dockerfile hoặc ghi vào `/tmp` |
| Build lần nào cũng restore lại | `COPY . .` trước `restore` | đổi thứ tự COPY |
| `bind: permission denied` port 80 | non-root không mở được port < 1024 | dùng 8080 (vì vậy nginx-unprivileged dùng 8080) |

## 2. Docker Compose & network

**Thiết kế:** 2 network. `postgres` chỉ ở `backend`; `frontend` chỉ ở `frontend`; `booking-api` ở cả hai. → nếu nginx bị chiếm quyền, kẻ tấn công vẫn không kết nối thẳng DB được.

**Service discovery:** Compose tạo DNS nội bộ: tên service = hostname (`postgres`, `booking-api`). Đây cũng là cách Service trong K8s hoạt động ở M2.

**`depends_on: condition: service_healthy`:** chỉ khởi động API khi `pg_isready` thành công. Không có cái này, API start trước DB → crash.

**Kiểm chứng:**
```bash
docker compose ps                                   # cột STATUS phải (healthy)
docker compose exec frontend sh -c "wget -qO- http://booking-api:8080/healthz"   # OK
docker compose exec frontend sh -c "nc -zv postgres 5432"                        # phải FAIL: bad address
docker compose logs -f booking-api
```

**Troubleshooting:**
| Triệu chứng | Lệnh điều tra | Nguyên nhân thường gặp |
|---|---|---|
| API `unhealthy` | `docker compose logs booking-api` | sai `POSTGRES_PASSWORD`; volume cũ tạo với mật khẩu khác → `docker compose down -v` |
| 502 Bad Gateway từ frontend | `docker compose exec frontend wget -qO- http://booking-api:8080/healthz` | API chưa lên / sai tên service trong nginx.conf |
| `init.sql` không chạy | — | script init chỉ chạy khi volume **trống** |

## 3. Bài toán chống bán trùng

```sql
UPDATE seats SET status='RESERVED' ... WHERE id=$2 AND status='AVAILABLE'
```
PostgreSQL khoá dòng khi UPDATE. Request thứ 2 chờ, rồi thấy `status` đã là `RESERVED` → 0 dòng → API trả 409. Không cần "SELECT rồi mới UPDATE" (cách đó có race condition).

**Câu hỏi phỏng vấn:** "Sao không dùng Redis lock?" → Với 1 DB, ràng buộc trong DB đơn giản và đúng hơn. Redis hữu ích khi cần **giữ chỗ có thời hạn** (hold 10 phút) hoặc giảm tải đọc — có thể thêm ở M4 nếu load test chứng minh DB là nút thắt.

## 4. Jenkins pipeline (`Jenkinsfile`)

| Stage | Làm gì | Vì sao |
|---|---|---|
| Unit tests | `dotnet test` (xUnit v3) trong container SDK | lỗi logic bị chặn trước khi build image |
| Build images | `docker compose build` | build giống hệt local |
| Trivy | quét CVE, fail nếu HIGH/CRITICAL đã có bản vá | chặn lỗ hổng sớm (shift-left) |
| Integration test | dựng stack tạm + chạy smoke test | test hành vi thật, không mock |
| Push | chỉ nhánh `main`, sau khi mọi stage trước đều qua; đẩy vào registry nội bộ `infra/registry` | tag = commit SHA, tag đã có thì không ghi đè. Chỉ image trong registry này mới release được (M3) |
| post always | `down -v`, lưu log | agent sạch cho build sau |

**So với khoá học:** khoá học deploy bằng `cp` jar + `kill -9` + `nohup` trên server. Ở đây CI chỉ tạo **image bất biến**; việc deploy giao cho K8s/ArgoCD (M3).

**Troubleshooting Jenkins:**
| Lỗi | Nguyên nhân |
|---|---|
| `docker: permission denied ... docker.sock` | user `jenkins` chưa thuộc group `docker`: `sudo usermod -aG docker jenkins && sudo systemctl restart jenkins` |
| `There are no nodes with the label 'docker'` | agent chưa gán label |
| Stage Push bị skip | không phải branch `main` — đúng thiết kế |
| `network ticketrush-registry declared as external, but could not be found` | chưa bật registry: `docker compose -f infra/registry/docker-compose.yml up -d` |


## 5. Jenkins chạy thật (2026-12-26): `infra/jenkins/`
**Công cụ:** Jenkins 2.580.3 LTS (JDK 21) + Docker CLI 29.10.2 / compose 5.8.1, docker:29.10.2-dind. Plugin: configuration-as-code 2165.x, job-dsl 3775.x, workflow-aggregator 608.x, git 5.11.1 (70 plugin tính cả phụ thuộc). Không cần cài gì trên Windows ngoài Docker Desktop.

```bash
docker compose -f infra/registry/docker-compose.yml up -d   # registry chứa image đã qua CI
cp infra/jenkins/.env.example infra/jenkins/.env
notepad infra/jenkins/.env                                  # đặt mật khẩu admin (file bị git-ignore)
docker compose -f infra/jenkins/docker-compose.yml up -d --build
# mở http://localhost:8081, đăng nhập bằng user/mật khẩu trong .env
```
**Thiết kế:**
- **Configuration as Code (JCasC):** `casc.yaml` tạo admin, gán label `docker`, khai biến `PUBLISH_HOST`. Job-DSL tạo job Multibranch `ticketrush` trỏ tới GitHub, quét branch mỗi 5 phút (laptop không nhận được webhook từ GitHub). Xoá container đi tạo lại vẫn ra đúng cấu hình đó, không phải click gì trên UI.
- **Docker-in-Docker** theo hướng dẫn chính thức của Jenkins:
  - Controller nói chuyện với daemon `docker` qua TCP + TLS.
  - Hai container mount **cùng volume `jenkins-home` ở cùng đường dẫn**, nên `docker run -v "$PWD":/work` trong Jenkinsfile trỏ tới đúng workspace phía daemon.
  - Nếu chỉ mount `/var/run/docker.sock` của Docker Desktop thì `$PWD` là đường dẫn trong container Jenkins, daemon không thấy, và mount sẽ ra thư mục rỗng.

**Các build thật và lỗi tìm ra:**
| Build | Kết quả | Nguyên nhân | Sửa |
|---|---|---|---|
| #1 | FAIL ở Build images | `required variable POSTGRES_PASSWORD is missing`: `.env` chỉ được tạo ở stage Integration test, mà `docker compose build` đã cần file này | thêm stage `Prepare` tạo `.env` ngay từ đầu |
| #2 | FAIL ở Build images | `apk upgrade`: `APKINDEX ... I/O error`, mirror Alpine trục trặc tạm thời | `options { retry(2) }` cho stage build |
| #3 | FAIL ở Trivy (frontend) | mỗi lần chạy Trivy tải lại DB 150MB, mất 5 phút, chạm timeout mặc định 5 phút | volume `trivy-cache`, `--timeout 15m`, `--scanners vuln` (secret đã có gitleaks lo) |
| #4 | ABORTED (timeout 30 phút) ở Integration test | tải `postgres:16-alpine` trong dind quá chậm vì internet của máy lúc đó (google.com 22 s) | nạp image có sẵn từ host: `docker save postgres:16-alpine \| docker exec -i jenkins-docker-1 docker load` |
| #5 | **SUCCESS** | — | Trivy: booking-api 0, frontend 0; smoke 1×200 / 49×409. Nhưng log in ra `POSTGRES_PASSWORD=...` vì Jenkins chạy `sh -x` |
| #6 | **SUCCESS** | — | `set +x` + `umask 077` khi tạo `.env`; grep log: 0 dòng chứa mật khẩu |

Smoke test trong CI gọi `http://$PUBLISH_HOST:8088`. Lý do: các container do pipeline tạo chạy trên daemon dind, nên cổng publish nằm ở host `docker`, không phải `localhost` của container Jenkins.

**Troubleshooting thêm:**
| Triệu chứng | Lệnh | Nguyên nhân |
|---|---|---|
| Jenkins 503, log `Failed ConfigurationAsCode.init` | `docker logs jenkins-jenkins-1 \| grep -A6 Compilation` | lỗi cú pháp Job-DSL (ví dụ dùng `#` thay vì `//` cho comment Groovy) |
| `up --build` dừng ở `additional privileges requested: pass "--allow=fs.read=..."` | — | buildx bake hỏi quyền đọc file mà terminal không trả lời được: `COMPOSE_BAKE=false docker compose -f infra/jenkins/docker-compose.yml build`, rồi `up -d` |
| `Cannot connect to the Docker daemon` | `docker exec jenkins-jenkins-1 docker version` | container dind chưa chạy, hoặc thiếu cert ở `/certs/client` |
| `docker run -v "$PWD":/x` thấy thư mục rỗng | — | daemon không cùng filesystem với workspace (xem phần thiết kế ở trên) |
## Tự luyện (không nhìn code)
1. Viết lại Dockerfile booking-api từ trí nhớ, so sánh kích thước image.
2. Bỏ `AND status='AVAILABLE'` khỏi câu UPDATE, chạy smoke test → quan sát test FAIL. Giải thích vì sao.
3. Cố tình đặt sai mật khẩu DB, điều tra chỉ bằng `docker compose ps/logs`.

## 6. Unit test (`app/booking-api.Tests`)
- **xUnit v3 + `WebApplicationFactory<Program>`:** chạy chính app thật trong bộ nhớ (routing, validate, health check), chỉ thay `ISeatRepository` bằng bản giả và dùng một chuỗi kết nối DB cố ý không kết nối được.
- **8 test:**
  - đặt ghế: 200 / 409 / 400 (×2);
  - 50 request song song → đúng 1 người thắng;
  - `/healthz` vẫn 200 khi không có DB, `/readyz` trả 503;
  - `/metrics` có dữ liệu.
- **Bẫy của .NET 10:** `dotnet test` chỉ chạy được với Microsoft.Testing.Platform. Phải có `app/global.json` với `"test": {"runner": "Microsoft.Testing.Platform"}`, và **không** dùng `Microsoft.NET.Test.Sdk` / `xunit.runner.visualstudio` (2 gói đó thuộc VSTest cũ).
- **Unit test không thay được integration test.** Bản giả dùng `ConcurrentDictionary`. Câu `UPDATE ... WHERE status='AVAILABLE'` thật chỉ được kiểm chứng khi chạy với PostgreSQL (stage Integration test).
