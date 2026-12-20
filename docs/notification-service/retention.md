[← Tổng quan notification-service](notification.md)

# Thời hạn lưu và tác vụ định kỳ

Có hai lịch chạy độc lập. [PhdCronService](../../backend/apps/phd-service/src/cron/phd-cron.service.ts) quyết định **khi nào cần nhắc người dùng**. [NotificationCleanup](../../backend/apps/notification-service/src/notification-service.cleanup.ts) quyết định **khi nào xóa bản ghi đã hết hạn**. Chỉnh giờ dọn dữ liệu không thay đổi giờ phát nhắc hạn.

## 1. Chính sách theo nhóm

[`notification.policy.ts`](../../backend/apps/notification-service/src/notification.policy.ts) tính `hetHanAt` ngay khi tạo và tính lại khi đọc lần đầu. Một ngày trong phép cộng bằng 24 giờ. Nếu có nhiều giới hạn áp dụng đồng thời, hàm `somNhat` lấy thời điểm sớm nhất trong các giá trị khác `null`.

| Nhóm | Chưa đọc, tính từ `createdAt` | Đã đọc, tính từ `readAt` | Giới hạn riêng áp dụng cho cả hai trạng thái |
|---|---|---|---|
| `QUYET_DINH` | Không có hạn tự xóa | 730 ngày | Không |
| `TIEN_DO` | 365 ngày | 180 ngày | Không |
| `NHAC_HAN` | Theo giới hạn sự kiện | 30 ngày | `ngayHan` + 30 ngày. Nếu thiếu hoặc không đọc được ngày, dùng `createdAt` + 90 ngày. |
| `HE_THONG` | 90 ngày | 30 ngày | Không muộn hơn `ketThucAt` nếu trường này là chuỗi ngày hợp lệ. |
| `CANH_BAO_KY_THUAT` | 30 ngày | 14 ngày | Không |

`tinhHetHanKhiDoc` tính lại từ thời điểm đọc và giới hạn riêng của sự kiện. Hàm không giữ hạn chưa đọc làm trần chung. Ví dụ, đọc một thông báo tiến độ vào ngày thứ 300 sau khi tạo sẽ đặt hạn mới tại ngày thứ 480. Đọc lại cùng thông báo đã đọc không tiếp tục gia hạn.

### Ví dụ tính hạn

Các ví dụ dùng cùng múi giờ UTC và mốc 00:00 để dễ đối chiếu.

| Tình huống | Kết quả |
|---|---|
| `NHAC_HAN` có `ngayHan=2027-01-31`, người nhận đọc ngày 10/01/2027 | Hạn theo sự kiện là 02/03/2027. Hạn sau đọc là 09/02/2027. Chọn 09/02/2027. |
| Cùng thông báo trên, người nhận đọc ngày 05/02/2027 | Hạn sau đọc là 07/03/2027. Chọn giới hạn sự kiện 02/03/2027. |
| `HE_THONG` tạo ngày 01/01/2027, `ketThucAt=2027-01-15T00:00:00Z` | Dù chưa đọc hay đọc ngày 05/01, thông báo hết hạn lúc 00:00 UTC ngày 15/01/2027. |
| `QUYET_DINH` chưa đọc | `hetHanAt = null`, vẫn xuất hiện cho tới khi đọc và đến hạn lưu sau đọc. |

Hàm `docNgay` chỉ nhận chuỗi mà `new Date(...)` phân tích được. Khi phát sự kiện có giờ kết thúc cụ thể, truyền chuỗi ISO kèm múi giờ. Chuỗi chỉ có ngày như `2027-01-31` được hiểu từ đầu ngày UTC, không mặc định là cuối ngày ở Việt Nam.

## 2. Khi nào thông báo biến mất?

1. [`NotificationService.conHan`](../../backend/apps/notification-service/src/notification-service.service.ts) cho phép bản ghi có `hetHanAt = null` hoặc `hetHanAt > thời điểm hiện tại`. Điều kiện dùng cho danh sách, bộ đếm, đọc một và đọc tất cả.
2. Ngay khi `hetHanAt` bằng hoặc sớm hơn thời điểm truy vấn, API loại bản ghi khỏi kết quả. Gọi đọc theo ID trả 404. Giao diện có thể còn hiển thị dữ liệu cũ cho tới lần tải lại.
3. Lúc **02:00 hằng ngày**, `NotificationCleanup.donDep` gọi `xoaQuaHan`. Prisma dùng `deleteMany` để xóa vật lý những dòng có `hetHanAt <= thời điểm chạy`. Log ghi số dòng đã xóa hoặc lỗi. Các dòng có hạn `null` được giữ nguyên.

Nếu cron lỗi, người dùng vẫn không thấy các dòng đã hết hạn nhưng dữ liệu và khóa chống trùng còn trong DB. Không dùng bảng thông báo thay cho [nhật ký nghiệp vụ](../phd-service/audit.md) hay hồ sơ quyết định.

## 3. Lịch nhắc từ PhD

Các tác vụ dưới đây chỉ xét NCS ở `DANG_HOC` hoặc `GIA_HAN`. Cron không khai báo múi giờ riêng trong decorator. Khi kiểm tra lịch, đối chiếu giờ của tiến trình chạy PhD và tiến trình chạy Notification.

| Thời điểm | Hàm và điều kiện | Người nhận |
|---|---|---|
| 06:00 mỗi ngày | `deadlineReminderCron` phát `NHAC_HAN_HOC_TAP` khi mốc chưa đạt còn đúng 30, 15 hoặc 7 ngày đến hạn hiệu lực. | NCS và GVHD có phân công hiệu lực |
| 06:00 ngày 01/06 và 01/12 | `periodicReportCron` phát `NHAC_HAN_HOC_TAP` cho NCS chưa đạt mốc 6. Hạn báo cáo là 30/06 hoặc 31/12. | NCS và GVHD có phân công hiệu lực |
| 06:00 thứ Hai | `trainingLimitCron` phát `CANH_BAO_HET_HAN_DAO_TAO` khi số ngày còn lại đến `hanBuocThoiHoc` nằm trong khoảng 1–180. | NCS, GVHD đang phụ trách và giáo vụ |

- Nhắc mốc dùng [`DeadlineService.tinhHanCacMoc`](../../backend/apps/phd-service/src/progress/deadline.service.ts) để lấy hạn hiệu lực. Khi số ngày nhắc sai, kiểm tra `hanKeHoach`, hạn cứng và trạng thái mốc theo [tài liệu tiến trình](../phd-service/progress.md).
- Nhắc mốc dùng khóa gồm NCS, thứ tự mốc, số ngày còn lại và ngày chạy. Nhắc báo cáo dùng NCS, năm và tháng. Cảnh báo 72 tháng dùng NCS và số tháng còn lại, tính bằng `ceil(soNgayConLai / 30)`. Vì vậy chạy hằng tuần có thể chỉ tạo một dòng cho mỗi người trong cùng khoảng tháng.
- Số lần gọi gửi do cron ghi nhận chưa phản ánh số dòng mới. Mỗi sự kiện có thể gửi đến nhiều người và các dòng trùng khóa có thể bị bỏ qua.

**Điểm cần lưu ý khi sửa cảnh báo 72 tháng.** PhD truyền ngày dưới tên `hanBuocThoiHoc` để tạo nội dung. Chính sách nhóm `NHAC_HAN` đọc `duLieu.ngayHan` để tính hạn lưu. Do sự kiện này hiện thiếu `ngayHan`, hạn khi chưa đọc là 90 ngày từ lúc tạo. Nếu trường muốn giới hạn theo ngày hết thời gian đào tạo, cần thống nhất trường ngày giữa hai service và bổ sung kiểm thử.

## 4. Kiểm thử khi thay đổi chính sách

- Cố định đồng hồ, thử thời điểm trước hạn một mili giây, đúng hạn và sau hạn. Đối chiếu danh sách, bộ đếm, đánh dấu một và đánh dấu tất cả.
- Kiểm tra cả trường hợp thiếu `ngayHan`, chuỗi không hợp lệ, `ketThucAt` sớm hơn hạn mặc định và thông báo quyết định chưa đọc.
- Xác minh đọc lần đầu thay đổi `hetHanAt`, đọc lại giữ nguyên `readAt` và hạn lưu. Kiểm tra mọi dòng trong cùng lượt đọc tất cả có cùng giờ đọc nhưng hạn khác nhau theo nhóm.
- Trên cơ sở dữ liệu thử nghiệm, kiểm tra tác vụ dọn chỉ xóa dòng đã hết hạn. Khi thay giá trị trong `CHINH_SACH_LUU_TRU`, lưu ý các dòng đã có `hetHanAt` không tự được tính lại hàng loạt. Nếu cần áp dụng hồi tố, xác định rõ phạm vi và kiểm tra số dòng bị ảnh hưởng trước khi cập nhật.
