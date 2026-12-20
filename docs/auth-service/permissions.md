[← Tổng quan auth-service](auth.md)

# Phân quyền tại API Gateway

Hệ thống áp dụng phân quyền theo vai trò (RBAC). Quyền của tài khoản là hợp các quyền từ những vai trò được gán. Sau khi qua gateway, từng service còn kiểm tra quan hệ với hồ sơ hoặc điều kiện của thao tác. Ví dụ, có `document.read` vẫn cần thỏa [quyền đọc trên từng tài liệu](../document-service/access-download.md).

## 1. Dữ liệu vai trò và quyền

[Schema Auth](../../backend/apps/auth-service/prisma/schema.prisma) liên kết `User → UserRole → Role → RolePermission → Permission`. Hai bảng nối có khóa chính ghép để tránh gán trùng cùng một cặp. `AuthService.flattenPermissions` dùng `Set` loại trùng mã quyền giữa các vai trò.

| Nguồn | Nội dung cần kiểm tra |
|---|---|
| [permissions.ts](../../backend/lib/contracts/src/permissions.ts) | Hằng số vai trò và mã quyền mà controller sử dụng, ví dụ `USER_RESET_PASSWORD` tương ứng `user.reset_password`. |
| [seed.ts](../../backend/apps/auth-service/prisma/seed.ts) | Bộ quyền mặc định của bốn vai trò hệ thống. |
| `UserRole`, `RolePermission` | Vai trò và quyền thực tế trong cơ sở dữ liệu đang sử dụng. |
| `GET /api/v1/auth/me` | Danh sách `roles`, `permissions` và `mustChangePassword` mà Auth đọc cho tài khoản hiện tại. |

**Lưu ý khi cập nhật quyền.** Seed xóa các liên kết `RolePermission` cũ của từng vai trò hệ thống rồi tạo lại theo danh sách trong mã. Chạy lại có thể ghi đè quyền đã tùy chỉnh tại trường. Trước khi áp dụng, đối chiếu chênh lệch và chuẩn bị cách khôi phục. Với tài khoản admin đã tồn tại, nhánh `upsert` hiện không đặt lại mật khẩu.

## 2. Thứ tự kiểm tra một yêu cầu

[AuthModule của gateway](../../backend/apps/api-gateway/src/auth/auth.module.ts) đăng ký bốn guard theo thứ tự sau.

| Bước | Guard | Hành vi |
|---:|---|---|
| 1 | [JwtAuthGuard](../../backend/apps/api-gateway/src/common/guards/jwt-auth.guard.ts) | Bỏ qua kiểm tra JWT với `@Public()`. Các route còn lại yêu cầu Bearer token hợp lệ. [JwtStrategy](../../backend/apps/api-gateway/src/auth/strategies/jwt.strategy.ts) ánh xạ `sub` thành `req.user.id`. |
| 2 | [AppThrottlerGuard](../../backend/apps/api-gateway/src/common/guards/app-throttler.guard.ts) | Đếm theo ID tài khoản nếu có, tiếp theo là `username` viết thường trong body, cuối cùng là IP. |
| 3 | [MustChangePasswordGuard](../../backend/apps/api-gateway/src/common/guards/mustChangePassword.guard.ts) | Nếu JWT có `mustChangePassword=true`, chặn bằng 403 trừ route `@Public()` hoặc `@AllowMustChange()`. |
| 4 | [PermissionGuard](../../backend/apps/api-gateway/src/common/guards/permission.guard.ts) | Đọc `@RequirePermissions` trên handler trước, sau đó mới xét cấu hình của lớp. Khi có yêu cầu, người dùng thông thường phải có đủ mọi mã quyền được liệt kê. |

Nếu route không khai báo `@RequirePermissions`, guard thứ tư cho qua mà không gọi `auth.permissions`. Các guard trước đó và kiểm tra riêng trong controller vẫn áp dụng. Ví dụ `PATCH /auth/me` kiểm tra trực tiếp vai trò `ADMIN` hoặc `GIAO_VU`.

Với route có yêu cầu quyền, `PermissionGuard` từ chối tập quyền rỗng trước khi xét ngoại lệ `ADMIN`. Admin có tập quyền khác rỗng được bỏ qua phép so khớp từng mã ở guard này. Các kiểm tra vai trò hoặc phạm vi nghiệp vụ trong service vẫn có hiệu lực.

### Giới hạn tần suất

Hai quy tắc toàn cục có cửa sổ 60 giây. Ngưỡng mặc định là 100 lần, kèm ngưỡng 30 lần cho phương thức khác GET. [Các decorator riêng](../../backend/apps/api-gateway/src/common/decorators/rate-limit.decorator.ts) điều chỉnh ngưỡng trên từng route.

| Nhóm thao tác Auth | Giới hạn tại route |
|---|---|
| Đăng nhập, gửi yêu cầu quên mật khẩu, sửa thông tin cá nhân, đổi mật khẩu | `@LimitStrict()`, 5 lần/phút |
| Tạo người dùng, đặt lại mật khẩu, duyệt hoặc từ chối yêu cầu | `@LimitMedium()`, 10 lần/phút |
| Làm mới phiên và đăng xuất | `@SkipAllLimits()`, bỏ qua cả hai quy tắc nói trên |

## 3. Bộ nhớ đệm quyền

[PermissionsService.get](../../backend/apps/api-gateway/src/auth/services/permissions.service.ts) tra cache theo `userId`. Khi cần tải lại, gateway gọi `auth.permissions` với thời gian chờ 3 giây. Các yêu cầu đồng thời của cùng người dùng dùng chung một lần gọi đang chạy. Thời gian lưu lấy từ `PERMISSION_CACHE_TTL_MS`, mặc định 60.000 ms.

- `AuthService.getPermissions` chỉ đọc tài khoản `isActive=true` và `deletedAt=null`. Nếu không tìm thấy, trả mảng rỗng.
- Khi `PATCH /auth/users/:id/status` thành công, gateway gọi `invalidate(id)` trên tiến trình vừa xử lý. Mỗi bản sao gateway có bộ nhớ đệm riêng.
- PhD gọi trực tiếp `auth.set-active` khi đồng bộ trạng thái. Lệnh này không đi qua bước `invalidate` của controller HTTP. Quyền trong cache có thể còn hiệu lực tới khi hết hạn.
- Vai trò và cờ đổi mật khẩu nằm trong access token. Thay đổi dữ liệu tài khoản không viết lại JWT đã ký. Khi kiểm tra một thay đổi phân quyền, đối chiếu cả phiên mới và bộ nhớ đệm.

## 4. Phạm vi theo vai trò mặc định

| Vai trò | Cổng giao diện | Phạm vi đáng chú ý |
|---|---|---|
| `ADMIN` | `/admin` | Quản lý tài khoản nhân viên, tra nhật ký, xử lý yêu cầu quên mật khẩu của giáo vụ. |
| `GIAO_VU` | `/academic` | Quản lý nghiệp vụ đào tạo, truy vấn tài khoản, đặt lại mật khẩu cho NCS và GVHD. Có `user.create` trong seed nhưng Auth giới hạn tạo trực tiếp tài khoản nhân viên cho admin. |
| `GVHD` | `/supervisor` | Theo dõi NCS phụ trách, gửi hoặc xác nhận đề nghị, truy cập tài liệu trong phạm vi được phép. |
| `NCS` | `/student/progress` | Theo dõi tiến trình, nộp minh chứng, tạo đề nghị và truy cập hồ sơ cá nhân. |

Backend có thể trả nhiều vai trò. [NextAuth](../../frontend/src/auth.ts) chọn vai trò đầu tiên thuộc bốn mã hỗ trợ làm `session.user.role`. [`useAuth`](../../frontend/src/hooks/use-auth.ts) dùng vai trò đó để điều hướng. Nếu mở sai cổng, kiểm tra cả mảng `roles` từ backend và vai trò được chọn phía giao diện.

## 5. Khi thêm một quyền mới

1. Khai báo mã quyền trong `PERMISSIONS`, xác định vai trò nào cần quyền này và cập nhật dữ liệu phân quyền một cách có kiểm soát.
2. Gắn `@RequirePermissions(...)` tại gateway. Trong service, kiểm tra thêm đối tượng đích nếu quyền phụ thuộc người sở hữu hoặc phân công.
3. Kiểm tra menu và nút thao tác trong giao diện. Gọi trực tiếp API với tài khoản có quyền và thiếu quyền để xác nhận backend thực thi đúng.
4. Thử cả tài khoản bị khóa, yêu cầu đổi mật khẩu và trường hợp quyền vừa thay đổi khi cache còn hiệu lực. Cập nhật bảng API của module liên quan.
