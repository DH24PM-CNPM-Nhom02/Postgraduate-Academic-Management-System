# Tài liệu bàn giao kỹ thuật · notification-service

`notification-service` quản lý hộp thư thông báo trong hệ thống. [PhD](../phd-service/phd.md) và [Auth](../auth-service/auth.md) xác định sự kiện nghiệp vụ và tài khoản cần nhận. Notification chọn mẫu, tạo nội dung, lưu từng thông báo và theo dõi trạng thái đọc của từng người.

Ví dụ, khi nghiên cứu sinh (NCS) nộp minh chứng, PhD tìm các giảng viên hướng dẫn (GVHD) đang phụ trách và tài khoản giáo vụ. Mỗi người nhận có một bản ghi riêng. Khi một GVHD mở thông báo, số chưa đọc của giáo vụ và các GVHD khác vẫn giữ nguyên.

## 1. Chọn phần cần đọc

| Công việc | Tài liệu | Điểm bắt đầu trong mã |
|---|---|---|
| Phát sự kiện, chọn người nhận, chống gửi trùng | [Tạo thông báo](events.md) | `NotificationClient.gui`, `NotificationService.create` |
| Tìm nơi phát, sửa nội dung hoặc bổ sung loại mới | [Danh mục 40 mẫu](templates.md) | `MAU_THONG_BAO` và các service nghiệp vụ |
| Tra API, xử lý số chưa đọc và điều hướng từ chuông | [Hộp thư và giao diện](inbox.md) | `danhSach`, `demChuaDoc`, `NotificationBellPopover` |
| Tra thời hạn, nhắc lịch hoặc tìm thông báo đã biến mất | [Lưu trữ và tác vụ định kỳ](retention.md) | `tinhHetHanKhiTao`, `tinhHetHanKhiDoc`, `NotificationCleanup` |

## 2. Kiến trúc của service

![alt text](image.png)

Có hai cách giao tiếp qua TCP. Phân biệt hai cách này khi thêm API hoặc điều tra một thông báo bị thiếu.

- **Phát sự kiện.** Auth và PhD gọi `emit('notification.create', payload)`. Controller nhận bằng `@EventPattern`. Nơi gửi tiếp tục xử lý mà không chờ kết quả ghi. API nghiệp vụ thành công chưa đảm bảo thông báo đã được lưu.
- **Hỏi và nhận kết quả.** Gateway gọi `send(pattern, payload)`, controller nhận bằng `@MessagePattern`. Bốn lệnh hộp thư dùng **chuỗi** như `'notification.list'`. Nếu đổi thành đối tượng `{ cmd: 'notification.list' }` ở một phía, mẫu nhận sẽ không khớp.

| Thành phần | Trách nhiệm |
|---|---|
| [Điểm khởi động](../../backend/apps/notification-service/src/main.ts) và [module gốc](../../backend/apps/notification-service/src/notification-service.module.ts) | Khởi động NestJS qua TCP, đăng ký Prisma, bộ lập lịch và các lớp xử lý. |
| [Gateway HTTP](../../backend/apps/api-gateway/src/notification/notification.controller.ts) và [DTO](../../backend/lib/contracts/src/dto/notification.dto.ts) | Lấy ID tài khoản từ phiên, kiểm tra bộ lọc và đổi tên trường trước khi gọi TCP. |
| [Controller TCP](../../backend/apps/notification-service/src/notification-service.controller.ts) | Nhận sự kiện tạo, bốn lệnh hộp thư và lệnh `ping`. |
| [NotificationService](../../backend/apps/notification-service/src/notification-service.service.ts) | Tạo bản ghi, truy vấn theo người nhận, cập nhật trạng thái đọc và xóa bản ghi hết hạn. |
| [Mẫu thông báo](../../backend/apps/notification-service/src/notification.templates.ts) | Ánh xạ `loai` sang `nhom`, hàm tạo tiêu đề và nội dung. |
| [Chính sách lưu trữ](../../backend/apps/notification-service/src/notification.policy.ts) và [lịch dọn dẹp](../../backend/apps/notification-service/src/notification-service.cleanup.ts) | Tính hạn lưu khi tạo, khi đọc và xóa dữ liệu đã hết hạn. |
| [PrismaService](../../backend/apps/notification-service/src/prisma/prisma.service.ts) và [schema](../../backend/apps/notification-service/prisma/schema.prisma) | Truy cập MariaDB. Model `Notification` ánh xạ tới bảng `notification`. |

## 3. Bảng tra cứu giao tiếp

Bốn API HTTP dùng tiền tố `/api/v1` và yêu cầu `Authorization: Bearer <access_token>`. Gateway áp dụng [các guard chung](../auth-service/permissions.md). Controller thông báo không khai báo quyền riêng cho từng vai trò. Service giới hạn dữ liệu bằng `userId` của người đăng nhập, kể cả khi người gọi là admin.

| HTTP | Chuỗi lệnh TCP | Kết quả |
|---|---|---|
| `GET /notifications` | `notification.list` | `{ items, tong, trang, soLuong }` |
| `GET /notifications/unread-count` | `notification.unread-count` | `{ soLuong }` là số chưa đọc còn hạn của tài khoản |
| `PATCH /notifications/:id/read` | `notification.read` | Bản ghi thông báo sau khi xử lý |
| `PATCH /notifications/read-all` | `notification.read-all` | `{ soLuong }` là số dòng đã xử lý, tối đa 1.000 mỗi lần |

`notification.create` là sự kiện nội bộ. Gateway hiện không cung cấp API HTTP tạo thông báo hay gửi hàng loạt. Lệnh kiểm tra kết nối nhận cả `'ping'` và `{ cmd: 'ping' }`, trả `pong`.

## 4. Chẩn đoán nhanh

| Biểu hiện | Kiểm tra theo thứ tự |
|---|---|
| Nghiệp vụ thành công nhưng không thấy thông báo | Tìm điểm gọi `gui` hoặc `emit`, kiểm tra `userIds`, mã `loai`, khóa trùng và log bên nhận. Nếu đã có dòng trong DB, xem `hetHanAt`, bộ lọc và trang hiện tại. |
| Đọc được thông báo cũ nhưng không nhận thông báo mới | So sánh đích TCP của [PhD](../../backend/apps/phd-service/src/notification/notification.module.ts) và [Auth](../../backend/apps/auth-service/src/auth-service.module.ts) dùng `NOTIFICATION_HOST`, `NOTIFICATION_PORT` với [gateway](../../backend/apps/api-gateway/src/notification/notification.module.ts) dùng `NOTIFICATION_SERVICE_HOST`, `NOTIFICATION_SERVICE_PORT`. `/ping` chỉ kiểm tra đường từ gateway. |
| 400 khi tải danh sách | Kiểm tra `group`, `page` và `limit`. Không gửi `group=ALL`. |
| 401 hoặc 403 | Kiểm tra JWT và cờ bắt buộc đổi mật khẩu của tài khoản. |
| 404 khi đánh dấu đã đọc | Kiểm tra ID thông báo, tài khoản sở hữu và hạn lưu. Service dùng chung lỗi cho ba trường hợp này. |
| Chuông hiển thị số khác số dòng đang xem | Đối chiếu bộ đếm toàn hộp thư với danh sách đã lọc, giới hạn hiển thị và thời điểm tải lại. |
| Thông báo biến mất trước giờ dọn dữ liệu | Điều kiện `conHan()` loại bản ghi đã hết hạn ngay khi truy vấn. Tác vụ lúc 02:00 mới xóa vật lý. |

## 5. Kiểm tra khi nhận bàn giao

Từ `backend/`, chạy bộ kiểm thử đề nghị điều chỉnh có kiểm tra thông báo phát ra từ PhD.

```bash
npm test -- apps/phd-service/src/change-request/change-request-extension.spec.ts
```

[Bộ kiểm thử này](../../backend/apps/phd-service/src/change-request/change-request-extension.spec.ts) mô phỏng `NotificationClient.gui`. Nó kiểm tra một số mã và người nhận ở phía gửi. Để xác nhận đường truyền TCP, MariaDB và giao diện, thực hiện thêm các bước sau với tài khoản thử nghiệm.

1. Ghi số chưa đọc ban đầu của một GVHD và một giáo vụ. Cho NCS thuộc phân công của GVHD đó nộp minh chứng hợp lệ. Kiểm tra cả hai tài khoản nhận `NCS_NOP_MINH_CHUNG` với cùng MSHV, đúng mốc và hai ID thông báo khác nhau.
2. Mở thông báo ở tài khoản GVHD. Kiểm tra số chưa đọc của GVHD giảm một, tài khoản giáo vụ vẫn chưa đọc. Dùng token của giáo vụ để đánh dấu ID bên GVHD phải nhận 404.
3. Tạo yêu cầu quên mật khẩu bằng tài khoản giáo vụ thử nghiệm. Kiểm tra admin nhận `YEU_CAU_QUEN_MAT_KHAU` và mở đúng hàng đợi quản trị.
4. Kiểm tra lọc nhóm, thông báo hết hạn và gửi lại cùng khóa theo các ca ở từng trang chi tiết.

## 6. Hướng phát triển tiếp · gửi thông báo chung từ trang quản trị

Mẫu `HE_THONG_CHUNG` và quy tắc hết hạn theo `ketThucAt` đã có trong mã. Các bước sau là đề xuất cho chức năng soạn và phát thông báo của trường.

1. Cho quản trị viên nhập tiêu đề, nội dung, nhóm người nhận và thời điểm kết thúc. Hiển thị bản xem trước cùng số tài khoản sẽ nhận trước khi xác nhận.
2. Tạo API có kiểm tra quyền gửi riêng tại gateway. Backend xác định người gửi từ phiên và tra tài khoản hoạt động theo vai trò qua [Auth](../auth-service/auth.md). Loại ID trùng giữa các nhóm.
3. Lưu bản phát hành và trạng thái gửi để có thể đối chiếu khi xảy ra lỗi. Gửi từng lô với `loai=HE_THONG_CHUNG` và khóa ổn định theo ID bản phát hành. Dùng lại khóa khi thử lại cùng bản.
4. Kiểm tra quyền gửi, tài khoản có nhiều vai trò, gửi lặp, quá hạn và lỗi giữa các lô. Chỉ báo đã lưu thông báo cho người nhận khi có bằng chứng ghi thành công từ phía nhận.
