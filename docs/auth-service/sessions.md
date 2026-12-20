[← Tổng quan auth-service](auth.md)

# Xác thực và phiên đăng nhập

[Gateway HTTP](../../backend/apps/api-gateway/src/auth/auth.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/auth.dto.ts) · [Controller TCP](../../backend/apps/auth-service/src/auth-service.controller.ts) · [AuthService](../../backend/apps/auth-service/src/auth-service.service.ts) · [NextAuth](../../frontend/src/auth.ts)

## 1. Đăng nhập

`POST /api/v1/auth/login` nhận `username` và `password` là hai chuỗi bắt buộc. `AuthService.login` tìm tài khoản chưa xóa theo `username` rồi so mật khẩu với giá trị băm bằng bcrypt. Sai mã hoặc sai mật khẩu cùng trả 401. Chỉ sau khi mật khẩu đúng, service mới kiểm tra `isActive` và trả 403 nếu tài khoản đã khóa.

Ví dụ phản hồi cho một NCS cần đổi mật khẩu lần đầu. Các giá trị token đã được thay bằng ký hiệu minh họa.

```json
{
  "user": {
    "id": "11111111-1111-4111-8111-111111111111",
    "username": "NCS-TEST-01",
    "fullName": "Nghiên cứu sinh thử nghiệm",
    "email": null,
    "roles": ["NCS"],
    "mustChangePassword": true
  },
  "access_token": "<access-token>",
  "refresh_token": "<refresh-token>"
}
```

| Thành phần | Nội dung và cách dùng |
|---|---|
| `access_token` | JWT dùng cho API có xác thực. Gồm `sub` là ID tài khoản, `username`, `roles` và `mustChangePassword`. Gateway kiểm tra chữ ký và thời hạn qua [JwtStrategy](../../backend/apps/api-gateway/src/auth/strategies/jwt.strategy.ts). |
| `refresh_token` | JWT dùng để xin cặp token mới. Chứa `sub`, `username` và mã riêng `jti`. Auth lưu SHA-256 của chuỗi token vào `RefreshToken.tokenHash`. |
| `RefreshToken` | Mỗi dòng thuộc một `userId`. `expiresAt` lấy từ `exp` của refresh token, `revokedAt` ghi thời điểm thu hồi. Một tài khoản có thể có nhiều phiên. |

Thời hạn do `JWT_ACCESS_EXPIRES` và `JWT_REFRESH_EXPIRES` quyết định tại thời điểm ký. Hai loại JWT dùng khóa ký riêng. Các khoảng thời gian 15 giây và 60 giây ở phần dưới là cơ chế phối hợp làm mới phiên, không phải thời hạn sống của token.

## 2. Đổi mật khẩu lần đầu

1. Sau khi đăng nhập, [`useAuth`](../../frontend/src/hooks/use-auth.ts) đọc phiên NextAuth và gọi `GET /api/v1/auth/me` để đối chiếu `mustChangePassword`. Nếu cờ bật, [màn hình đăng nhập](../../frontend/src/components/auth/login/login-form.tsx) mở hộp thoại đổi mật khẩu.
2. Gateway vẫn cho phép `GET /auth/me` và `POST /auth/change-password` khi phải đổi mật khẩu. Các API nghiệp vụ có xác thực thông thường bị [MustChangePasswordGuard](../../backend/apps/api-gateway/src/common/guards/mustChangePassword.guard.ts) chặn với 403.
3. Gửi `POST /api/v1/auth/change-password` kèm access token và JSON gồm `oldPassword`, `newPassword`. DTO yêu cầu mật khẩu mới dài tối thiểu 8 ký tự. [Biểu mẫu lần đầu](../../frontend/src/components/auth/login/first-login-password-modal.tsx) còn kiểm tra nhập lại khớp và khác mật khẩu cũ. Hàm backend hiện kiểm tra mật khẩu cũ nhưng chưa tự so sánh hai mật khẩu để chặn dùng lại (cần cải thiện, chỗ này là BUG).
4. `changePassword` băm mật khẩu mới bằng bcrypt với hệ số 10, tắt `mustChangePassword` và thu hồi toàn bộ refresh token còn hoạt động trong một giao dịch. Sau đó service xóa bộ nhớ đệm làm mới phiên của người dùng và phát sự kiện `TAI_KHOAN_DOI_MAT_KHAU`.
5. API trả `{ message }`. Người dùng chọn **Đăng nhập lại** để kết thúc phiên cũ rồi đăng nhập bằng mật khẩu mới. Access token cũ vẫn mang giá trị `mustChangePassword` tại thời điểm ký.

## 3. Làm mới phiên

`POST /api/v1/auth/refresh` nhận trường **`refreshToken`** theo kiểu camelCase. Giá trị lấy từ **`refresh_token`** trong phản hồi đăng nhập hoặc lần làm mới gần nhất. Thành công trả `{ access_token, refresh_token }`. Client cần thay cả hai giá trị.

![alt text](image-1.png)

### Ba cơ chế dễ nhầm

| Vị trí | Khóa và thời điểm | Tác dụng |
|---|---|---|
| Callback `jwt` của NextAuth | Khi callback chạy và access token còn tối đa 60 giây | Chủ động gọi refresh trước khi token hết hạn. |
| [`withRefreshLock`](../../frontend/src/lib/auth/refresh-lock.ts) | Theo `userId` trong lúc đang chờ lời gọi refresh | Các yêu cầu đồng thời cùng khóa dùng chung một Promise. Khóa được gỡ khi lời gọi kết thúc. |
| `AuthService.refreshCache` | Theo SHA-256 của refresh token, tối đa 15 giây từ khi bắt đầu | Sau khi JWT được xác minh, cùng token có thể nhận lại cùng kết quả. Nếu lời gọi lỗi, mục cache bị loại. |

Hai bộ nhớ đệm trên nằm trong từng tiến trình. Khi chạy nhiều bản sao hoặc nhiều phiên của cùng tài khoản, cần kiểm thử thao tác đồng thời. Khóa giao diện theo người dùng có phạm vi rộng hơn khóa theo từng refresh token ở backend (Cách này hiện tại chỉ dùng tạm thời trên 1 instance Backend, nếu có nhiều instance thì sẽ không hoạt động).

`rotate` trả 401 nếu thiếu bản ghi, sai chủ sở hữu, đã hết hạn hoặc tài khoản không còn hoạt động. Khi phát hiện dùng lại bản ghi đã thu hồi và chưa hết hạn ngoài khoảng chia sẻ kết quả, service thu hồi các refresh token còn hoạt động của cùng tài khoản. Vì vậy, dùng nhầm token từ một phản hồi cũ có thể ảnh hưởng cả phiên trên thiết bị khác.

## 4. Đăng xuất và thu hồi

| Thao tác | Tác động đến refresh token |
|---|---|
| `POST /auth/logout` với `{ refreshToken }` | Đánh dấu thu hồi dòng khớp mã băm. Dọn cache liên quan. Trả thông báo thành công kể cả khi không cập nhật được dòng nào do token đã thu hồi. |
| Người dùng đổi mật khẩu | Thu hồi mọi refresh token còn hoạt động và tắt yêu cầu đổi mật khẩu. |
| Nhân viên [đặt lại mật khẩu](password-recovery.md) | Thu hồi mọi refresh token còn hoạt động và bật yêu cầu đổi mật khẩu. |
| [Khóa tài khoản](accounts.md) | Đặt `isActive=false` và thu hồi các refresh token còn hoạt động. Mở khóa không khôi phục những token đó. |

**Phân biệt thu hồi refresh token và hiệu lực access token.** JWT đã phát hành có thể còn được gateway chấp nhận tới khi hết hạn, tùy guard và điều kiện của từng route. Đừng dùng riêng một lần gọi bằng access token cũ để kết luận thao tác đăng xuất thất bại. Xem thêm [bộ nhớ đệm quyền](permissions.md).

[AuthCronService.cleanTokens](../../backend/apps/auth-service/src/auth-cron.service.ts) chạy lúc 03:00 hằng ngày theo múi giờ tiến trình. Tác vụ xóa các dòng refreshToken đã hết hạn (quá 7 ngày) hoặc bị thu hồi hơn 24 giờ. Khi đối chiếu dữ liệu lịch sử, bản ghi refresh token cũ có thể đã được dọn.

## 5. Kiểm tra phía giao diện

- NextAuth giữ cặp token trong JWT của phiên. Callback `session` cung cấp `access_token`, thời điểm hết hạn và thông tin người dùng cho client. Callback này không đưa `refresh_token` vào đối tượng session trả cho giao diện.
- [Axios client](../../frontend/src/lib/api/axios.ts) lấy session và gắn Bearer token khi chạy trong trình duyệt. Nếu API có xác thực trả 401, interceptor gọi `signOut`. Nếu làm mới thất bại, NextAuth đặt `RefreshTokenError`.
- Sự kiện `signOut` thử gửi refresh token hiện tại tới backend. Nếu lời gọi lỗi, giao diện vẫn có thể kết thúc phiên cục bộ. Cần đối chiếu với backend khi kiểm tra thu hồi.

## 6. Ca kiểm thử đề xuất

Dùng tài khoản thử nghiệm riêng. Không lưu JWT hay mật khẩu vào ảnh chụp, log hoặc tệp kiểm thử dùng chung.

1. Đăng nhập sai mật khẩu, sau đó dùng đúng mật khẩu của tài khoản thử đã khóa. Kiểm tra lần lượt 401 và 403.
2. Dùng tài khoản có `mustChangePassword=true`. Kiểm tra `GET /auth/me` được phép, API nghiệp vụ bị chặn và đăng nhập lại sau khi đổi trả cờ `false`.
3. Kiểm thử hai lần gọi refresh đồng thời trên cùng tiến trình với cùng token. Kỳ vọng một lần xoay token và cùng cặp kết quả. Dùng đồng hồ giả lập trong kiểm thử để kiểm tra nhánh hết khoảng chia sẻ.
4. Đăng xuất một phiên rồi kiểm tra dòng `RefreshToken` tương ứng có `revokedAt`. Kiểm tra riêng trường hợp đổi hoặc đặt lại mật khẩu khi tài khoản có nhiều phiên.
