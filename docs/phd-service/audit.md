[← Tổng quan phd-service](phd.md)

# Nhật ký kiểm toán (`audit`)

Tra cứu ai đã thay đổi dữ liệu nào, lúc nào và thay đổi ra sao. Khi cần truy vết một hồ sơ, bắt đầu bằng `ncsId`, sau đó thu hẹp theo thao tác hoặc đối tượng.

[Gateway](../../backend/apps/api-gateway/src/audit/audit.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/audit.dto.ts) · [Controller TCP](../../backend/apps/phd-service/src/audit/audit.controller.ts) · [Service](../../backend/apps/phd-service/src/audit/audit.service.ts)

## Tra cứu API

Các đường dẫn dùng tiền tố `/api/v1`. Cột quyền ghi điều kiện tại gateway ngoài xác thực chung.

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Đầu vào ngoài tham số đường dẫn |
|---|---|---|---|
| `GET /audit-logs` | `audit.read` | `phd.audit.list` | Query `ListAuditQueryDto` |
| `GET /audit-logs/:id` | `audit.read` | `phd.audit.get` | — |

Gateway cũng nhận `GET /audits` và `GET /audits/:id` với cùng quyền, bộ lọc và kết quả.

## Cách lần theo một thay đổi

Giả sử quản trị viên cần biết ai đã duyệt mốc và quyết định nào được dùng. Đặt `API` và `TOKEN` theo [hướng dẫn chạy](phd.md), dùng tài khoản có quyền `audit.read`. Gán UUID hồ sơ thử nghiệm cho `NCS_ID`. Lấy `LOG_ID` từ `data[i].id` của truy vấn đầu.

```bash
curl -fsS -H "Authorization: Bearer $TOKEN" \
  "$API/audit-logs?ncsId=$NCS_ID&action=MILESTONE_APPROVE&page=1&limit=20"
curl -fsS -H "Authorization: Bearer $TOKEN" "$API/audit-logs/$LOG_ID"
```

Trong bản ghi `MILESTONE_APPROVE`, `entityType` là `TienTrinhNcs`, `entityId` là ID tiến trình. Mở `newValue` để lấy `thuTu`, `lanNop`, `minhChungId`, `quyetDinhId` và `diemTrungBinh`. Dùng `GET /decisions/:id` với ID quyết định để đối chiếu số văn bản. Người tra cứu cần thêm quyền đọc quyết định.

### Tìm kiếm và kết quả trả về

- `getListAudit` sắp xếp `createdAt` giảm dần. `action` và `entityType` tìm theo chuỗi con. `actorId`, `entityId` và `ncsId` so khớp chính xác. Có thể lọc khoảng thời gian bằng `fromDate` và `toDate`. Nếu `toDate` chỉ gồm ngày, mã đặt giờ kết thúc là 23:59:59.999 theo múi giờ tiến trình.
- `search` được ưu tiên trước `keyword`. Từ khóa khớp hành động, loại, ID đối tượng, ID người thực hiện hoặc tối đa 50 hồ sơ tìm theo MSHV/họ tên NCS. Khi cần truy vết đầy đủ một người, dùng `ncsId`.
- `enrichLogs` gom ID duy nhất, tra NCS tại PhD và gọi `auth.find-users-by-ids` cho người thao tác. Nếu RPC tra người thực hiện thất bại, service ghi cảnh báo và vẫn trả nhật ký với `actor: null`. `ncs` cũng có thể rỗng. `actor` và `ncs` phản ánh hồ sơ tra được tại thời điểm đọc.
- Chi tiết trả một đối tượng `AuditLogItemDto`. Không tìm thấy ID nhật ký trả 404. Danh sách hỗ trợ phân trang tùy chọn.

## Nơi ghi và cách mở rộng

Các service nghiệp vụ ghi trực tiếp vào `AuditLog`. Module audit cung cấp truy vấn đọc. Do vậy, khi thêm thao tác ghi, hãy tìm giao dịch của nghiệp vụ đó. Ví dụ [giao đề tài](../../backend/apps/phd-service/src/thesis/thesis.service.ts) ghi `THESIS_ASSIGN` cùng giao dịch với `DeTai`. [Nhập GVHD](supervisor.md) ghi một dòng `GVHD_IMPORT` cho cả lô, với `entityId` bằng `import`.

1. Chọn tên `action` ổn định, lưu `actorId` từ phiên, `entityType`, `entityId` và `ncsId` khi liên quan. Ghi các trường thay đổi vào `oldValue` và `newValue`, tránh ghi token, mật khẩu hoặc nội dung tệp.
2. Đặt lệnh ghi nhật ký trong cùng giao dịch với thay đổi chính khi cần bảo đảm tính nhất quán. Không mặc định mọi thao tác hiện hữu đều có nhật ký. Ví dụ nhánh từ chối của `ChangeRequestService.tuChoi` cập nhật đơn rồi mới ghi log riêng.
3. Giữ tương thích dữ liệu cũ. [Vô hiệu hóa quyết định](decision.md) đọc `oldValue` của `TAO_QUYET_DINH` để khôi phục hồ sơ. Thay đổi tên trường hoặc xóa log có thể làm mất khả năng hoàn tác.

## Kiểm tra hồi quy

- So sánh truy vấn có và không có `page/limit`. Kiểm tra cùng bản ghi xuất hiện qua cả hai tên đường dẫn.
- Giả lập lỗi riêng của RPC tra người thao tác sau khi qua kiểm tra quyền. Kết quả phải giữ `actorId` và dữ liệu thay đổi.
- Kiểm tra tài khoản thiếu `audit.read` bị chặn. Đối chiếu [test service](../../backend/apps/phd-service/src/audit/audit.spec.ts) và [test gateway](../../backend/apps/api-gateway/src/audit/audit.controller.spec.ts).
