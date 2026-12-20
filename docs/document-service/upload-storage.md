[← Tổng quan document-service](document.md)

# Tải lên và lưu trữ PDF

[Gateway](../../backend/apps/api-gateway/src/document/document.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/document.dto.ts) · [Controller TCP](../../backend/apps/document-service/src/document-service.controller.ts) · [Hàm upload](../../backend/apps/document-service/src/document-service.service.ts) · [Kho tệp (AWS S3 API)](../../backend/apps/document-service/storage/file-storage.service.ts)

## 1. Chọn loại tệp và hồ sơ đích

`POST /api/v1/documents/upload` nhận một tệp qua `multipart/form-data`. Trong Postman, chọn **Body → form-data**, đặt `file` ở kiểu **File**, các trường còn lại ở kiểu **Text**. Gateway yêu cầu quyền `document.upload` và tự xác định người gọi từ phiên đăng nhập.

| Trường | Yêu cầu |
|---|---|
| `file` | Bắt buộc, PDF không rỗng, tên kết thúc bằng `.pdf`, MIME `application/pdf`, tối đa 15 MB (15.728.640 byte). |
| `documentType` | Bắt buộc, chọn đúng một loại trong bảng dưới. Loại này quyết định phạm vi truy cập và nghiệp vụ có thể sử dụng tệp. |
| `ncsId` | UUID hồ sơ NCS. Tùy người gọi và loại tài liệu. Không dùng MSHV hay ID tài khoản. |
| `refType`, `refId` | Tùy chọn, lần lượt tối đa 50 và 100 ký tự. Hai trường giúp mô tả đối tượng liên quan. Việc gắn hồ sơ thực tế vẫn do API nghiệp vụ thực hiện. |

Nhân viên gồm giáo vụ và quản trị viên. Trong bảng, “bắt buộc” ở cột cuối áp dụng cho **nhân viên** khi tải tệp.

| `documentType` | Dùng cho | Ai được tải lên | `ncsId` với nhân viên |
|---|---|---|---|
| `MINH_CHUNG_MOC` | [Nộp minh chứng tiến trình](../phd-service/progress.md) | NCS, nhân viên | Bắt buộc |
| `DON_TU` | [Đề nghị điều chỉnh](../phd-service/change-request.md) | NCS, GVHD, nhân viên | Tùy chọn |
| `QUYET_DINH` | [Quyết định](../phd-service/decision.md) | Nhân viên | Tùy chọn |
| `PHIEU_NHAN_XET` | [Phiếu chấm một lần nộp](../phd-service/progress.md) | Nhân viên | Tùy chọn |
| `MINH_CHUNG_NGOAI_NGU` | [Xác nhận chuẩn ngoại ngữ](../phd-service/graduation-assessment.md) | Nhân viên | Bắt buộc |
| `MINH_CHUNG_CONG_NO` | [Xác nhận nghĩa vụ tài chính](../phd-service/graduation-assessment.md) | Nhân viên | Bắt buộc |
| `QUY_DINH` | Danh mục quy định công khai | Nhân viên | Tùy chọn |
| `BIEU_MAU` | Danh mục biểu mẫu công khai | Nhân viên | Tùy chọn |
| `KHAC` | Tệp khác, ngoài hai danh mục công khai | Nhân viên | Tùy chọn |

- **NCS** có thể bỏ `ncsId`. Service dùng hồ sơ gắn với tài khoản đăng nhập. Gửi ID người khác không làm thay đổi hồ sơ đích.
- **GVHD** chỉ được tải `DON_TU`, phải gửi `ncsId` của người được chọn. Thiếu ID trả 400, ngoài phạm vi cho phép trả 403. Xem [cách xác định phạm vi](access-download.md).
- **Nhân viên** cần chọn đúng hồ sơ trước khi tải tài liệu cá nhân. Gateway kiểm tra định dạng UUID, còn nhánh upload nhân viên dùng trực tiếp `ncsId` được truyền vào. Việc gắn nhầm có thể làm NCS khác đọc được tệp.
- **Tài liệu công khai** xuất hiện trong danh mục ngay khi có trạng thái `ACTIVE`. Không tải quyết định cá nhân hay minh chứng dưới loại `QUY_DINH` hoặc `BIEU_MAU`. Gắn thêm `ncsId` không thu hẹp quyền đọc công khai.

## 2. Ví dụ GVHD gửi đơn thay NCS

Giả sử `API` là URL gateway kết thúc bằng `/api/v1`, `TOKEN_GVHD` là access token của GVHD, `NCS_ID` là ID hồ sơ được phân công và `don-thu.pdf` là tệp thử nghiệm. Trước khi tải, kiểm tra điều kiện tạo đơn để giảm trường hợp tệp đã lưu nhưng hồ sơ bị từ chối.

```bash
curl -sS -H "Authorization: Bearer $TOKEN_GVHD" \
  -F "file=@don-thu.pdf;type=application/pdf" \
  -F "documentType=DON_TU" \
  -F "ncsId=$NCS_ID" \
  "$API/documents/upload"
```

Ví dụ phản hồi 201 đã rút gọn.

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "documentType": "DON_TU",
  "ncsId": "22222222-2222-4222-8222-222222222222",
  "originalName": "don-thu.pdf",
  "mimeType": "application/pdf",
  "size": 184320,
  "status": "ACTIVE"
}
```

Tiếp theo, gửi `POST /api/v1/change-request`. Ví dụ sau dùng cùng `ncsId` và chép `id` vừa nhận vào `fileId`.

```json
{
  "loai": "DOI_DE_TAI",
  "ncsId": "22222222-2222-4222-8222-222222222222",
  "tenDeTaiMoi": "Đánh giá khả năng chịu hạn của các giống lúa",
  "lyDo": "Điều chỉnh phạm vi khảo sát theo dữ liệu thực tế",
  "fileId": "11111111-1111-4111-8111-111111111111"
}
```

Thay các giá trị minh họa bằng dữ liệu thử nghiệm. Nếu bước tạo đơn thất bại, giữ ID đã tải để kiểm tra trạng thái và khả năng sử dụng lại. Không tự động tải lại sau mọi lỗi. Mỗi lần upload thành công tạo một ID riêng, kể cả khi nội dung giống nhau.

## 3. Luồng ghi dữ liệu

![alt text](image-1.png)

1. `DocumentsController.upload` dùng Multer nhận trường `file`, giới hạn dung lượng, kiểm tra tên và MIME. Gateway chuyển tên tệp từ Latin-1 sang UTF-8, chuyển buffer sang `noiDungBase64` và gửi kèm `nguoiDung`.
2. `DocumentServiceService.upload` xác định hồ sơ đích, giải mã Base64 rồi kiểm tra kích thước, đuôi tệp và năm byte đầu `%PDF-`. Đây là kiểm tra chữ ký cơ bản. Một tệp qua bước này vẫn có thể bị lỗi cấu trúc khi mở bằng trình đọc PDF.
3. Service sinh UUID, đặt `objectKey` thành `<uuid>.pdf` và tính SHA-256 trên dữ liệu nhị phân. `FileStorageService.upload` ghi đối tượng qua `PutObjectCommand`. Tên do người dùng cung cấp được giữ ở `originalName`.
4. Prisma ghi bản ghi `ACTIVE`. Nếu bước ghi này lỗi sau khi kho tệp báo thành công, service thử gọi `DeleteObjectCommand` để dọn tệp. Lỗi dọn bị bỏ qua và lỗi ban đầu được trả về. Đây là trường hợp cần kiểm tra nếu kho có đối tượng nhưng bảng `documents` không có dòng tương ứng.

## 4. Tra cứu dữ liệu đã lưu

[Schema Prisma](../../backend/apps/document-service/prisma/schema.prisma) đã ánh xạ model `Document` thành bảng `documents`. Hệ thống chạy dùng [adapter MariaDB](../../backend/apps/document-service/src/prisma/prisma.service.ts) và S3 client của SeaweedFS.

| Nhóm trường | Ý nghĩa khi bảo trì |
|---|---|
| `id`, `ownerId`, `ncsId` | ID tài liệu, ID tài khoản tải lên và ID hồ sơ NCS liên quan. Khi GVHD nộp thay, hai ID sau thuộc hai người khác nhau. |
| `documentType`, `refType`, `refId` | Phân loại và tham chiếu tùy chọn. Muốn biết tệp có đang được sử dụng, kiểm tra [liên kết tại PhD](deletion.md). |
| `bucket`, `objectKey` | Kho và khóa đối tượng. `objectKey` duy nhất. API chi tiết không trả hai trường này hay `ownerId`. |
| `originalName`, `mimeType`, `size`, `checksum` | Tên gốc, MIME, số byte và SHA-256 dạng hex. `size` lưu dưới dạng `BigInt` và được đổi thành số trước khi gửi qua TCP. |
| `status`, `createdAt`, `deletedAt` | Schema mặc định `PENDING`, luồng upload hiện ghi thẳng `ACTIVE` sau khi lưu PDF. Xóa mềm chuyển sang `DELETED` và ghi thời điểm xóa. |

**Khi chuyển kho dữ liệu**, lưu ý `FileStorageService.download` đọc `objectKey` từ bản ghi và dùng bucket đang cấu hình cho S3 client. Đổi bucket khi các đối tượng cũ chưa được chuyển có thể khiến API chi tiết vẫn trả 200 nhưng tải PDF trả 404. Sao lưu và kiểm tra khôi phục cả bảng `documents` lẫn các đối tượng tương ứng trước khi chỉnh sửa gì đó quan trọng.

## 5. Kiểm tra hồi quy

- Thử tệp rỗng, sai MIME, đổi đuôi từ tệp văn bản và tệp vượt giới hạn. Gateway có thể trả 413 khi Multer chặn kích thước, còn service trả 400 khi phát hiện dữ liệu giải mã vượt giới hạn.
- Thử GVHD tải `DON_TU` thiếu `ncsId`, ngoài phạm vi và đúng phạm vi. Kiểm tra người tải và hồ sơ đích ở trường hợp thành công.
- Tải tệp có dấu tiếng Việt, tải xuống lại rồi so SHA-256 với `checksum`. Kiểm tra tên hiển thị và dung lượng.
- Trong kiểm thử có mô phỏng, cho thao tác ghi Prisma thất bại sau khi upload thành công. Xác minh service gọi xóa đúng khóa vừa tạo và giữ nguyên lỗi gốc.
