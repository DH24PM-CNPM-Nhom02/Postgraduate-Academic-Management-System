# Tài liệu Bàn giao kỹ thuật · document-service

`document-service` quản lý tệp PDF của hệ thống đào tạo sau đại học. Dịch vụ lưu thông tin tài liệu trong MariaDB, lưu nội dung trên SeaweedFS và kiểm tra quyền trước khi trả tệp. [`phd-service`](../phd-service/phd.md) quản lý các hồ sơ sử dụng tệp, chẳng hạn minh chứng của nghiên cứu sinh (NCS), phiếu nhận xét và quyết định.

**Điểm cần nhớ khi tích hợp** là tải PDF và nộp hồ sơ là hai thao tác riêng. Tải thành công trả về `id` của tài liệu. Giao diện dùng giá trị này làm `fileId` khi gọi API nghiệp vụ. Nếu bước sau thất bại, tệp có thể vẫn tồn tại mà chưa gắn với hồ sơ nào, nên là hãy cải thiện phần này lại.

## 1. Chọn phần cần đọc

| Công việc | Tài liệu | Điểm bắt đầu trong code |
|---|---|---|
| Tải PDF, chọn loại, kiểm tra dung lượng, tra vị trí lưu | [Tải lên và lưu trữ](upload-storage.md) | `upload`, `FileStorageService` |
| Tìm quy định, biểu mẫu, xem PDF theo tài khoản hoặc xử lý lỗi 403 | [Tra cứu, phân quyền và tải xuống](access-download.md) | `layNguoiDung`, `kiemTraQuyenDoc`, `readPdf` |
| Xóa tệp, truy vết nơi sử dụng hoặc xử lý lỗi 409 | [Xóa mềm và kiểm tra liên kết](deletion.md) | `xoa`, `prepareDocumentDeletion`, `guardDocumentAttachment` |

## 2. Kiến trúc của service

![alt text](image.png)

| Thành phần | Trách nhiệm |
|---|---|
| [Gateway HTTP](../../backend/apps/api-gateway/src/document/document.controller.ts) | Nhận yêu cầu, kiểm tra quyền ở route, xác định người gọi, chuyển PDF sang Base64 khi gửi qua TCP và trả dữ liệu nhị phân cho trình duyệt. |
| [DTO dùng chung](../../backend/lib/contracts/src/dto/document.dto.ts) | Khai báo `UploadDocumentDto`, `NguoiDungTaiLieu`, các loại tài liệu, danh sách loại công khai và giới hạn dung lượng. |
| [Điểm khởi động](../../backend/apps/document-service/src/main.ts) và [module gốc](../../backend/apps/document-service/src/document-service.module.ts) | Khởi động NestJS qua TCP, đăng ký Prisma, lớp lưu trữ và kết nối tới PhD. |
| [Controller TCP](../../backend/apps/document-service/src/document-service.controller.ts) | Nhận `@MessagePattern({ cmd })`, chuyển payload cho service. Lệnh `ping` trả `pong`. |
| [DocumentServiceService](../../backend/apps/document-service/src/document-service.service.ts) | Kiểm tra loại, nội dung, trạng thái, quyền trên từng tệp và điều phối thao tác đọc ghi. |
| [PrismaService](../../backend/apps/document-service/src/prisma/prisma.service.ts) và [schema](../../backend/apps/document-service/prisma/schema.prisma) | Quản lý bảng `documents` bằng Prisma với adapter MariaDB. |
| [FileStorageService](../../backend/apps/document-service/storage/file-storage.service.ts) | Dùng S3 client để ghi, đọc và dọn đối tượng trên SeaweedFS. Thư mục `storage/` nằm ngang cấp với `src/`. |
| [Controller PhD](../../backend/apps/phd-service/src/phd-service.controller.ts) | Xác minh liên kết quyết định, phiếu nhận xét và nơi sử dụng tệp trước khi xóa. |

Khi lần theo một yêu cầu, tìm chuỗi `cmd` trong gateway và controller TCP trước, rồi mở hàm tương ứng trong service. Phía TCP nhận thông tin người dùng do service gọi cung cấp. Chỉ các thành phần nội bộ đáng tin cậy mới nên truy cập kênh này.

## 3. Bảng tra cứu API

Tất cả đường dẫn dưới đây dùng tiền tố `/api/v1`. Với route yêu cầu đăng nhập, gửi `Authorization: Bearer <access_token>`. `:id` là UUID của **tài liệu**, khác với ID hồ sơ NCS, ID quyết định hay ID minh chứng.

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Kết quả thành công |
|---|---|---|---|
| `POST /documents/upload` | `document.upload` và loại tệp phù hợp vai trò | `document.upload` | 201, thông tin tệp vừa tạo |
| `GET /documents` | `document.read` và vai trò nhân viên | `document.list` | 200, danh sách quản lý |
| `GET /documents/regulations` | Công khai | `document.public.list` với `QUY_DINH` | 200, danh sách quy định |
| `GET /documents/forms` | Công khai | `document.public.list` với `BIEU_MAU` | 200, danh sách biểu mẫu |
| `GET /documents/public/:id/download` | Công khai, chỉ hai loại trên | `document.public.download` | 200, nội dung PDF |
| `GET /documents/:id` | `document.read` và có quyền trên tệp | `document.get` | 200, thông tin chi tiết |
| `GET /documents/:id/download` | `document.read` và có quyền trên tệp | `document.download` | 200, nội dung PDF |
| `DELETE /documents/:id` | `document.delete` và vai trò nhân viên | `document.delete` | 200, `{ id, status: "DELETED" }` |

**Nhân viên** trong mã là `ADMIN` hoặc `GIAO_VU`. Theo [quyền mặc định](../../backend/apps/auth-service/prisma/seed.ts), NCS và giảng viên hướng dẫn (GVHD) cũng có `document.read` và `document.upload`. Vì vậy cần kiểm tra cả [quyền gateway](../../backend/lib/contracts/src/permissions.ts) và điều kiện nghiệp vụ trong service khi chẩn đoán lỗi truy cập.

Gateway chờ phản hồi TCP tối đa 60 giây cho tải lên và hai route tải PDF, 10 giây cho các lệnh tài liệu còn lại. Các RPC tra cứu hồ sơ, quyền hoặc nơi sử dụng tại PhD có thời gian chờ riêng 5 giây. [Giới hạn tần suất](../../backend/apps/api-gateway/src/common/decorators/rate-limit.decorator.ts) tại route là 10 lần/phút cho tải lên và 30 lần/phút cho từng route tải xuống.

## 4. Chẩn đoán nhanh khi test lại gặp lỗi

| Biểu hiện | Kiểm tra theo thứ tự |
|---|---|
| 400 hoặc 413 khi tải lên | Tên trường `file`, loại `documentType`, quy tắc `ncsId`, MIME, đuôi tệp, kích thước và chữ ký `%PDF-`. |
| 401 hoặc 403 | Xác định đang gọi route công khai hay có xác thực. Với route có xác thực, kiểm tra token, quyền, người tải lên, hồ sơ NCS và quan hệ hướng dẫn. |
| 404 khi tải PDF | So sánh thông báo lỗi với kết quả đọc thông tin tệp bằng tài khoản có quyền. Nếu thông tin vẫn đọc được, kiểm tra kho lưu trữ. |
| 409 khi xóa hoặc gắn tệp | Xem danh sách nơi đang dùng trong `message` hoặc kiểm tra `DocumentLinkGuard.deleting` ở PhD. |
| 429 | Kiểm tra số lần gửi lại, đặc biệt khi giao diện tự tải trước nhiều PDF. |
| 503 hoặc 504 | Kiểm tra `/ping`, log của gateway, document-service và PhD. [Bộ lọc lỗi](../../backend/apps/api-gateway/src/common/filters/rpc-to-http.filter.ts) phân biệt từ chối kết nối và hết thời gian chờ. `pong` chỉ xác nhận handler TCP trả lời, chưa chứng minh đọc được PDF trên SeaweedFS. |

## 5. Kiểm tra khi nhận bàn giao

Từ `backend/`, chạy các kiểm thử hiện có cho quyền đọc và liên kết tài liệu.

```bash
npm test -- apps/document-service apps/phd-service/src/document-deletion.spec.ts
```

[Bộ test document-service](../../backend/apps/document-service/src/decision-access.spec.ts) kiểm tra quyền đối với quyết định của NCS và phiếu nhận xét của GVHD. [Bộ test PhD](../../backend/apps/phd-service/src/document-deletion.spec.ts) kiểm tra truy vấn liên kết, ngoại lệ đơn đã hủy và việc chặn gắn lại tệp đang xóa. Các test này mô phỏng phụ thuộc. Khi kiểm tra liên thông, dùng tài khoản thử nghiệm và PDF không chứa dữ liệu cá nhân.

1. Nhân viên tải một `BIEU_MAU`. Mở danh sách và tải PDF khi chưa đăng nhập. Kiểm tra tệp không xuất hiện trong danh sách quy định.
2. NCS tải `MINH_CHUNG_MOC` và nộp cho một mốc đủ điều kiện. Đối chiếu ID tài liệu với `MinhChungMoc.fileId`. Một NCS khác phải bị từ chối khi đọc chi tiết và tải PDF.
3. Nhân viên thử xóa tệp đã gắn với mốc. Kỳ vọng 409 và tệp vẫn đọc được. Xóa biểu mẫu thử nghiệm chưa liên kết ở bước 1, kiểm tra tệp biến mất khỏi danh sách và đường dẫn cũ trả 404.

## 6. Hướng phát triển tiếp · bổ sung một loại tài liệu

Khi trường cần thêm một loại PDF, trước tiên xác định ai được tải lên, ai được xem, có bắt buộc gắn NCS hay không và nghiệp vụ nào sẽ giữ ID tệp. Sau đó kiểm tra các điểm sau.

1. Đồng bộ enum `DocumentType` trong schema, `DOCUMENT_TYPES` trong DTO và [kiểu dữ liệu giao diện](../../frontend/src/types/api/document.ts). Nếu loại mới chứa hồ sơ cá nhân, giữ ngoài `PUBLIC_DOCUMENT_TYPES`.
2. Bổ sung quy tắc trong `upload` và `kiemTraQuyenDoc`. Kiểm thử riêng quyền đọc thông tin, tải PDF và đường dẫn công khai.
3. Nếu PhD lưu thêm tham chiếu, kiểm tra loại tệp khi nhận `fileId`, dùng khóa liên kết trong giao dịch và bổ sung truy vấn vào `prepareDocumentDeletion`.
4. Cập nhật giao diện, bộ nhớ đệm, bảng API và các ca kiểm thử. Nếu thay đổi cách lưu tệp, kiểm tra cả khả năng đọc các tài liệu đã tạo trước khi nâng cấp.
