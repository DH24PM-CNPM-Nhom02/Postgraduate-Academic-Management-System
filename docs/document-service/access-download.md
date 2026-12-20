[← Tổng quan document-service](document.md)

# Tra cứu, phân quyền và tải xuống PDF

[Gateway](../../backend/apps/api-gateway/src/document/document.controller.ts) · [Xử lý tài liệu](../../backend/apps/document-service/src/document-service.service.ts) · [Xác minh liên kết tại PhD](../../backend/apps/phd-service/src/phd-service.controller.ts) · [Client giao diện](../../frontend/src/services/document.ts)

## 1. Chọn đúng API theo nhu cầu

| Nhu cầu | API dưới `/api/v1` | Cách xử lý |
|---|---|---|
| Giáo vụ hoặc quản trị viên quản lý tài liệu | `GET /documents` | `list` yêu cầu `laNhanVien=true` rồi lấy tất cả tệp `ACTIVE`. |
| Khách xem quy định hoặc biểu mẫu | `GET /documents/regulations`, `GET /documents/forms` | Gateway ấn định loại. `listPublic` chỉ nhận các loại trong `PUBLIC_DOCUMENT_TYPES`. |
| Khách mở một PDF công khai | `GET /documents/public/:id/download` | `downloadPublic` truy vấn cùng lúc ID, trạng thái `ACTIVE` và loại công khai. Tệp riêng tư, đã xóa hoặc không tồn tại đều trả 404. |
| Người đăng nhập xem thông tin một tệp | `GET /documents/:id` | `layThongTin` kiểm tra trạng thái và quyền rồi trả JSON. |
| Người đăng nhập mở hoặc tải PDF | `GET /documents/:id/download` | `taiVe` kiểm tra như trên rồi gọi `readPdf`. |

Ba API danh sách trả **mảng** các phần tử gồm `id`, `originalName`, `documentType`, `createdAt` và `size`. `listActive` xếp theo `createdAt` giảm dần, sau đó `id` giảm dần. Hiện gateway không nhận tham số phân trang hay tìm kiếm cho các route này. Danh sách không có tài liệu trả `[]`.

Chi tiết bổ sung `ncsId`, `refType`, `refId`, `mimeType`, `checksum` và `status`. Phản hồi có cùng cấu trúc với kết quả [tải lên](upload-storage.md). Một người có thể xem tài liệu được phép qua ID dù không được truy cập danh sách quản lý.

## 2. Gateway xác định người gọi như thế nào?

Với API có xác thực, gateway kiểm tra JWT và quyền của route. Hàm `DocumentsController.layNguoiDung` tạo `NguoiDungTaiLieu` theo thứ tự dưới đây. Trường `id` trong đối tượng này luôn là ID tài khoản đăng nhập.

| Nhánh | Dữ liệu gửi cho document-service | Khi tra cứu thất bại |
|---|---|---|
| `ADMIN` hoặc `GIAO_VU` | `{ id, laNhanVien: true }` | Không cần tra hồ sơ PhD ở bước này. |
| `GVHD` | `{ id, laNhanVien: false, isGvhd: true, dsNcsGvhd }` | Nếu `phd.gvhd.accessible-ncs-ids` lỗi, gateway dùng danh sách rỗng. Yêu cầu phụ thuộc vào danh sách này có thể trả 403. |
| Các tài khoản còn lại | `{ id, laNhanVien: false, ncsId }` từ `phd.ncs.get` theo `userId` | 404 được hiểu là chưa có hồ sơ, các lỗi khác được chuyển tiếp. |

[`getAccessibleNcsIdsForGvhd`](../../backend/apps/phd-service/src/supervisor/supervisor.service.ts) gom các NCS có phân công hiệu lực, đơn có GVHD trong danh sách xác nhận, đơn do GVHD gửi hoặc đơn đề xuất chính GVHD đó làm người thay thế. Các truy vấn theo đơn hiện không lọc trạng thái đơn. Khi rà soát quyền, hãy phân biệt tập ID này với danh sách [NCS đang được hướng dẫn](../phd-service/supervisor.md).

## 3. Quyền trên từng tài liệu

`layThongTin` và `taiVe` cùng trả 404 nếu thiếu bản ghi hoặc trạng thái khác `ACTIVE`. Sau đó `kiemTraQuyenDoc` xét lần lượt các điều kiện dưới đây và dừng tại điều kiện đầu tiên cho phép đọc.

| Thứ tự | Điều kiện cho phép |
|---:|---|
| 1 | Người gọi là nhân viên. |
| 2 | Tài khoản là người tải lên, `ownerId` bằng ID tài khoản. |
| 3 | Người gọi có hồ sơ NCS và `ncsId` trên tệp khớp hồ sơ đó. |
| 4 | Tệp thuộc `QUY_DINH` hoặc `BIEU_MAU`. |
| 5 | Người gọi là GVHD, `ncsId` của tệp nằm trong `dsNcsGvhd` và loại tệp là `MINH_CHUNG_MOC`, `DON_TU` hoặc `QUYET_DINH`. |
| 6 | GVHD đọc `PHIEU_NHAN_XET` và PhD xác nhận có phân công hiệu lực với NCS của phiếu. |
| 7 | NCS đọc `QUYET_DINH` và PhD xác nhận văn bản có liên kết nghiệp vụ với NCS này. |

Nếu không điều kiện nào thỏa, trả 403. Ở bước 6 hoặc 7, nếu không thể gọi PhD để xác minh, trả 503 và dừng trước khi đọc nội dung từ kho tệp. Đường dẫn tải công khai dùng điều kiện riêng ở mục 1, không cấp quyền dựa vào người tải lên.

### Hai trường hợp cần đối chiếu hồ sơ PhD

**GVHD mở phiếu nhận xét.** Lệnh `phd.document.is-supervised-review` nhận `{ documentId, userId }`. PhD tìm `PhieuNhanXet.fileId` khớp, `deletedAt: null`, lần theo minh chứng → tiến trình → NCS → phân công `DANG_HIEU_LUC` → tài khoản GVHD. Nếu giáo vụ là người tải lên, chỉ có `ncsId` của tệp trong danh sách GVHD chưa đủ để mở phiếu.

**NCS mở quyết định do giáo vụ tải trước khi gắn hồ sơ.** Lệnh `phd.document.is-ncs-decision` nhận `{ documentId, ncsId }`. PhD tìm `QuyetDinh.fileId` khớp và ít nhất một trong các liên kết sau.

- Đề tài hoặc phân công của NCS. Hai nhánh này không lọc trạng thái hiện hành của đề tài hoặc phân công (nên cải thiện chỗ này).
- Đề nghị điều chỉnh của NCS ở `DA_DUYET`.
- Quyết định `CONG_NHAN_TOT_NGHIEP` gắn kết quả `DA_DUYET` của NCS đã `DA_TOT_NGHIEP`.

Do đó, quyết định có `Document.ncsId = null` vẫn có thể đọc được. Ngược lại, khi NCS đã khớp `Document.ncsId` ở bước 3, service không gọi bước 7. Khi xử lý sai lệch quyền, cần xác định nhánh nào đã cho phép truy cập.

## 4. Đường đi của nội dung PDF

`readPdf` lấy `objectKey` từ cơ sở dữ liệu, gọi [`FileStorageService.download`](../../backend/apps/document-service/storage/file-storage.service.ts) rồi trả `{ originalName, mimeType, noiDungBase64 }` qua TCP. Gateway giải mã thành `StreamableFile`, đặt `Content-Type: application/pdf` và `Content-Disposition` dạng `inline` với tên tệp mã hóa UTF-8. Client HTTP nhận PDF nhị phân.

- Với tệp cần đăng nhập, dùng `DocumentService.downloadBlob` hoặc `createPreviewUrl`. Khi đóng trình xem hoặc đổi tệp, gọi `URL.revokeObjectURL` để giải phóng URL tạm. Xem [DocumentViewButton](../../frontend/src/components/student/progress/document-view-button.tsx).
- Với tệp công khai, dùng `listPublic` và `downloadPublicBlob` qua `publicApiClient`. [PublicDocumentCatalog](../../frontend/src/components/shared/PublicDocumentCatalog.tsx) lọc theo tên ở trình duyệt, có chuẩn hóa dấu tiếng Việt.
- [Các hook TanStack Query](../../frontend/src/hooks/api/use-documents.ts) giữ dữ liệu chi tiết ở trạng thái mới trong 30 phút. Sau khi tải lên, hook đánh dấu danh sách quản lý và danh mục công khai tương ứng cần tải lại. Sau khi xóa, hook loại chi tiết khỏi bộ nhớ đệm và làm mới cả hai nhóm danh sách.

## 5. Kiểm tra bằng curl

Đặt `API` là URL gateway kết thúc bằng `/api/v1`. Dùng `PUBLIC_ID` lấy từ danh sách biểu mẫu, `DOC_ID` là ID tệp riêng tư đã biết và `TOKEN` là access token của người được phép đọc. Chỉ sử dụng dữ liệu kiểm thử.

```bash
curl -fsS "$API/documents/forms"
curl -fsS "$API/documents/public/$PUBLIC_ID/download" -o bieu-mau-thu.pdf
curl -fsS -H "Authorization: Bearer $TOKEN" "$API/documents/$DOC_ID"
curl -fsS -H "Authorization: Bearer $TOKEN" \
  "$API/documents/$DOC_ID/download" -o tai-lieu-thu.pdf
sha256sum tai-lieu-thu.pdf
```

So kết quả `sha256sum` với `checksum` của API chi tiết. Để kiểm tra giới hạn truy cập, thử mở ID riêng tư qua đường dẫn công khai, kỳ vọng 404. Thử lại đường dẫn có xác thực với một NCS không liên quan, kỳ vọng 403.

### Khi đọc được thông tin nhưng không mở được PDF

Nếu cùng tài khoản đọc chi tiết thành công nhưng tải nội dung trả 404 với thông báo “File không còn trên máy chủ”, hãy kiểm tra `objectKey`, bucket thực tế, kết nối và quyền đọc kho. `readPdf` hiện gộp mọi lỗi tải từ kho thành cùng một lỗi 404. Chỉ dựa vào mã này chưa thể kết luận đối tượng đã bị xóa.
