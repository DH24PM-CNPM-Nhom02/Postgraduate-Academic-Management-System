[← Tổng quan notification-service](notification.md)

# Hộp thư, bộ đếm chưa đọc và giao diện

[Gateway](../../backend/apps/api-gateway/src/notification/notification.controller.ts) · [DTO truy vấn](../../backend/lib/contracts/src/dto/notification.dto.ts) · [Controller TCP](../../backend/apps/notification-service/src/notification-service.controller.ts) · [Service](../../backend/apps/notification-service/src/notification-service.service.ts)

## 1. Truy vấn hộp thư cá nhân

`GET /api/v1/notifications` lấy thông báo còn hạn của tài khoản đang đăng nhập. Gateway lấy `userId` từ `@CurrentUser()`. Giao diện chỉ gửi bộ lọc. Người dùng không chọn hộp thư của tài khoản khác bằng query.

| Query HTTP | Trường TCP | Quy tắc |
|---|---|---|
| `page` | `trang` | Số nguyên từ 1, mặc định 1. |
| `limit` | `soLuong` | Số nguyên 1–50, mặc định 20. Gateway trả 400 nếu vượt giới hạn. |
| `unread` | `chiChuaDoc` | Dùng `unread=true` để chỉ lấy chưa đọc. Bỏ qua hoặc gửi `false` để lấy cả hai trạng thái. |
| `group` | `nhom` | Một trong `QUYET_DINH`, `TIEN_DO`, `NHAC_HAN`, `HE_THONG`, `CANH_BAO_KY_THUAT`. Bỏ tham số để lấy mọi nhóm. |

DTO chỉ chuyển giá trị boolean `true` hoặc chuỗi `"true"` thành đúng. `unread=1` không bật bộ lọc. `ALL` là lựa chọn nội bộ của giao diện và bị loại trước khi gửi. Dùng tên cột HTTP khi thử bằng Postman.

Ví dụ `GET /api/v1/notifications?unread=true&group=TIEN_DO&page=1&limit=20`. Phản hồi minh họa đã lược bớt một số trường của thông báo.

```json
{
  "items": [
    {
      "id": "44444444-4444-4444-8444-444444444444",
      "nhom": "TIEN_DO",
      "loai": "MOC_DUOC_DUYET",
      "tieuDe": "Mốc 2 đã được duyệt",
      "noiDung": "Minh chứng mốc 2 của bạn đã được duyệt. Mốc 3 đã được mở để bạn nộp minh chứng.",
      "duLieu": { "thuTu": 2, "mocKeTiep": 3 },
      "daDoc": false,
      "readAt": null,
      "createdAt": "2026-12-01T02:00:00.000Z",
      "hetHanAt": "2027-12-01T02:00:00.000Z"
    }
  ],
  "tong": 1,
  "trang": 1,
  "soLuong": 20
}
```

`danhSach` đếm và đọc dữ liệu với cùng điều kiện trong một giao dịch Prisma, xếp theo `createdAt` giảm dần. `tong` là tổng số bản ghi khớp bộ lọc trên mọi trang, `soLuong` là kích thước trang, còn `items.length` là số dòng thực nhận. Nếu `trang * soLuong < tong` thì còn trang tiếp theo. Danh sách rỗng hợp lệ có `items: []` và `tong: 0` khi không có dòng khớp.

## 2. Bộ đếm và thao tác đọc

| API dưới `/api/v1` | Phạm vi | Kết quả |
|---|---|---|
| `GET /notifications/unread-count` | Tất cả nhóm của tài khoản, chưa đọc và còn hạn | `{"soLuong":7}` nghĩa là còn 7 thông báo chưa đọc. |
| `PATCH /notifications/:id/read` | Một ID thông báo thuộc người gọi và còn hạn | Trả bản ghi. Lần đầu đặt `daDoc=true`, ghi `readAt` và tính lại `hetHanAt`. |
| `PATCH /notifications/read-all` | Các thông báo chưa đọc còn hạn trên toàn hộp thư, tối đa 1.000 dòng mỗi lần | `{"soLuong":7}` nghĩa là đã xử lý 7 dòng trong lần gọi này. |

Hai route PATCH không cần dữ liệu nghiệp vụ trong body. Dùng `items[i].id` từ danh sách. Nếu thông báo đã đọc và còn hạn, gọi lại `read` trả bản ghi hiện tại, giữ nguyên thời điểm đọc đầu tiên. ID không tồn tại, thuộc người khác hoặc đã hết hạn đều trả 404.

**Đánh dấu tất cả có hiệu lực ngoài tab đang xem.** Service không nhận bộ lọc `group` hay `page` ở thao tác này. Các dòng được chọn dùng chung thời điểm đọc nhưng [hạn lưu](retention.md) được tính riêng từng dòng. Khi có hơn 1.000 thông báo chưa đọc, cần lấy lại số chưa đọc sau thao tác. Giá trị trả về là 1.000 chưa đủ để kết luận hộp thư đã được đọc hết.

## 3. Kiểm tra bằng curl

Đặt `API` là URL gateway kết thúc bằng `/api/v1` và `TOKEN` là access token của tài khoản thử nghiệm. Gọi hai truy vấn dưới đây để ghi lại số chưa đọc và chọn một ID trong `items`.

```bash
curl -fsS -H "Authorization: Bearer $TOKEN" "$API/notifications/unread-count"
curl -fsS -H "Authorization: Bearer $TOKEN" \
  "$API/notifications?unread=true&page=1&limit=20"
```

Gán ID vừa chọn cho `NOTIFICATION_ID`. Chỉ dùng tài khoản thử nghiệm vì thao tác sau thay đổi trạng thái đọc và thời hạn lưu.

```bash
curl -fsS -X PATCH -H "Authorization: Bearer $TOKEN" \
  "$API/notifications/$NOTIFICATION_ID/read"
curl -fsS -H "Authorization: Bearer $TOKEN" "$API/notifications/unread-count"
```

Nếu không có thông báo khác vừa đến hoặc hết hạn, bộ đếm giảm một. Gọi lại cùng ID không làm giảm thêm. Thử cùng ID với tài khoản khác, kỳ vọng 404.

## 4. Giao diện lấy và cập nhật dữ liệu

[NotificationBellPopover](../../frontend/src/components/notification/NotificationBellPopover.tsx) gọi [các hook TanStack Query](../../frontend/src/hooks/use-notifications.ts) thông qua [client API](../../frontend/src/services/notification.service.ts).

- Hai truy vấn danh sách và bộ đếm chỉ bật khi có access token. Khóa cache gồm ID tài khoản. Danh sách có thêm bộ lọc để tách từng tab.
- Hook đặt `staleTime` 10 giây, `refetchInterval` 25 giây và cho phép tải lại khi cửa sổ lấy lại tiêu điểm. Chuông đang dùng truy vấn định kỳ. Sự kiện TCP nội bộ không trực tiếp đẩy dữ liệu tới trình duyệt.
- Chuông yêu cầu 30 dòng ở trang đầu cho từng tab **Tất cả**, **Chưa đọc**, **Tiến độ** và **Quyết định**. [Nút chuông](../../frontend/src/components/notification/NotificationBell.tsx) hiển thị `99+` khi vượt 99. Bộ đếm có thể lớn hơn số dòng trong hộp mở.
- Khi bấm một dòng, giao diện mở chi tiết bằng dữ liệu đã có và chỉ gọi PATCH nếu dòng chưa đọc. Hook cập nhật trước bản sao trong cache, loại dòng khỏi danh sách chưa đọc và giảm bộ đếm nếu cần. Nếu lỗi, hook khôi phục cache cũ. Sau khi hoàn tất, bộ đếm được tải lại.
- Khi bấm **Đã đọc tất cả**, giao diện tạm đặt bộ đếm về 0 rồi làm mới cả danh sách và bộ đếm. Nếu vẫn còn dòng sau giới hạn 1.000, số chưa đọc có thể tăng lại sau khi đồng bộ.

[Hộp thoại chi tiết](../../frontend/src/components/notification/NotificationDetailDialog.tsx) hiển thị các trường của `duLieu`, bỏ qua khóa bắt đầu bằng `_` và ẩn `yeuCauId` riêng cho thông báo quên mật khẩu. Dữ liệu gốc vẫn có trong phản hồi HTTP. Việc ẩn trường trên giao diện không thay thế kiểm soát dữ liệu tại nơi phát sự kiện.

### Điều hướng khi mở trang liên quan

`handleOpenNotificationTarget` xét các nhánh theo thứ tự. Bấm vào dòng thông báo để xem chi tiết và bấm nút mở trang nghiệp vụ là hai thao tác riêng.

| Điều kiện | Đích hiện tại |
|---|---|
| `YEU_CAU_QUEN_MAT_KHAU` | Đọc `session.user.role`. Admin tới `/admin/password-requests`, trường hợp còn lại tới `/academic/password-requests`. |
| Giao diện NCS | `/student/progress` |
| Giao diện GVHD | `/supervisor/dashboard` |
| Các nhánh còn lại, nhóm `QUYET_DINH` hoặc `NHAC_HAN` | `/academic/decisions` hoặc `/academic/calendar` |
| Loại bắt đầu bằng `DE_NGHI_DOI_DE_TAI` hoặc `DE_NGHI_DIEU_CHINH` | `/academic/topic-changes` |
| Nhóm `TIEN_DO` còn lại | `/academic/evidence` |
| Mặc định | `/academic` |

`useDetectedRole` chỉ phân biệt `student`, `supervisor` và `academic`. Khi bổ sung đích riêng cho admin, kiểm tra vai trò trong session như nhánh quên mật khẩu. Khi mở sai trang, kiểm tra thứ tự điều kiện trước khi sửa mẫu hoặc dữ liệu người nhận.
