# Tài liệu bàn giao kỹ thuật · auth-service

`auth-service` quản lý tài khoản đăng nhập, xác thực, phiên đăng nhập, vai trò, quyền và yêu cầu cấp lại mật khẩu. [`phd-service`](../phd-service/phd.md) quản lý hồ sơ học tập của nghiên cứu sinh (NCS) và hồ sơ giảng viên hướng dẫn (GVHD). Hai dịch vụ liên kết qua `User.id` bên Auth và `userId` trên hồ sơ bên PhD.

## 1. Chọn phần cần đọc

| Công việc | Tài liệu | Hàm hoặc thành phần cần xem |
|---|---|---|
| Đăng nhập, làm mới phiên, đăng xuất, đổi mật khẩu lần đầu | [Xác thực và phiên đăng nhập](sessions.md) | `login`, `refresh`, `rotate`, `logout`, `changePassword` |
| Tra quyền, kiểm tra lỗi 403, thêm quyền cho API | [Phân quyền tại gateway](permissions.md) | `JwtStrategy`, `MustChangePasswordGuard`, `PermissionGuard`, `PermissionsService` |
| Cấp tài khoản, quản lý người dùng, khóa và mở khóa | [Quản lý tài khoản](accounts.md) | `createUsers`, `listUsers`, `setUserStatus`, `setActive` |
| Quên mật khẩu, duyệt yêu cầu, cấp mật khẩu tạm | [Khôi phục mật khẩu](password-recovery.md) | `createForgotPasswordRequest`, `handledRoles`, `resetPassword` |

**Khi xử lý lỗi**, trước tiên xác định yêu cầu bị chặn ở gateway hay đã tới `AuthService`. Ví dụ, giáo vụ có thể vượt qua kiểm tra `user.create` ở gateway nhưng vẫn nhận 403 khi tạo tài khoản nhân viên. Quy tắc về vai trò đích được kiểm tra thêm trong service.

## 2. Kiến trúc và đường đi của yêu cầu

![alt text](image.png)

| Thành phần | Trách nhiệm |
|---|---|
| [NextAuth](../../frontend/src/auth.ts) và [client Auth](../../frontend/src/services/auth.ts) | Đăng nhập bằng thông tin người dùng, quản lý phiên giao diện, làm mới cặp token và gọi đăng xuất. |
| [AuthModule tại gateway](../../backend/apps/api-gateway/src/auth/auth.module.ts) | Đăng ký các guard toàn cục. Thay đổi ở đây ảnh hưởng cả API của PhD, tài liệu và thông báo. |
| [Controller HTTP](../../backend/apps/api-gateway/src/auth/auth.controller.ts) | Nhận request, kiểm tra quyền, lấy danh tính từ JWT và gửi lệnh TCP. Tên lớp `AuthController` cũng xuất hiện ở phía microservice. |
| [DTO dùng chung](../../backend/lib/contracts/src/dto/auth.dto.ts) | Định nghĩa và kiểm tra dữ liệu vào. [File DTO trong Auth](../../backend/apps/auth-service/src/dto/auth.dto.ts) xuất lại các khai báo dùng chung. |
| [Điểm khởi động](../../backend/apps/auth-service/src/main.ts) và [module gốc](../../backend/apps/auth-service/src/auth-service.module.ts) | Khởi động NestJS qua TCP, đăng ký JWT, Prisma, lịch dọn token (cron) và kết nối thông báo. |
| [Controller TCP](../../backend/apps/auth-service/src/auth-service.controller.ts) | Nhận `@MessagePattern` và chuyển dữ liệu tới đúng hàm nghiệp vụ. |
| [AuthService](../../backend/apps/auth-service/src/auth-service.service.ts) | Kiểm tra thông tin đăng nhập, thực hiện nghiệp vụ tài khoản và quản lý vòng đời token. |
| [PrismaService](../../backend/apps/auth-service/src/prisma/prisma.service.ts) và [schema](../../backend/apps/auth-service/prisma/schema.prisma) | Truy cập MariaDB qua Prisma. Các giao dịch tại Auth chỉ bao phủ dữ liệu trong cơ sở dữ liệu này. |

## 3. Bảng tra cứu API

Các đường dẫn sau dùng tiền tố `/api/v1`. Gửi JSON cho các yêu cầu có body. Route có xác thực nhận `Authorization: Bearer <access_token>`. “Công khai” nghĩa là gateway không yêu cầu access token. Hai thao tác làm mới phiên và đăng xuất vẫn nhận `refreshToken` trong body.

### Phiên đăng nhập và hồ sơ cá nhân

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Dữ liệu đầu vào |
|---|---|---|---|
| `POST /auth/login` | Công khai | `auth.login` | `LoginDto` |
| `POST /auth/refresh` | Công khai | `auth.refresh` | `RefreshDto` |
| `POST /auth/logout` | Công khai | `auth.logout` | `RefreshDto` |
| `GET /auth/me` | Đã đăng nhập, kể cả khi phải đổi mật khẩu | `auth.me` | Theo tài khoản |
| `PATCH /auth/me` | `ADMIN` hoặc `GIAO_VU` | `auth.update-me` | `UpdateMyAccountProfileDto` |
| `POST /auth/change-password` | Đã đăng nhập, kể cả khi phải đổi mật khẩu | `auth.change-password` | `ChangePasswordDto` |

### Quản lý tài khoản

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Dữ liệu đầu vào |
|---|---|---|---|
| `POST /auth/users` | `user.create` và điều kiện tạo trực tiếp của admin | `auth.create-users` | `CreateUsersDto` |
| `GET /auth/users` | `user.read` | `auth.list-users` | Query `ListUsersQueryDto` |
| `GET /auth/users/:id` | `user.read` | `auth.get-user` | ID tài khoản |
| `PATCH /auth/users/:id/status` | `user.update` | `auth.set-user-status` | ID tài khoản và `SetUserStatusDto` |
| `PATCH /auth/users/:id/reset-password` | `user.reset_password` và phạm vi vai trò đích | `auth.reset-password` | ID tài khoản |

### Yêu cầu quên mật khẩu

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Dữ liệu đầu vào |
|---|---|---|---|
| `POST /auth/forgot-password` | Công khai | `auth.forgot-password` | `ForgotPasswordDto` |
| `GET /auth/forgot-password-requests` | `user.reset_password` | `auth.list-forgot-requests` | Query `ListForgotPasswordQueryDto` |
| `PATCH /auth/forgot-password-requests/:id/approve` | `user.reset_password` và đúng nhóm phụ trách | `auth.approve-forgot-request` | ID yêu cầu |
| `PATCH /auth/forgot-password-requests/:id/reject` | `user.reset_password` và đúng nhóm phụ trách | `auth.reject-forgot-request` | ID yêu cầu và `RejectForgotPasswordDto` |

Các tham số `:id` đều qua `ParseUUIDPipe`. Với hai API danh sách, [hàm phân trang](../../backend/apps/auth-service/src/helpers/pagination.util.ts) trả mảng khi thiếu `page` hoặc `limit`. Truyền cả hai để nhận `{ data, total, page, limit, totalPages }`. Trang bắt đầu từ 1, tối đa 100 dòng mỗi trang. Khi rỗng, `total = 0` và `totalPages = 1`.

### Lệnh TCP dùng nội bộ

Các lệnh sau được gọi trực tiếp giữa các service. Không đưa `actorId`, `actorRoles` hoặc quyền do trình duyệt tự khai vào các lệnh nội bộ.

| Lệnh | Payload | Kết quả và nơi dùng |
|---|---|---|
| `auth.permissions` | `{ userId }` | Mảng mã quyền đã loại trùng cho gateway. Tài khoản không tồn tại, đã khóa hoặc đã xóa trả `[]`. |
| `auth.find-users` | `{ usernames }` | Tra theo danh sách tên đăng nhập khi nhập hồ sơ. Trả ID, mã, họ tên, trạng thái hoạt động và vai trò. |
| `auth.find-users-by-ids` | `{ ids }` | Tra thông tin tài khoản theo UUID, có thêm email. Dùng cho [nhật ký](../phd-service/audit.md) và người duyệt đề nghị. |
| `auth.find-emails` | `{ emails }` | Trả các cặp `email` và `username` đang giữ địa chỉ để kiểm tra trùng khi nhập NCS. |
| `auth.get-users-by-role` | `{ role }` | Trả tài khoản đang hoạt động, chưa xóa theo vai trò. PhD dùng để tìm người nhận thông báo. |
| `auth.set-active` | `{ userId, isActive }` | Đồng bộ khóa hoặc mở khóa từ [quyết định](../phd-service/decision.md) và [hồ sơ GVHD](../phd-service/supervisor.md). |
| `ping` | `{}` | Trả `pong` để gateway kiểm tra kết nối TCP. |

PhD còn gọi `auth.create-users` khi nhập hồ sơ. Đây là lệnh dùng chung với API quản lý người dùng. Xem [hai đường cấp tài khoản](accounts.md) trước khi thay đổi quy tắc tạo mới.

## 4. Chẩn đoán nhanh nếu test lại bị lỗi

| Biểu hiện | Kiểm tra trước |
|---|---|
| 400 | Tên trường JSON, định dạng UUID, mật khẩu cũ, vai trò đích và trạng thái yêu cầu. [Gateway](../../backend/apps/api-gateway/src/main.ts) bật `whitelist` và `transform`. |
| 401 | Phân biệt sai thông tin đăng nhập, access token hết hạn và lỗi refresh. Đọc `message`, tránh ghi token vào log. |
| 403 | Xem `mustChangePassword`, vai trò trong token, quyền hiện tại và giới hạn theo tài khoản đích. Khi đăng nhập, đúng mật khẩu nhưng tài khoản bị khóa cũng trả 403. |
| 404 hoặc 409 | Kiểm tra đúng ID tài khoản hay ID yêu cầu. Khi tạo tài khoản, đối chiếu mã và email đã chuẩn hóa. |
| 429 | Kiểm tra giới hạn theo từng route và số lần giao diện gửi lại yêu cầu. |
| 503 hoặc 504 | Kiểm tra `services.AUTH_SERVICE` trong `GET /ping` và [bộ lọc lỗi gateway](../../backend/apps/api-gateway/src/common/filters/rpc-to-http.filter.ts). Gateway chờ lệnh Auth thông thường 5 giây, riêng truy vấn quyền 3 giây. |

## 5. Kiểm tra khi nhận bàn giao

Chạy từ `backend/` để kiểm tra cách gateway xử lý cập nhật hồ sơ.

```bash
npm test -- apps/api-gateway/src/profile-update.spec.ts
```

[File kiểm thử này](../../backend/apps/api-gateway/src/profile-update.spec.ts) có ca kiểm tra `PATCH /auth/me` cho bốn vai trò và các ca liên quan tới hồ sơ NCS/GVHD. Phần TCP được mô phỏng. Để xác minh phiên đăng nhập và cấp lại mật khẩu, dùng tài khoản riêng trên hệ thống thử nghiệm.

1. Tạo tài khoản giáo vụ từ admin. Đăng nhập lần đầu, kiểm tra cờ đổi mật khẩu và khả năng truy cập API trước, sau khi đổi.
2. Nhập một NCS và một GVHD qua PhD. Kiểm tra `GET /auth/me` trả ID tài khoản khớp `userId` trên đúng hồ sơ.
3. Làm mới phiên, dùng cặp token mới, sau đó đăng xuất. Đối chiếu trạng thái thu hồi refresh token theo [hướng dẫn phiên](sessions.md).
4. Gửi yêu cầu quên mật khẩu của NCS và giáo vụ. Kiểm tra đúng hàng đợi, thử duyệt và từ chối trên hai yêu cầu khác nhau.
5. Kiểm tra một route cho phép và một route bị từ chối ở từng vai trò. Đối chiếu bộ nhớ đệm quyền trước khi kết luận cấu hình sai.

## 6. Hướng phát triển tiếp · bảo đảm mỗi yêu cầu chỉ được xử lý một lần

Hiện tại, `approveForgotPasswordRequest` kiểm tra trạng thái, gọi `resetPassword` rồi mới cập nhật yêu cầu. Hai bước ghi nằm ở hai giao dịch riêng. Nếu bước sau thất bại, mật khẩu có thể đã đổi trong khi yêu cầu vẫn hiển thị chờ xử lý.

Đề xuất dùng một giao dịch Prisma để kiểm tra quyền xử lý, cập nhật có điều kiện theo `id` và `CHO_XU_LY`, đổi mật khẩu và thu hồi refresh token. Nhánh từ chối cũng cần điều kiện trạng thái tương tự. Chỉ trả mật khẩu tạm sau khi giao dịch hoàn tất. Kiểm thử hai người duyệt đồng thời, một người duyệt trong lúc người khác từ chối và lỗi giữa các bước ghi. Kết quả mong đợi là một quyết định cuối cùng và không có thay đổi mật khẩu nếu giao dịch thất bại.
