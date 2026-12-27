# 04 — Lab máy ảo VMware (nâng cao)

Cần 6 GB RAM trống (dừng cụm kind, xem [03](03-kubernetes-kind.md) mục 5) và khoảng 30 GB ổ đĩa.

## 1. Cài VMware Workstation Pro
Miễn phí cho cá nhân. PowerShell, bấm **Yes** khi Windows hỏi quyền:
```powershell
powershell -ExecutionPolicy Bypass -File infra\onprem\vmware\Install-Workstation.ps1
```
Script tải bộ cài, kiểm tra MD5 và chữ ký Broadcom rồi mới cài. Nếu báo cần khởi động lại: khởi động lại rồi chạy lại lệnh.
Nếu tải lỗi (archive.org đôi khi không vào được): chạy lại lệnh, script tải tiếp phần còn thiếu.
Vẫn không được: tạo tài khoản miễn phí ở https://support.broadcom.com, tải `VMware-Workstation-Full-26H2-25993741.exe`, đặt vào thư mục `Downloads\vmware-installer` rồi chạy lại lệnh.

Bộ cài VMware và file Ubuntu (`Downloads\ubuntu-cloud`) không nằm trong repo vì quá nặng; các script tự tải về.

## 2. Chọn ổ đĩa
Mặc định VM nằm ở `D:\VMs\ticketrush-lab`. Không có ổ D: sửa `VmRoot` trong `infra/onprem/vmware/lab.psd1`.

## 3. Tạo VM, dựng cụm, đưa app lên
```bash
powershell -ExecutionPolicy Bypass -File infra/onprem/vmware/New-LabVms.ps1   # tự tải Ubuntu (~600 MB), tạo SSH key
bash infra/onprem/bootstrap-cluster.sh                                        # 15-30 phút, tuỳ mạng
bash infra/onprem/deploy-app.sh                                               # in ra lệnh smoke test ở cuối
```
Mạng máy ảo (VMnet8) được tự đọc, không cần cấu hình.

## 4. Tắt và bật lại
```bash
powershell -ExecutionPolicy Bypass -File infra/onprem/vmware/Stop-LabVms.ps1
powershell -ExecutionPolicy Bypass -File infra/onprem/vmware/New-LabVms.ps1   # app lên lại sau khoảng 4 phút
```
Dùng chung máy với dự án ClinicUp: mỗi lúc chỉ bật một lab. Giải thích từng bước: [M9](../learn/M9-kubeadm-onprem.md).
