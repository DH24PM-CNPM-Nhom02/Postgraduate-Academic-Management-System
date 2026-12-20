[← Tổng quan auth-service](auth.md)

# Cấp và quản lý tài khoản

[Gateway](../../backend/apps/api-gateway/src/auth/auth.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/auth.dto.ts) · [AuthService](../../backend/apps/auth-service/src/auth-service.service.ts) · [Client quản lý người dùng](../../frontend/src/services/users.ts)

## 1. Chọn đúng đường cấp tài khoản

| Tài khoản cần tạo | Nơi bắt đầu | Ai thực hiện theo quyền mặc định |
|---|---|---|
| Quản trị viên `ADMIN` hoặc giáo vụ `GIAO_VU` | `POST /api/v1/auth/users` | Admin |
| Nghiên cứu sinh `NCS` | [Nhập hồ sơ NCS](../phd-service/ncs.md) qua `POST /api/v1/ncs/import/confirm` | Giáo vụ hoặc admin có quyền `ncs.create` |
| Giảng viên hướng dẫn `GVHD` | [Nhập hồ sơ GVHD](../phd-service/supervisor.md) qua `POST /api/v1/gvhd/import/confirm` | Giáo vụ hoặc admin có quyền `gvhd.create` |

Cả hai đường đều dùng lệnh `auth.create-users`. Phải giữ quy tắc giới hạn loại tài khoản tạo trực tiếp ở gateway để luồng nhập hồ sơ nội bộ tiếp tục cấp được tài khoản NCS và GVHD.

### Tạo trực tiếp tài khoản nhân viên

Ví dụ body của `POST /api/v1/auth/users` trên môi trường thử nghiệm.

```json
{
  "users": [
    {
      "username": "GVU-TEST-01",
      "fullName": "Giáo vụ thử nghiệm",
      "email": "giaovu-test-01@example.org",
      "role": "GIAO_VU"
    }
  ]
}
```

1. `CreateUsersDto` yêu cầu mảng `users` có ít nhất một phần tử. Mỗi phần tử cần `username`, `fullName` và `role`. `email` và `password` tùy chọn. Nếu gửi mật khẩu qua HTTP, DTO yêu cầu tối thiểu 8 ký tự.
2. Gateway kiểm tra `user.create`. Chỉ cần một phần tử có vai trò ngoài `ADMIN` và `GIAO_VU`, gateway trả 400 cho toàn bộ yêu cầu. Danh tính và vai trò người thao tác lấy từ phiên.
3. `AuthService.createUsers` kiểm tra người tạo phải là admin nếu lô chứa tài khoản nhân viên. Khi cần, service tra lại vai trò qua `actorId`. Vì vậy giáo vụ có `user.create` nhưng gửi lô nhân viên vẫn nhận 403.
4. Mã đăng nhập trùng trong lô trả 400, đã tồn tại trong DB trả 409. Email được cắt khoảng trắng, chuyển chữ thường và kiểm tra định dạng, trùng trong lô hoặc trong DB. Email rỗng được coi là chưa cung cấp. Các truy vấn kiểm tra trùng không loại tài khoản đã xóa mềm.
5. Service chuẩn bị mật khẩu, băm bằng bcrypt với hệ số 10 và tạo người dùng cùng liên kết vai trò trong một giao dịch. Nếu thiếu vai trò trong DB, lỗi liên kết được chuyển thành 400. Nếu một thao tác ghi thất bại, toàn bộ lô bị hoàn tác.

Kết quả là mảng `[{ username, initialPassword }]`, kể cả khi chỉ tạo một tài khoản. Mật khẩu khởi tạo chỉ được trả ở lần tạo. `GET /auth/users/:id` không trả lại mật khẩu. Chỉ chuyển thông tin này tới đúng người nhận qua kênh được trường chấp thuận. Tránh đưa vào log, ảnh chụp, thông báo chung hoặc tài liệu bàn giao.

### Cấp tài khoản từ hồ sơ PhD

- [NcsImportService.confirm](../../backend/apps/phd-service/src/ncs/ncs-import.service.ts) kiểm tra lại các dòng nhập, dùng MSHV làm tên đăng nhập, gọi `auth.create-users` cho tài khoản còn thiếu rồi chuyển sang [NcsService.createMany](../../backend/apps/phd-service/src/ncs/ncs.service.ts) để lưu hồ sơ và tiến trình.
- [SupervisorService.importMany](../../backend/apps/phd-service/src/supervisor/supervisor.service.ts) dùng mã giảng viên để tra tài khoản, tạo tài khoản còn thiếu, tra lại ID rồi thêm hoặc cập nhật hồ sơ theo `maGv`.
- PhD dùng `auth.find-users` để lấy `User.id` sau khi cấp tài khoản. Không lấy `username` hoặc ID hồ sơ thay cho `userId`.

**Lưu ý bảo mật khi phát triển tiếp.** Luồng nhập NCS/GVHD hiện dùng mã học viên làm mật khẩu ban đầu. Đây là giá trị có thể dự đoán. Nên chuyển sang mật khẩu tạm ngẫu nhiên hoặc cơ chế kích hoạt một lần, đồng thời thiết kế cách chuyển thông tin cho đúng người nhận. Khi thay đổi phải kiểm tra cả phía gọi từ PhD và cách Auth chọn mật khẩu mặc định. Giữ yêu cầu đổi mật khẩu lần đầu.

### Khi đã có tài khoản nhưng thiếu hồ sơ

Giao dịch tạo tài khoản ở Auth kết thúc trước giao dịch lưu hồ sơ tại PhD. Nếu bước sau lỗi, tài khoản có thể đăng nhập được trong khi `GET /ncs/me` hoặc `GET /gvhd/me` trả 404.

1. Tra `GET /auth/users?keyword=...` theo mã, đối chiếu `username`, `roles`, `isActive` và `id`.
2. Tra hồ sơ theo đúng MSHV hoặc mã giảng viên, kiểm tra trường `userId` có khớp `User.id` không.
3. Kiểm tra lỗi ở bước nhập PhD, ví dụ thiếu danh mục mốc hoặc trùng dữ liệu. Xem trước lại tệp để xác định tài khoản sẽ được liên kết. Không tạo tài khoản khác hoặc xóa bản ghi cũ chỉ để vượt lỗi trùng.

## 2. Tìm kiếm và xem chi tiết

`GET /api/v1/auth/users` yêu cầu `user.read`, chỉ trả tài khoản chưa xóa mềm và xếp theo `createdAt` giảm dần.

| Tham số | Cách lọc |
|---|---|
| `role` | Có ít nhất một vai trò khớp tên, ví dụ `NCS` hoặc `GVHD`. |
| `status` | `active` tương ứng `isActive=true`, `locked` tương ứng `false`. |
| `keyword` | Tìm chuỗi con trong `username`, `fullName` hoặc `email`. |
| `page`, `limit` | Truyền cả hai để phân trang. [UsersService.list](../../frontend/src/services/users.ts) hiện bỏ hai tham số để nhận toàn bộ mảng cho giao diện lọc và thống kê. |

Ví dụ `GET /api/v1/auth/users?role=NCS&status=active&keyword=TEST&page=1&limit=20`. Mỗi dòng gồm `id`, `username`, `fullName`, `email`, `isActive`, `mustChangePassword`, `createdAt` và `roles` dạng mảng tên. Dùng `id` của dòng để gọi `GET /api/v1/auth/users/:id`. Tài khoản không tồn tại hoặc đã xóa trả 404.

## 3. Sửa hồ sơ cá nhân

| API | Đối tượng và dữ liệu |
|---|---|
| `GET /api/v1/auth/me` | Tài khoản đăng nhập. Trả thông tin cơ bản, `roles`, `permissions` và `mustChangePassword`. Tài khoản đã khóa trả 400, không tìm thấy trả 404. |
| `PATCH /api/v1/auth/me` | Admin hoặc giáo vụ sửa `fullName`, `email` của chính mình. |
| `PATCH /api/v1/ncs/me`, `PATCH /api/v1/gvhd/me` | NCS hoặc GVHD sửa thông tin liên hệ trên hồ sơ PhD qua API tương ứng. |

`updateMyProfile` yêu cầu ít nhất một trường hợp lệ. Họ tên sau khi cắt khoảng trắng dài 1–191 ký tự, email hợp lệ dài tối đa 191 ký tự và được chuyển về chữ thường. Email trùng trả 409. Điều kiện ghi kiểm tra lại tài khoản đang hoạt động, chưa bị xóa và còn vai trò phù hợp. Khi xử lý sai lệch email, đối chiếu đúng nguồn dữ liệu giữa hồ sơ Auth và PhD.

## 4. Khóa, mở khóa và đặt lại mật khẩu

`PATCH /api/v1/auth/users/:id/status` nhận `{"isActive":false}` để khóa hoặc `{"isActive":true}` để mở. Gateway yêu cầu `user.update`. `setUserStatus` chặn tự khóa và từ chối thay trạng thái NCS/GVHD qua route này bằng 400.

- Với NCS, xử lý theo [quyết định thay đổi trạng thái](../phd-service/decision.md). Với GVHD, dùng [trạng thái hồ sơ giảng viên](../phd-service/supervisor.md).
- Cả hai đường đều có thể gọi `setActive`. Khi khóa, service cập nhật `User.isActive` và thu hồi refresh token trong cùng giao dịch, sau đó dọn cache refresh. Kết quả trả `{ id, isActive }`. Khi mở khóa, người dùng đăng nhập lại.
- `PATCH /auth/users/:id/reset-password` là thao tác riêng, dùng ID tài khoản và quyền `user.reset_password`. [Đặt lại mật khẩu](password-recovery.md) giữ nguyên trạng thái khóa.

## 5. Kiểm tra hồi quy

- Dùng admin tạo một lô gồm giáo vụ và NCS qua HTTP. Kỳ vọng 400 và chưa tạo dòng nào. Kiểm tra nhập NCS qua PhD vẫn hoạt động.
- Thử tạo hai tài khoản có email chỉ khác chữ hoa/thường trong cùng lô, sau đó thử email của tài khoản đã có. Phân biệt 400 với 409.
- Kiểm tra danh sách trả đúng dạng mảng hoặc trang, chi tiết không chứa hash mật khẩu hay refresh token.
- Thử tự khóa, khóa NCS từ quản lý tài khoản và khóa một tài khoản nhân viên thử nghiệm khác. Đối chiếu kết quả với trạng thái đăng nhập và [cache quyền](permissions.md).
