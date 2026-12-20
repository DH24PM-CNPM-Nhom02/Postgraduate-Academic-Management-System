[← Tổng quan notification-service](notification.md)

# Tạo thông báo và chống gửi trùng

[Client của PhD](../../backend/apps/phd-service/src/notification/notification.client.ts) · [Nơi phát từ Auth](../../backend/apps/auth-service/src/auth-service.service.ts) · [Controller nhận sự kiện](../../backend/apps/notification-service/src/notification-service.controller.ts) · [NotificationService.create](../../backend/apps/notification-service/src/notification-service.service.ts)

## 1. Hợp đồng sự kiện

Tên sự kiện là `notification.create`. Bên gửi chọn người nhận và mã mẫu. [`MAU_THONG_BAO`](../../backend/apps/notification-service/src/notification.templates.ts) quyết định nhóm và câu chữ. Một sự kiện có thể tạo nhiều dòng, mỗi dòng thuộc một tài khoản.

| Trường | Kiểu | Quy ước |
|---|---|---|
| `userIds` | `string[]` | ID tài khoản `User.id` bên Auth. Với NCS và GVHD, lấy `userId` trên hồ sơ. |
| `loai` | `string` | Khóa trong [danh mục mẫu](templates.md), tối đa 50 ký tự theo schema. |
| `duLieu` | `Record<string, unknown>`, tùy chọn | Dữ liệu để tạo nội dung và tính hạn. Mặc định là đối tượng rỗng. |
| `khoaTrung` | `string`, tùy chọn | Mã ổn định cho một lần phát sinh nghiệp vụ. Service tự nối ID người nhận. |

Ví dụ sự kiện khi NCS nộp minh chứng mốc 2 lần đầu. Hai UUID trong `userIds` minh họa một GVHD và một giáo vụ. UUID trong khóa là ID tiến trình.

```json
{
  "userIds": [
    "11111111-1111-4111-8111-111111111111",
    "22222222-2222-4222-8222-222222222222"
  ],
  "loai": "NCS_NOP_MINH_CHUNG",
  "duLieu": {
    "thuTu": 2,
    "tenNcs": "Nghiên cứu sinh thử nghiệm",
    "mshv": "NCS-TEST-01"
  },
  "khoaTrung": "NOP_MINH_CHUNG:33333333-3333-4333-8333-333333333333:1"
}
```

Nếu cả hai khóa đều mới, kết quả là hai dòng `TIEN_DO` cùng nội dung. Khi một người đọc, chỉ dòng thuộc người đó thay đổi. Nếu cần câu chữ khác nhau giữa NCS và GVHD, phát hai sự kiện với hai mẫu tương ứng.

## 2. Lần theo một sự kiện từ PhD

![alt text](image-1.png)

1. [`ProgressService.nopMinhChung`](../../backend/apps/phd-service/src/progress/progress.service.ts) lưu lần nộp, lấy `userId` của GVHD đang được phân công và gọi `auth.get-users-by-role` để lấy giáo vụ. Nếu tra giáo vụ lỗi, hàm ghi cảnh báo và vẫn có thể gửi cho GVHD đã tìm được.
2. `NotificationClient.gui` bỏ qua danh sách rỗng. Với danh sách có người nhận, client gọi `emit(...).subscribe(...)`, ghi cảnh báo khi lỗi và không ném lỗi về luồng chính. Auth phát trực tiếp qua `notifClient.emit` trong các nghiệp vụ mật khẩu.
3. `NotificationController.create` nhận sự kiện, gọi `NotificationService.create` và ghi lỗi nếu xử lý thất bại. Hàm service trả `{ soLuong }` cho bên gọi nội bộ. Controller nhận sự kiện không phản hồi số này về PhD hay Auth.
4. Nếu không tìm thấy mẫu, service ghi cảnh báo và trả số lượng 0. Hàm loại giá trị không phải chuỗi, chuỗi có độ dài bằng 0 và ID trùng trong cùng mảng. Nó không tra lại bảng tài khoản. Bên gửi chịu trách nhiệm chọn ID hợp lệ và đúng phạm vi người nhận.
5. Service tính `hetHanAt`, cắt tiêu đề còn tối đa 200 ký tự, tạo nội dung và ghi qua `createMany`. Các dòng trong cùng lần gọi dùng chung thời điểm tạo.

**Khi bổ sung luồng mới**, phát sự kiện sau khi giao dịch nghiệp vụ đã hoàn tất để tránh thông báo về thay đổi chưa được lưu. Khi rà soát mã cũ, chú ý [`ThesisService.deactivate`](../../backend/apps/phd-service/src/thesis/thesis.service.ts) hiện gọi gửi ngay trong giao dịch hủy đề tài.

## 3. Cách xác định thông báo trùng

Khóa lưu trong cơ sở dữ liệu được tính bằng `(khoaTrung + ":" + userId).slice(0, 191)` nếu bên gửi cung cấp khóa có giá trị. Cột này có ràng buộc duy nhất. `skipDuplicates: true` bỏ qua dòng trùng và giữ nguyên nội dung, trạng thái đọc của bản ghi cũ.

| Tình huống | Kết quả mong đợi |
|---|---|
| Một sự kiện gửi cho A, A, B | Tối đa hai dòng, do loại ID lặp trong cùng sự kiện. |
| Gửi lại cùng khóa cho A, B khi hai dòng cũ còn trong DB | Không tạo thêm dòng. |
| Gửi lại cùng khóa cho A, B, C | Chỉ thêm dòng cho C nếu A, B đã có. |
| NCS nộp lại minh chứng sau khi bị từ chối | `lanNop` thay đổi nên phát sinh khóa mới cho cùng tiến trình. |
| Không truyền khóa hoặc truyền chuỗi rỗng | Lưu `null`. Các lần phát riêng biệt có thể tạo nhiều dòng giống nhau. |
| Bản ghi cũ đã hết hạn nhưng cron chưa xóa | Khóa vẫn tồn tại và có thể chặn lần phát lại, dù người dùng không còn nhìn thấy dòng cũ. |

Giữ khóa ngắn và đưa tên nghiệp vụ vào đầu khóa. Với UUID 36 ký tự, phần khóa gốc dài tối đa 154 ký tự sẽ còn đủ chỗ cho dấu phân cách và toàn bộ UUID. Nếu khóa dài hơn, phần ID người nhận có thể bị cắt, dẫn đến bỏ sót người nhận khi các khóa trùng nhau.

Một số sự kiện như gửi đơn cần GVHD xác nhận hoặc cảnh báo tài khoản không truyền `khoaTrung`. Khi điều tra trùng, kiểm tra payload tại đúng nơi phát. Đừng mặc định tất cả mẫu đều chống trùng giữa các lần gửi.

## 4. Dữ liệu cần đối chiếu

[Schema Prisma](../../backend/apps/notification-service/prisma/schema.prisma) có model `Notification` với hai chỉ mục phục vụ truy vấn theo người dùng và dọn dữ liệu theo hạn.

| Trường | Ý nghĩa khi bảo trì |
|---|---|
| `id`, `userId` | ID thông báo và ID tài khoản nhận. `userId` là liên kết logic sang Auth. |
| `nhom`, `loai` | Nhóm dùng để lọc và tính thời hạn. Loại chọn mẫu nội dung cụ thể. |
| `tieuDe`, `noiDung`, `duLieu` | Câu chữ đã tạo và dữ liệu gốc dạng JSON. Đổi mẫu chỉ tác động tới thông báo tạo sau đó. |
| `daDoc`, `readAt` | Mặc định chưa đọc, thời điểm đọc ban đầu rỗng. |
| `createdAt`, `hetHanAt` | Thời điểm tạo và thời điểm ngừng hiển thị. Xem [quy tắc tính hạn](retention.md). |
| `khoaTrung` | Khóa duy nhất sau khi ghép với người nhận, có thể rỗng. |

Để tra tại MariaDB, có thể dùng truy vấn chỉ đọc dưới đây với tham số `?` là ID tài khoản cần đối chiếu. Câu lệnh chỉ lấy các trường phục vụ chẩn đoán, tránh sao chép nội dung cá nhân vào log.

```sql
SELECT id, user_id, nhom, loai, da_doc, created_at, read_at, het_han_at, khoa_trung
FROM notification
WHERE user_id = ?
ORDER BY created_at DESC
LIMIT 30;
```

Nếu không có dòng, kiểm tra tài khoản, mẫu, kết nối và log sự kiện. Nếu đã có dòng, kiểm tra [bộ lọc hộp thư](inbox.md) và thời hạn trước khi thử gửi lại.
