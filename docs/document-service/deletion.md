[← Tổng quan document-service](document.md)

# Xóa mềm và kiểm tra liên kết

[API xóa](../../backend/apps/api-gateway/src/document/document.controller.ts) · [Hàm xoá](../../backend/apps/document-service/src/document-service.service.ts) · [Kiểm tra tại PhD](../../backend/apps/phd-service/src/phd-service.controller.ts) · [Khóa liên kết](../../backend/apps/phd-service/src/helpers/document-link.ts)

`DELETE /api/v1/documents/:id` dành cho giáo vụ hoặc quản trị viên có quyền `document.delete`. Khi thành công, dịch vụ chuyển bản ghi sang `DELETED`, ghi `deletedAt` và giữ nguyên PDF trong SeaweedFS. Tệp không còn xuất hiện trong danh sách, API chi tiết và các đường dẫn tải xuống trả 404.

## 1. Tệp nào đang được sử dụng?

Trước khi xóa, document-service gọi `phd.document.prepare-delete` với `{ documentId, documentType }`. PhD dùng ID tài liệu để kiểm tra sáu vị trí trong [schema nghiệp vụ](../../backend/apps/phd-service/prisma/schema.prisma).

| Tham chiếu | Trường hợp vẫn chặn xóa |
|---|---|
| `MinhChungMoc.fileId` | Có lần nộp sử dụng tệp, kể cả lần bị từ chối. |
| `PhieuNhanXet.fileId` | Phiếu vẫn giữ ID tệp, kể cả phiếu đã xóa mềm. |
| `QuyetDinh.fileId` | Có quyết định sử dụng tệp, kể cả quyết định đã vô hiệu hóa. |
| `DeNghiDieuChinh.fileId` | Với `DON_TU`, chỉ bỏ qua đơn `DA_HUY`. Đơn `TU_CHOI` vẫn chặn xóa. Với loại tệp khác, kiểm tra cả đơn đã hủy. |
| `XetTotNghiep.ngoaiNguDocumentId` | Hồ sơ xét còn tham chiếu minh chứng ngoại ngữ. |
| `XetTotNghiep.congNoDocumentId` | Hồ sơ xét còn tham chiếu minh chứng công nợ. |

Nếu còn liên kết, PhD trả mảng tên các nơi sử dụng. Document-service trả 409 kèm danh sách đó trong `message`. Ví dụ một phiếu đã được xóa khỏi danh sách chấm điểm vẫn có thể giữ tệp để phục vụ lịch sử. Khi điều tra, cần tra cả dòng có `deletedAt`.

## 2. Thứ tự xử lý khi xóa

![alt text](image-2.png)

Phản hồi thành công có dạng sau.

```json
{
  "id": "33333333-3333-4333-8333-333333333333",
  "status": "DELETED"
}
```

Nếu gọi lại sau khi đã xóa, service không tìm được tài liệu `ACTIVE` và trả 404. Mọi loại tệp, kể cả biểu mẫu và quy định công khai, đều qua bước kiểm tra PhD.

## 3. Vì sao cần khóa cả khi gắn tệp?

Giả sử giáo vụ đang xóa một PDF đúng lúc NCS gửi hồ sơ sử dụng PDF đó. Chỉ đọc `document.get` trước khi nộp chưa bảo đảm tệp vẫn khả dụng khi lưu hồ sơ. PhD dùng bảng `document_link_guard` để hai giao dịch cùng kiểm tra trên một dòng theo `documentId`.

- `lockDocument` thực hiện `INSERT ... ON DUPLICATE KEY UPDATE` để giữ khóa dòng tới khi giao dịch kết thúc.
- Nếu **gắn trước**, `guardDocumentAttachment` kiểm tra cờ `deleting` và nghiệp vụ ghi liên kết trong cùng giao dịch. Khi giao dịch xóa lấy được khóa, liên kết đã lưu sẽ khiến thao tác xóa bị chặn.
- Nếu **xóa trước** và tệp chưa được sử dụng, PhD đặt `deleting=true` trước khi trả mảng rỗng. Thao tác gắn tiếp theo nhận 409 với thông báo yêu cầu chọn tệp khác.

`prepare-delete` **có thể ghi dữ liệu**. Không gọi lệnh này chỉ để xem thử tệp đang được dùng ở đâu. Nếu không có liên kết, lệnh sẽ giữ chỗ cho thao tác xóa và chặn các lượt gắn tiếp theo.

## 4. Xử lý lỗi giữa hai dịch vụ

PhD và document-service dùng hai cơ sở dữ liệu riêng. Nếu PhD đã xác nhận xóa nhưng document-service gặp lỗi khi cập nhật bảng `documents`, có thể tồn tại đồng thời `Document.status = ACTIVE` và `DocumentLinkGuard.deleting = true`.

1. Đối chiếu cùng UUID ở hai bảng và kiểm tra nhật ký xử lý của hai dịch vụ. Trường hợp timeout cần kiểm tra trạng thái thực tế trước khi thử lại.
2. Nếu yêu cầu xóa vẫn hợp lệ, kiểm tra các tham chiếu và thử lại qua API xóa khi dịch vụ hoạt động bình thường. Cờ được giữ để ngăn liên kết mới trong thời gian này.
3. Nếu cần giữ tài liệu, xác minh không còn thao tác xóa đang chạy và chuyển cho người phụ trách dữ liệu đối chiếu. Không tự sửa cờ hoặc xóa đối tượng trong kho để xử lý lỗi 409.

Phân biệt ba tình huống khi kiểm kê dữ liệu.

| Hiện trạng | Cách hiểu |
|---|---|
| Có đối tượng, bản ghi `DELETED` | Hành vi bình thường của xóa mềm. |
| Có đối tượng, thiếu bản ghi `Document` | Có thể do ghi metadata và bước dọn sau lỗi đều thất bại. Kiểm tra thêm log và bản sao lưu. |
| Có bản ghi `ACTIVE`, chưa có tham chiếu PhD | Có thể đang chờ nộp hồ sơ, hoặc là một tài liệu công khai độc lập. Không đủ căn cứ để tự động xóa. |

## 5. Kiểm tra khi mở rộng nghiệp vụ

Khi thêm một trường tham chiếu tệp trong PhD, cập nhật cả nhánh gắn và nhánh xóa.

1. Kiểm tra quyền và `documentType` qua `document.get`. Trong giao dịch lưu nghiệp vụ, gọi `guardDocumentAttachment(tx, fileId)` trước khi ghi tham chiếu. Xem ví dụ trong [tiến trình](../../backend/apps/phd-service/src/progress/progress.service.ts) và [xét tốt nghiệp](../../backend/apps/phd-service/src/graduation-assessment/graduation-assessment.service.ts).
2. Thêm truy vấn đếm và tên hiển thị tương ứng trong `prepareDocumentDeletion`. Hai mảng được ghép theo vị trí, vì vậy cần giữ thứ tự trùng khớp. Xác định rõ trạng thái lịch sử nào còn giữ tệp.
3. Mở rộng [test liên kết](../../backend/apps/phd-service/src/document-deletion.spec.ts) cho trường mới. Kiểm tra tệp chưa liên kết, còn liên kết, đơn hủy, phiếu xóa mềm và hai thứ tự gắn/xóa đồng thời.
4. Kiểm thử khi PhD không phản hồi. API xóa phải trả 503 và không chuyển bản ghi tài liệu sang `DELETED`. Sau khi xóa thành công, kiểm tra cả danh sách quản lý, danh mục công khai nếu có và đường dẫn tải cũ.
