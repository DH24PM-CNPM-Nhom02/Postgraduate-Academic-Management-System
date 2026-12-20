[← Tổng quan notification-service](notification.md)

# Danh mục mẫu và người nhận thông báo

[`notification.templates.ts`](../../backend/apps/notification-service/src/notification.templates.ts) khai báo 40 mã `loai` thuộc 5 nhóm `nhom`. Bảng dưới dùng để tìm nơi phát và những trường ảnh hưởng đến câu chữ. Danh sách người nhận do service nghiệp vụ quyết định. Có mẫu trong bảng chưa có nghĩa là đã có chức năng phát mẫu đó trên giao diện.

## 1. Tiến độ học tập · `TIEN_DO`

### Mốc tiến trình và phiếu nhận xét

Nguồn phát nằm ở [ProgressService](../../backend/apps/phd-service/src/progress/progress.service.ts) và [DeadlineService](../../backend/apps/phd-service/src/progress/deadline.service.ts). Xem thêm [quy trình duyệt mốc](../phd-service/progress.md).

| Mã `loai` | Người nhận và điều kiện | Dữ liệu dùng trong mẫu |
|---|---|---|
| `NCS_NOP_MINH_CHUNG` | GVHD đang phụ trách và giáo vụ khi có lần nộp mới | `thuTu`, `tenNcs`, `mshv` |
| `MOC_DUOC_DUYET` | NCS có mốc được duyệt | `thuTu`, `mocKeTiep` nếu có |
| `GVHD_MOC_DUOC_DUYET` | GVHD của NCS được duyệt | `thuTu`, `tenNcs`, `mshv`, `mocKeTiep` |
| `MOC_BI_TU_CHOI` | NCS cần nộp lại | `thuTu`, `lyDo` |
| `GVHD_MOC_BI_TU_CHOI` | GVHD của NCS cần nộp lại | `thuTu`, `tenNcs`, `mshv`, `lyDo` |
| `CO_PHIEU_NHAN_XET_MOI` | NCS và GVHD khi giáo vụ thêm phiếu | `thuTu`, `tenNguoiCham`, `diem`, `tenNcs`, `mshv` |
| `CAP_NHAT_HAN_KE_HOACH` | NCS khi đặt hoặc bỏ hạn kế hoạch | `thuTu`, `hanKeHoach`. Giá trị rỗng cho biết đã bỏ hạn |

### Hồ sơ, phân công và đề tài

Nguồn phát nằm ở [NcsService](../../backend/apps/phd-service/src/ncs/ncs.service.ts), [SupervisorService](../../backend/apps/phd-service/src/supervisor/supervisor.service.ts) và [ThesisService](../../backend/apps/phd-service/src/thesis/thesis.service.ts).

| Mã `loai` | Người nhận và điều kiện | Dữ liệu dùng trong mẫu |
|---|---|---|
| `CAP_NHAT_TRANG_THAI_HOC_TAP` | NCS và GVHD khi chạy `NcsService.updateStatus` | `tenNcs`, `mshv`, `trangThaiMoi`, `ngayHieuLuc`, `lyDo` |
| `NCS_DUOC_PHAN_CONG_GVHD` | NCS được phân công GVHD | `tenGvhd` |
| `GVHD_NHAN_NCS` | GVHD nhận phân công mới hoặc được chọn thay người chính | `tenNcs`, `mshv` |
| `THAY_DOI_PHAN_CONG_GVHD` | NCS và GVHD cũ khi kết thúc phân công | `tenNcs`, `mshv`, `tenGvhd`. Mẫu hỗ trợ thêm `lyDo` |
| `GVHD_TRO_THANH_GVHD_CHINH` | Người đồng hướng dẫn được chuyển thành GVHD chính | `tenNcs`, `mshv` |
| `NCS_DUOC_GIAO_DE_TAI` | NCS nhận đề tài | `tenDeTai`, `soQuyetDinh`, `ngayQuyetDinh` |
| `GVHD_NCS_DUOC_GIAO_DE_TAI` | GVHD của NCS nhận đề tài | Như trên, thêm `tenNcs` và `mshv` |
| `NCS_DE_TAI_BI_HUY` | NCS khi hủy giao đề tài | `tenDeTai`, `lyDo` |
| `GVHD_DE_TAI_NCS_BI_HUY` | GVHD của NCS có đề tài bị hủy | `tenDeTai`, `lyDo`, `tenNcs`, `mshv` |

Khi kiểm thử đổi trạng thái, lưu ý [`PATCH /ncs/:id/status`](../../backend/apps/api-gateway/src/ncs/ncs.controller.ts) hiện chỉ trả thông báo hướng dẫn. Luồng ra quyết định đổi trạng thái dùng các mẫu `QUYET_DINH` ở mục 2. Khi thay GVHD, cần phân biệt [hủy phân công trực tiếp](../phd-service/supervisor.md) với duyệt đơn đổi GVHD ở bảng kế tiếp.

### Đề nghị điều chỉnh

[ChangeRequestService](../../backend/apps/phd-service/src/change-request/change-request.service.ts) phân biệt người gửi, người xác nhận và người duyệt. Xem [sơ đồ trạng thái đơn](../phd-service/change-request.md).

| Mã `loai` | Người nhận và thời điểm |
|---|---|
| `DE_NGHI_GIA_HAN_CAN_XAC_NHAN` | Các GVHD cần xác nhận đơn gia hạn. Nội dung có `tenNcs`, `mshv` và `soThangGiaHan`. |
| `DE_NGHI_GIA_HAN_GVHD_TU_CHOI` | NCS khi một GVHD không đồng ý. Hiển thị `tenGvhd` và `lyDo`. |
| `DE_NGHI_GIA_HAN_GVHD_DONG_Y` | NCS khi tất cả GVHD đã đồng ý, đơn chuyển sang chờ giáo vụ. |
| `DE_NGHI_DOI_DE_TAI_CAN_XAC_NHAN` | GVHD khi NCS tự gửi đề nghị đổi đề tài. Nội dung có `tenDeTaiMoi`. Đơn do GVHD gửi thay đi thẳng tới giáo vụ. |
| `DE_NGHI_DOI_DE_TAI_GVHD_TU_CHOI` | NCS khi một GVHD từ chối đổi đề tài. |
| `DE_NGHI_DOI_DE_TAI_GVHD_DONG_Y` | NCS khi tất cả GVHD đồng ý đổi đề tài. |
| `DE_NGHI_DIEU_CHINH_TU_CHOI` | Người gửi và NCS khi giáo vụ từ chối. Với gia hạn, gửi thêm cho GVHD đang phụ trách. Mẫu đọc `tenLoaiDeNghi` và `lyDo`. |
| `DE_NGHI_DOI_DE_TAI_DUYET` | NCS nhận tên đề tài mới, số và ngày quyết định, kèm `resetTuMoc` nếu đặt lại tiến trình. |
| `GVHD_DE_NGHI_DOI_DE_TAI_DUYET` | GVHD nhận kết quả đổi đề tài cùng thông tin NCS. |
| `DE_NGHI_DOI_GVHD_DUYET` | NCS nhận tên GVHD cũ, mới và thông tin quyết định. |
| `GVHD_CU_THAY_DOI_PHAN_CONG` | GVHD cũ nhận thông báo thôi hướng dẫn theo quyết định. |
| `GVHD_MOI_DUOC_PHAN_CONG` | GVHD mới nhận thông báo bắt đầu hướng dẫn theo quyết định. |

Khi giáo vụ duyệt **gia hạn**, service dùng lại hai mẫu đổi trạng thái ở nhóm quyết định, truyền `loaiQuyetDinh=GIA_HAN` và `hanMoi`. Mẫu GVHD đồng ý ở bảng trên chỉ phản ánh bước xác nhận của tập thể hướng dẫn.

## 2. Quyết định · `QUYET_DINH`

Nguồn phát gồm [DecisionService](../../backend/apps/phd-service/src/decision/decision.service.ts), [ChangeRequestService](../../backend/apps/phd-service/src/change-request/change-request.service.ts) và [GraduationAssessmentService](../../backend/apps/phd-service/src/graduation-assessment/graduation-assessment.service.ts).

| Nghiệp vụ | Mẫu cho NCS | Mẫu cho GVHD | Dữ liệu chính |
|---|---|---|---|
| Áp dụng quyết định đổi trạng thái hoặc duyệt gia hạn | `QUYET_DINH_DOI_TRANG_THAI` | `GVHD_QUYET_DINH_DOI_TRANG_THAI` | `loaiQuyetDinh`, `soQuyetDinh`, `ngayQuyetDinh`, `hanMoi`, `ghiChu` |
| Vô hiệu hóa quyết định có hoàn tác trạng thái | `QUYET_DINH_BI_HUY` | `GVHD_QUYET_DINH_BI_HUY` | `loaiQuyetDinh`, `soQuyetDinh`, `lyDo` |
| Xác nhận tốt nghiệp | `TOT_NGHIEP` | `GVHD_NCS_TOT_NGHIEP` | `soQuyetDinh`, `ngayQuyetDinh`, `ngayTotNghiep` |

Mẫu cho GVHD có thêm `tenNcs` và `mshv`. Quyết định bảo lưu, ngừng học hoặc buộc thôi học có thể khiến tài khoản NCS bị khóa. Việc tạo thông báo và khả năng đăng nhập để đọc là hai điều kiện riêng.

## 3. Nhắc hạn · `NHAC_HAN`

| Mã `loai` | Người nhận và dữ liệu |
|---|---|
| `NHAC_HAN_HOC_TAP` | NCS và GVHD nhận nhắc mốc hoặc kỳ báo cáo. Mẫu đọc `tenHan`, `ngayHan`, `soNgayConLai`. |
| `CANH_BAO_HET_HAN_DAO_TAO` | NCS, GVHD và giáo vụ nhận cảnh báo thời hạn tối đa. Mẫu đọc `tenNcs`, `mshv`, `hanBuocThoiHoc` và `soThangConLai`. |

Xem [lịch phát và cách tính thời hạn lưu](retention.md). Hai mẫu thuộc cùng nhóm nhưng dữ liệu ngày do PhD gửi khác nhau.

## 4. Cảnh báo kỹ thuật · `CANH_BAO_KY_THUAT`

| Mã `loai` | Nơi phát và người nhận |
|---|---|
| `CANH_BAO_TAI_KHOAN` | [Nhập NCS](../../backend/apps/phd-service/src/ncs/ncs-import.service.ts) khi tạo tài khoản lỗi hoặc [xử lý quyết định](../../backend/apps/phd-service/src/decision/decision.service.ts) khi có `canhBao`. Người thao tác nhận danh sách nội dung. |
| `TAI_KHOAN_DOI_MAT_KHAU` | [AuthService.changePassword](../../backend/apps/auth-service/src/auth-service.service.ts) gửi cho chính người vừa đổi mật khẩu. |
| `YEU_CAU_QUEN_MAT_KHAU` | Auth gửi tới giáo vụ khi NCS/GVHD yêu cầu, tới admin khi giáo vụ yêu cầu. Dữ liệu có `yeuCauId`, `username`, `hoTen`, `vaiTro` và có thể có `ghiChuLienHe`. |

Ở nhánh quyết định, mảng `canhBao` có thể chứa cả kết quả khóa hoặc mở tài khoản thành công. Khi thấy tiêu đề cảnh báo, đối chiếu nội dung thực tế và trạng thái tài khoản trước khi kết luận lỗi.

## 5. Hệ thống · `HE_THONG`

`HE_THONG_CHUNG` lấy `tieuDe` và `noiDung` từ `duLieu`. Nếu thiếu tiêu đề, mẫu dùng “Thông báo hệ thống”. Trường `ketThucAt` có thể đặt giới hạn hiển thị. Mẫu này đã có sẵn để phát qua sự kiện nội bộ. Chức năng soạn và gửi từ trang quản trị là [hướng phát triển đề xuất](notification.md).

## 6. Thêm hoặc sửa một mẫu

1. Xác định nhóm theo thời hạn cần lưu, người nhận và thời điểm nghiệp vụ được xác nhận. Dùng `loai` riêng khi cùng một sự kiện cần lời nhắn khác nhau cho từng vai trò.
2. Thêm mẫu vào `MAU_THONG_BAO`, kiểm tra các trường bắt buộc phía phát và giá trị dự phòng khi thiếu dữ liệu. Hàm `ngayVN` đổi phần đầu `YYYY-MM-DD` thành `DD/MM/YYYY` để hiển thị.
3. Chọn [khóa chống trùng](events.md) và gửi sau khi lưu nghiệp vụ. Kiểm thử nhiều người nhận, gửi lại và dữ liệu thiếu. Không truyền mật khẩu, token hoặc thông tin ngoài phạm vi được xem vào `duLieu`.
4. Kiểm tra [kiểu dữ liệu frontend](../../frontend/src/types/notification.ts), [biểu tượng](../../frontend/src/components/notification/NotificationList.tsx), [nhãn chi tiết](../../frontend/src/components/notification/NotificationDetailDialog.tsx) và [điều hướng](../../frontend/src/components/notification/NotificationBellPopover.tsx). `NotificationItem.loai` còn nhận `string`, nên việc biên dịch thành công chưa đảm bảo mẫu mới có biểu tượng hoặc đích mở phù hợp.
5. Nếu thêm cả nhóm mới, đồng bộ enum [Prisma](../../backend/apps/notification-service/prisma/schema.prisma), [DTO](../../backend/lib/contracts/src/dto/notification.dto.ts), `NHOM_HOP_LE` trong service, [chính sách lưu trữ](../../backend/apps/notification-service/src/notification.policy.ts) và nhãn nhóm phía giao diện.
