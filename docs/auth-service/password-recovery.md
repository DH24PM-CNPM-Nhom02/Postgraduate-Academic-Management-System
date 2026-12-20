[← Tổng quan auth-service](auth.md)

# Khôi phục mật khẩu và xử lý yêu cầu

[Controller HTTP](../../backend/apps/api-gateway/src/auth/auth.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/auth.dto.ts) · [AuthService](../../backend/apps/auth-service/src/auth-service.service.ts) · [Giao diện xử lý yêu cầu](../../frontend/src/components/password-requests/password-requests-workspace.tsx)

## 1. Chọn đúng thao tác

| Trường hợp | API dưới `/api/v1` | ID sử dụng |
|---|---|---|
| Người dùng còn biết mật khẩu hiện tại | `POST /auth/change-password` | Tài khoản trong access token |
| Người dùng quên mật khẩu | `POST /auth/forgot-password` | `username` trong body |
| Nhân viên duyệt yêu cầu đã tiếp nhận | `PATCH /auth/forgot-password-requests/:id/approve` | `PasswordResetRequest.id` |
| Nhân viên từ chối yêu cầu | `PATCH /auth/forgot-password-requests/:id/reject` | `PasswordResetRequest.id` |
| Nhân viên đặt lại trực tiếp từ danh sách tài khoản | `PATCH /auth/users/:id/reset-password` | `User.id` |

**Khi đã có yêu cầu chờ**, xử lý ngay tại danh sách yêu cầu để lưu người xử lý và trạng thái. Đặt lại trực tiếp từ màn hình người dùng chỉ đổi mật khẩu, không tự chuyển yêu cầu đang chờ sang `DA_XU_LY`.

## 2. Người dùng gửi yêu cầu

Trang `/forgot-password` gọi `POST /api/v1/auth/forgot-password` qua [client công khai](../../frontend/src/services/auth.ts). `username` bắt buộc. `ghiChuLienHe` tùy chọn, tối đa 100 ký tự, dùng cho thông tin liên hệ. Không nhập mật khẩu cũ hoặc mới vào phần ghi chú.

```json
{
  "username": "NCS-TEST-01",
  "ghiChuLienHe": "Vui lòng liên hệ qua email đã đăng ký tại trường."
}
```

`createForgotPasswordRequest` cắt khoảng trắng ở tên đăng nhập và tra tài khoản chưa xóa. Nếu tài khoản đang hoạt động, không có vai trò admin và chưa có yêu cầu chờ, service tạo `PasswordResetRequest` ở `CHO_XU_LY` rồi thông báo cho nhóm phụ trách.

Với dữ liệu đầu vào hợp lệ, những trường hợp sau cùng nhận thông báo chung trong trường `message` để tránh tiết lộ tài khoản nào tồn tại.

- Đã tạo yêu cầu mới.
- Không tìm thấy tài khoản, tài khoản đã khóa hoặc đã xóa.
- Tài khoản có vai trò `ADMIN`.
- Tài khoản đã có yêu cầu `CHO_XU_LY`.

Giao diện chỉ nên thông báo đã tiếp nhận và hướng dẫn liên hệ. Phản hồi công khai không xác nhận đã có dòng mới trong DB và không trả mật khẩu. Các lỗi kiểm tra DTO hoặc giới hạn tần suất vẫn có thể trả 400 hoặc 429.

## 3. Phân nhóm người xử lý

Theo [bộ quyền mặc định](../../backend/apps/auth-service/prisma/seed.ts), thao tác xem danh sách, duyệt và từ chối đều yêu cầu `user.reset_password`. `handledRoles` tiếp tục lọc theo vai trò của người gửi.

| Người gửi | Người nhận thông báo và xử lý theo mặc định | Trang giao diện |
|---|---|---|
| NCS hoặc GVHD | Giáo vụ | `/academic/password-requests` |
| Giáo vụ | Admin | `/admin/password-requests` |
| Admin | Không tạo yêu cầu từ biểu mẫu công khai | Có thể được admin khác đặt lại trực tiếp sau khi xác minh |

Trong mã, nếu `actorRoles` chứa `ADMIN`, hàng đợi chỉ lọc người có vai trò `GIAO_VU`. Nhánh còn lại lọc `NCS` và `GVHD` sau khi qua quyền gateway. Vì vậy admin không thấy toàn bộ yêu cầu của NCS chỉ nhờ có mọi mã quyền. Khi cấp `user.reset_password` cho vai trò mới, cần rà soát cả `handledRoles`.

`notifyForgotPasswordRequest` tìm người phụ trách đang hoạt động, phát `notification.create` với loại `YEU_CAU_QUEN_MAT_KHAU` và khóa chống trùng `QUEN_MK:<requestId>`. Dữ liệu gồm ID yêu cầu, mã, họ tên, vai trò và ghi chú liên hệ nếu có. Nếu thiếu người nhận hoặc gửi thông báo lỗi, bản ghi yêu cầu vẫn được giữ. Khi không thấy thông báo, tra danh sách yêu cầu trước.

## 4. Tra cứu, duyệt và từ chối

`GET /api/v1/auth/forgot-password-requests?trangThai=CHO_XU_LY` trả yêu cầu mới nhất trước. Bỏ `trangThai` để lấy tất cả trạng thái trong phạm vi được phép. Có thể truyền cả `page` và `limit` để phân trang. [Client hiện tại](../../frontend/src/services/password-requests.ts) chỉ gửi bộ lọc trạng thái và nhận mảng.

Mỗi yêu cầu có `id`, `userId`, `trangThai`, `ghiChuLienHe`, `lyDoTuChoi`, `nguoiXuLyId`, `ngayXuLy`, `createdAt` và thông tin tài khoản trong `user`. Dùng **`id` ở cấp ngoài cùng** cho cả hai thao tác xử lý.

![alt text](image-2.png)

Trước khi cấp lại mật khẩu, người phụ trách cần xác minh danh tính theo quy trình của trường. Ghi chú liên hệ là nội dung do người gửi tự nhập. `getHandleableRequest` kiểm tra yêu cầu tồn tại (404), còn chờ (400 nếu đã xử lý) và thuộc nhóm phụ trách (403 nếu sai nhóm).

### Duyệt yêu cầu

Gửi `PATCH /auth/forgot-password-requests/:id/approve` với token người xử lý, không cần body. Service gọi `resetPassword` rồi cập nhật yêu cầu sang `DA_XU_LY`, lưu `nguoiXuLyId` và `ngayXuLy`. Ví dụ cấu trúc phản hồi đã che giá trị nhạy cảm.

```json
{
  "username": "NCS-TEST-01",
  "initialPassword": "<mật khẩu tạm chỉ trả trong phản hồi này>"
}
```

Nếu gặp timeout sau khi duyệt, tải lại yêu cầu và kiểm tra tài khoản trước khi thao tác tiếp. Hiện việc đổi mật khẩu và cập nhật trạng thái yêu cầu chưa nằm trong cùng giao dịch. Xem [hướng cải thiện tại mục 6](auth.md).

### Từ chối yêu cầu

Gửi `PATCH /auth/forgot-password-requests/:id/reject` với `{}` hoặc `{"lyDoTuChoi":"Chưa xác minh được thông tin liên hệ"}`. Lý do nếu có tối đa 255 ký tự. Service lưu lý do, người xử lý, ngày xử lý và trả `{ id, trangThai: "TU_CHOI" }`. Nhánh này giữ nguyên mật khẩu và phiên đăng nhập.

## 5. Đặt lại mật khẩu trực tiếp

`resetPassword` được dùng chung khi duyệt yêu cầu và khi gọi `PATCH /auth/users/:id/reset-password`. Với thao tác trực tiếp, giáo vụ có thể đặt lại cho NCS/GVHD. Nếu tài khoản đích có vai trò `ADMIN` hoặc `GIAO_VU`, người thao tác phải là admin. Quy tắc này khác với phạm vi hàng đợi ở mục 3.

1. Sinh mật khẩu tạm ngẫu nhiên, lưu bản băm bcrypt và bật `mustChangePassword`.
2. Thu hồi refresh token còn hoạt động trong cùng giao dịch với bước đổi mật khẩu, rồi xóa cache refresh của tài khoản. Trạng thái `isActive` giữ nguyên.
3. Trả `username` và `initialPassword` một lần. Không có API đọc lại mật khẩu tạm đã cấp. Sau khi xác minh, chuyển mật khẩu qua kênh riêng của trường. Hướng dẫn người nhận [đổi mật khẩu khi đăng nhập](sessions.md).

[Hook duyệt yêu cầu](../../frontend/src/hooks/api/use-password-requests.ts) và [hook đặt lại trực tiếp](../../frontend/src/hooks/api/use-users.ts) dùng `gcTime: 0` cho kết quả nhạy cảm. Khi sửa [hộp thoại](../../frontend/src/components/password-requests/password-request-dialogs.tsx), giữ kết quả cho tới khi người xử lý chủ động đóng, tránh lưu mật khẩu vào lịch sử trình duyệt, log hoặc cache lâu dài.

## 6. Kiểm tra hồi quy

- So sánh phản hồi công khai cho mã hợp lệ, mã không tồn tại, tài khoản khóa, admin và người đã có yêu cầu chờ. Kiểm tra gửi lại tuần tự không tạo thêm yêu cầu chờ.
- Gửi yêu cầu của NCS và giáo vụ. Xác minh đúng hàng đợi và thử xử lý chéo nhóm với tài khoản thử nghiệm. Kỳ vọng 403.
- Duyệt một yêu cầu, kiểm tra người xử lý, thời điểm, cờ đổi mật khẩu và các refresh token cũ. Gửi lại thao tác sau khi đã xử lý phải trả 400.
- Từ chối một yêu cầu khác, kiểm tra mật khẩu hiện tại còn dùng được. Xác minh cả trường hợp gửi thông báo lỗi nhưng yêu cầu vẫn có trong danh sách.
 

