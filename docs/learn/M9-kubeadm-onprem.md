# M9 — Kubernetes trên máy ảo (kubeadm + Calico): hiểu để tự làm lại

Cùng Helm chart với M2, chỉ thay cụm bên dưới: kind (container) → 3 máy ảo thật trên VMware.

## 1. Làm lại từ đầu
Tắt lab ClinicUp trước (hai lab không chạy cùng lúc vì RAM). Cần khoảng 6 GB RAM trống.

```bash
powershell -ExecutionPolicy Bypass -File infra/onprem/vmware/New-LabVms.ps1   # 1. tạo/bật 3 VM
bash infra/onprem/bootstrap-cluster.sh                  # 2. dựng cụm
bash infra/onprem/deploy-app.sh                         # 3. đưa app lên
bash scripts/smoke-test.sh http://ticketrush.192-168-77-42.sslip.io:30080     # 4. kiểm tra
powershell -ExecutionPolicy Bypass -File infra/onprem/vmware/Stop-LabVms.ps1  # 5. tắt lab
```
Dùng `kubectl` với cụm này: `export KUBECONFIG=$PWD/kubeconfig-onprem`. Cả 3 script chạy lại được nhiều lần.

## 2. Ai làm việc gì
| Lớp | Công cụ | File |
|---|---|---|
| Máy ảo | ovftool import Ubuntu cloud image, `vmrun` bật/tắt | `infra/onprem/vmware/` |
| User, SSH key, IP tĩnh | cloud-init, đọc từ đĩa `seed.iso` nhãn `cidata` | `vmware/cloud-init/` |
| Chuẩn bị node | tắt swap, `br_netfilter`, `ip_forward`, containerd, kubelet | `common.sh` |
| Control plane | `kubeadm init` | `master.sh` |
| Mạng pod | Calico, pod CIDR `10.244.0.0/16` | `master.sh` |
| Worker | `kubeadm join` bằng token | `bootstrap-cluster.sh` |
| Ổ đĩa, ingress, app | local-path-provisioner, ingress-nginx NodePort 30080, Helm | `deploy-app.sh` |

## 3. Những điều phải hiểu
- **Node `NotReady` sau `kubeadm init` là bình thường**: chưa có CNI thì pod chưa có mạng.
- **Pod CIDR không được trùng mạng máy ảo.** Calico mặc định `192.168.0.0/16`, trùng VMnet8 `192.168.77.0/24`, nên phải đổi.
- **containerd và kubelet phải cùng cgroup driver** (`SystemdCgroup = true`), lệch thì kubelet khởi động lại liên tục.
- **kubeadm không có sẵn** StorageClass, ingress, registry. kind có StorageClass sẵn nên dễ quên.
- **Không có registry**: ảnh được chép bằng `docker save | ssh ... ctr -n k8s.io images import -`.

## 4. Kết quả đo (2026-12-27, K8s v1.38.0, containerd 2.2.1, Calico v3.33.1)
| Kiểm tra | Kết quả |
|---|---|
| 50 người đặt cùng một ghế | 200 = 1, 409 = 49 |
| Rollout API khi có tải | 370 request, 0 lỗi |
| Xoá `postgres-0` | ghế đã đặt vẫn còn |
| NetworkPolicy | frontend → postgres bị chặn; API → postgres mở |
| Chạy lại `bootstrap-cluster.sh` | đạt, không đổi gì |
| Tắt cả 3 VM rồi bật lại | app tự lên lại sau 244 giây, 90 lần gọi tiếp theo 0 lỗi, dữ liệu còn |

Giới hạn: 1 control plane, Postgres 1 bản, dữ liệu nằm trên đĩa của một node. Node đó hỏng là mất DB, giống M8.

## 5. Sự cố thật
| Hiện tượng | Cách tìm ra | Nguyên nhân và cách sửa |
|---|---|---|
| VM chạy nhưng không có IP | đọc `.vmx`: `ide1:0.startConnected = "FALSE"` | ovftool để ổ CD ngắt kết nối, cloud-init không thấy `seed.iso`. Đặt `TRUE` |
| cloud-init sai YAML | render template rồi parse | placeholder nằm trong dòng chú thích cũng bị thay bằng nhiều dòng |
| Worker `NotReady` hơn 10 phút | `kubectl get events -n calico-system` | tải ảnh Calico chậm, không phải lỗi mạng pod. Chép ảnh từ master sang |
| Chạy `master.sh` lần hai lỗi `conflict with "operator"` | chạy lại script | Calico operator đã quản lý `ipPools`. Chỉ tạo `Installation` khi chưa có |
| Tắt/bật VM, sau 48 phút cụm vẫn hỏng, log `Unauthorized` | `timedatectl`: RTC lệch 7 giờ; event có tuổi `<invalid>` | VMware đưa giờ địa phương vào đồng hồ phần cứng, Ubuntu đọc là UTC, rồi NTP kéo lùi. Đặt `rtc.diffFromUTC = "0"` |
| Sửa giờ xong vẫn `CreateContainerError: failed to reserve container name` | `crictl ps -a` | container cũ mang ngày tạo ở tương lai nên kubelet tưởng là bản mới nhất. Xoá container `Exited` có ngày sai |
| Thiếu CRD của Calico | liệt kê `kind:` trong manifest | v3.33.1 tách CRD ra `operator-crds.yaml` |

## 6. Tự luyện
1. Tắt `k8s-worker1`, gọi app qua IP của worker2 (cần header `Host`). Vì sao URL mặc định không còn dùng được?
2. Đổi pod CIDR thành `192.168.0.0/16` trên cụm mới, xem hỏng ở đâu.
3. Tạo token join mới và thêm một worker thứ ba.
4. Trả lời: vì sao nên có 3 control plane mà không phải 2?
