# Tài liệu Bàn giao kỹ thuật · phd-service

Tài liệu dành cho nhóm tiếp quản hệ thống quản lý đào tạo sau đại học. Phạm vi là backend quản lý nghiên cứu sinh (NCS) và giảng viên hướng dẫn (GVHD), từ nhập học đến công nhận tốt nghiệp. Khi trường thay đổi quy chế, cần xác nhận lại các nghiệp vụ trước khi sửa mã.

## 1. Chọn phần cần đọc

| Công việc | Module | Dữ liệu chính |
|---|---|---|
| Nhập hồ sơ, quản lý ngành và khóa, khởi tạo 9 mốc | [NCS](ncs.md) | `NghienCuuSinh`, `KhoaHocNcs`, `NganhDaoTao` |
| Lưu quyết định, đổi trạng thái, xử lý vô hiệu hóa | [Decision](decision.md) | `QuyetDinh` |
| Nhập giảng viên, phân công và kiểm tra định mức | [Supervisor](supervisor.md) | `GiangVienHuongDan`, `DonVi`, `PhanCongHuongDan` |
| Giao, hủy và xem lịch sử đề tài | [Thesis](thesis.md) | `DeTai` |
| Nộp minh chứng, nhập điểm, duyệt mốc và nhắc hạn | [Progress](progress.md) | `MocTienTrinh`, `MocHan`, `TienTrinhNcs`, `MinhChungMoc`, `PhieuNhanXet` |
| Đổi đề tài, đổi GVHD hoặc xin gia hạn | [Change request](change-request.md) | `DeNghiDieuChinh`, `XacNhanGvhdDeNghi` |
| Xét điều kiện, xác nhận và xuất hồ sơ tốt nghiệp | [Graduation assessment](graduation-assessment.md) | `XetTotNghiep` |
| Truy vết người thực hiện và dữ liệu trước/sau | [Audit](audit.md) | `AuditLog` |

**Lần đầu tiếp quản**, hãy đọc kiến trúc ở mục 2 và quy ước API ở mục 3, sau đó kiểm tra liên thông theo mục 5. Mục 6 đề xuất hai cải tiến cho NCS và GVHD gồm nhập từng hồ sơ bằng biểu mẫu và xuất Excel danh sách tài khoản mới sau khi nhập hàng loạt.

**Khi sửa một API**, mở trang module, tìm dòng HTTP và lần theo các liên kết Gateway → DTO → Controller TCP → Service. DTO là lớp mô tả và kiểm tra dữ liệu vào. TCP là kênh giao tiếp nội bộ giữa các tiến trình NestJS.

## 2. Kiến trúc và dữ liệu

![alt text](image.png)

[Điểm khởi động](../../backend/apps/phd-service/src/main.ts) tạo microservice TCP. [PhdServiceModule](../../backend/apps/phd-service/src/phd-service.module.ts) đăng ký tám module nghiệp vụ, Prisma và cron chạy nền. Client HTTP đi qua [gateway](../../backend/apps/api-gateway/src/main.ts). Chỉ cho phép các service nội bộ truy cập cổng TCP vì nhiều handler tin vào danh tính do gateway chuyển xuống.

Ví dụ, khi giáo vụ giao đề tài, gateway kiểm tra `assignment.create`, lấy `actorId` từ JWT và gửi `{ actorId, data: dto }` với lệnh `phd.thesis.assign`. Controller TCP tách hai trường cho `ThesisService.assign`. Service kiểm tra quyết định và hồ sơ trong giao dịch, lưu đề tài cùng nhật ký rồi gửi thông báo. Khi gỡ lỗi, tìm chính xác chuỗi `cmd` ở cả hai phía vì lời gọi qua mạng không hiện như một lời gọi hàm TypeScript thông thường.

### Các Khóa liên kết (ID) dễ nhầm

| Giá trị | Ý nghĩa và cách dùng |
|---|---|
| `userId`, `actorId` | ID tài khoản bên auth. `actorId` xác định người thao tác. Các API cá nhân tra hồ sơ theo `userId` lấy từ token. |
| `ncsId`, `gvhdId` | ID hồ sơ trong cơ sở dữ liệu PhD. `mshv` và `maGv` là mã nghiệp vụ dùng khi nhập Excel. |
| `quyetDinhId` | ID từng bản ghi quyết định. Một văn bản có thể ứng với nhiều bản ghi, mỗi bản ghi gắn với một NCS. |
| `thuTu`, `mocId`, `tienTrinhId` | Số thứ tự nghiệp vụ, khóa danh mục mốc và ID mốc riêng của một NCS. |
| `fileId` | ID tài liệu ở document-service. Nội dung PDF được quản lý bên dịch vụ tài liệu. |

Xem [schema Prisma](../../backend/apps/phd-service/prisma/schema.prisma) để tra quan hệ, kiểu dữ liệu, chỉ mục và tên bảng SQL trong `@@map`. Các service đối chiếu ID qua RPC (gọi hàm từ xa). Giao dịch Prisma chỉ bao phủ dữ liệu trong cơ sở dữ liệu PhD.

## 3. Quy định chung của các API

Để chạy các ví dụ curl trong tài liệu, đặt `API` là URL của gateway gồm tiền tố `/api/v1` và `TOKEN` là giá trị `access_token` trả về từ `POST /api/v1/auth/login`.

- **Xác thực.** [Các guard toàn cục](../../backend/apps/api-gateway/src/auth/auth.module.ts) lần lượt kiểm tra JWT, tần suất, yêu cầu đổi mật khẩu và quyền. [PermissionGuard](../../backend/apps/api-gateway/src/common/guards/permission.guard.ts) tra quyền thực tế, từ chối tập quyền rỗng trước khi xét ngoại lệ admin. Một số route kiểm tra thêm vai trò. “Theo tài khoản” trong bảng API nghĩa là dùng người đăng nhập, không có `@RequirePermissions` riêng. Tra mã tại [permissions.ts](../../backend/lib/contracts/src/permissions.ts).
- **Đầu vào.** Gateway bật `whitelist` và `transform`. Thuộc tính không có decorator kiểm tra có thể bị loại. Khi bổ sung trường, kiểm tra [DTO dùng chung](../../backend/lib/contracts/src/dto), cách gateway đóng gói payload và cách controller TCP tách dữ liệu. Các UUID và ngày trong ví dụ chỉ để minh họa, cần thay bằng dữ liệu thử nghiệm tương ứng.
- **Danh sách.** Với [phân trang tùy chọn](../../backend/apps/phd-service/src/helpers/pagination.util.ts), gửi cả `page` và `limit` để nhận `{ data, total, page, limit, totalPages }`. Trang bắt đầu từ 1, giới hạn 100 dòng, tối thiểu một trang kể cả khi rỗng. Thiếu một trong hai tham số sẽ nhận mảng. Đề nghị điều chỉnh luôn phân trang theo quy ước riêng.
- **Excel.** [Hàm xuất dùng chung](../../backend/apps/api-gateway/src/common/list-excel.ts) cho NCS, GVHD và đề tài lấy danh sách đầy đủ rồi chọn theo `ids` là mảng UUID duy nhất, giữ thứ tự và bỏ ID không tìm thấy. `{}` xuất toàn bộ, `{"ids":[]}` chỉ có tiêu đề. Bộ lọc trên giao diện cần được chuyển thành danh sách ID muốn xuất. Hồ sơ tốt nghiệp có API xuất riêng.
- **Giới hạn gọi.** Mặc định 100 lần/phút, thêm giới hạn 30 lần/phút với phương thức khác GET. [Decorator riêng](../../backend/apps/api-gateway/src/common/decorators/rate-limit.decorator.ts) đặt ngưỡng 5 cho xem trước Excel, 3 cho xác nhận nhập, 10 cho tải PDF lên. Khi đã đăng nhập, gateway dùng ID người dùng để đếm.

Hoặc có thể chạy các API bằng Postman để dễ sử dụng hơn.

### Vai trò và quyền mặc định

| Vai trò | Nghiệp vụ thường dùng theo [seed quyền](../../backend/apps/auth-service/prisma/seed.ts) |
|---|---|
| `ADMIN` | Quản trị và tra nhật ký kiểm toán. Các route yêu cầu riêng vai trò NCS hoặc GVHD vẫn kiểm tra vai trò. |
| `GIAO_VU` | Nhập hồ sơ, quản lý quyết định, phân công, giao đề tài, duyệt mốc, xử lý đề nghị và xét tốt nghiệp. Seed không cấp `audit.read` cho vai trò này. |
| `GVHD` | Xem NCS phụ trách, gửi đơn đề nghị đổi đề tài/GVHD thay NCS và phản hồi đề nghị theo phạm vi được phân công. |
| `NCS` | Xem hồ sơ cá nhân, nộp minh chứng, gửi đơn và xem kết quả tốt nghiệp của mình. |

[API tạo tài khoản trực tiếp](../../backend/apps/api-gateway/src/auth/auth.controller.ts) chỉ nhận `ADMIN` và `GIAO_VU`. Tài khoản NCS và GVHD chỉ được cấp khi nhập hồ sơ.

### Liên kết và bảo vệ tài liệu

Kiểm tra điều kiện nghiệp vụ trước khi tải lên để giảm tệp không được sử dụng. Gửi `POST /api/v1/documents/upload` bằng `multipart/form-data`, gồm `file` PDF tối đa 15 MiB, `documentType` và `ncsId` khi cần gắn hồ sơ. Dùng trường `id` trả về làm `fileId` trong yêu cầu nghiệp vụ. [Gateway tài liệu](../../backend/apps/api-gateway/src/document/document.controller.ts) xác định phạm vi người đọc. PhD kiểm tra loại tệp qua `document.get` và dùng [guard liên kết](../../backend/apps/phd-service/src/helpers/document-link.ts) trong giao dịch để chặn gắn tệp đang xóa.

Theo [quy tắc của document-service](../../backend/apps/document-service/src/document-service.service.ts), NCS được tải `MINH_CHUNG_MOC` và `DON_TU` cho mình. GVHD chỉ tải `DON_TU` kèm `ncsId` thuộc phạm vi được phép. Khi nhân viên tải `MINH_CHUNG_MOC`, `MINH_CHUNG_NGOAI_NGU` hoặc `MINH_CHUNG_CONG_NO`, bắt buộc gửi `ncsId`. Nếu tài liệu còn tham chiếu, yêu cầu xóa trả 409. Nếu không kiểm tra được tham chiếu, dịch vụ trả 503 và dừng xóa.

[PhdServiceController](../../backend/apps/phd-service/src/phd-service.controller.ts) nhận các lệnh nội bộ sau.

| Lệnh | Kết quả cần biết |
|---|---|
| `phd.document.is-ncs-decision` | Kiểm tra liên kết quyết định với đề tài, phân công, đơn đã duyệt hoặc kết quả tốt nghiệp đã duyệt của NCS đã tốt nghiệp. |
| `phd.document.is-supervised-review` | Kiểm tra phiếu chưa xóa và phân công đang hiệu lực của GVHD với NCS tương ứng. |
| `phd.document.prepare-delete` | Khóa `DocumentLinkGuard`, trả danh sách nơi đang dùng tệp. Nếu rỗng, đặt `deleting=true` để chặn gắn lại. Có tính phiếu xóa mềm. Riêng `DON_TU` bỏ qua đơn `DA_HUY`. |

Hiện tại, 3 API này đang viết gộp service và controller, nếu phát triển thì nhớ tách 3 API này ra và tạo phd-service.service.ts (hiện tại chưa có nên tôi đã code gộp như vậy á), controller gọi hàm trong service chứ controller không đảm nhiệm nhiệm vụ của service như hiện tại. 

## 4. Chẩn đoán nhanh nếu test lại mà gặp lỗi

| Biểu hiện | Kiểm tra trước |
|---|---|
| 401 | Kiểm tra tiền tố `Bearer`, hạn token và khóa ký JWT giữa auth và gateway. |
| 400 hoặc 403 | Đọc `message`, `code` và chi tiết từng dòng nếu có. Kiểm tra DTO, vai trò, hồ sơ gắn với token, trạng thái và quyền đối với tệp. |
| 404 khi gọi `/me` | Đối chiếu `userId` với hồ sơ đã nhập. Có tài khoản chưa đồng nghĩa với có hồ sơ. |
| 409 | Đọc lại bản ghi hiện hành, kiểm tra dữ liệu trùng, trạng thái và `version` trước khi thử lại. |
| 429 | Chờ hết cửa sổ giới hạn và kiểm tra gọi lặp ở client. |
| 502, 503 hoặc 504 | [Helper RPC](../../backend/apps/phd-service/src/helpers/call-service.util.ts) giữ lỗi có `statusCode`, mặc định chờ 5 giây rồi có thể trả 502. [Filter gateway](../../backend/apps/api-gateway/src/common/filters/rpc-to-http.filter.ts) ánh xạ lỗi từ chối kết nối thành 503 và hết giờ thành 504. Kiểm tra `/ping`, host, cổng và log hai phía. |
| Chờ quá lâu sau thao tác ghi | Đọc lại hồ sơ và [nhật ký](audit.md) trước khi gửi lại. Hết thời gian chờ ở gateway không đảm bảo giao dịch đã bị hủy. |

## 5. Kiểm tra khi nhận bàn giao và khi thay đổi mã

Chạy từ `backend/` sau khi cài phụ thuộc và sinh Prisma Client.

```bash
npm test -- apps/phd-service apps/api-gateway/src/audit apps/api-gateway/src/profile-update.spec.ts
```

Bộ kiểm thử trên bao gồm nhật ký, đề nghị, liên kết tài liệu, quyết định giao đề tài và một số thao tác hồ sơ. Để kiểm tra liên thông, dùng dữ liệu giả lập riêng cho môi trường thử nghiệm và các tài khoản giáo vụ, NCS, GVHD.

1. Nhập một NCS và một GVHD xem qua trước rồi xác nhận. Đăng nhập từng tài khoản, đối chiếu API `/me` và kiểm tra mốc 1 đã đạt, mốc 2 đã mở.
2. Tạo hai quyết định riêng cho cùng NCS. Giao đề tài và phân công GVHD chính. Kiểm tra NCS thấy đề tài, GVHD thấy NCS phụ trách.
3. Nộp minh chứng mốc 2. Nhập ba phiếu 7, 8, 9 và duyệt bằng quyết định đúng loại. Kiểm tra điểm 8 và mốc 3 mở. Dùng tài khoản có `audit.read` đối chiếu nhật ký `MILESTONE_APPROVE`.
4. Thử đề nghị đổi đề tài do NCS gửi. Xác nhận bằng GVHD rồi duyệt bằng giáo vụ. Kiểm tra lịch sử và thử dùng lại quyết định cũ để kiểm tra chặn trùng.
5. Với hồ sơ đã đạt cả 9 mốc, xác nhận ngoại ngữ, công nợ và tốt nghiệp. Đối chiếu danh sách lưu trữ, bản Excel, hồ sơ cá nhân và thao tác sửa bị chặn.

Khi thay đổi một quy tắc, cập nhật trang module tương ứng, thêm kiểm thử cho trường hợp hợp lệ và bị từ chối, rồi chạy lại các bước liên quan. Với thay đổi schema, chuẩn bị cách chuyển đổi dữ liệu cũ, bản sao lưu và thử phục hồi trước khi triển khai. ``Mọi thay đổi nên viết/sửa tài liệu kỹ thuật của module đó lại, để khóa sau còn biết đường mà code tiếp``.

## 6. Hướng phát triển tiếp theo cho chức năng nhập hồ sơ NCS và GVHD

Khi cần bổ sung một NCS nhập học muộn hoặc một GVHD mới, giáo vụ có thể nhập trực tiếp trên trang quản lý tương ứng mà không cần chuẩn bị tệp Excel. Đề xuất giữ chức năng nhập Excel cho các đợt tiếp nhận nhiều hồ sơ. Các biểu mẫu và API dưới đây chưa được triển khai.

### 6.1. Nhập từng hồ sơ bằng biểu mẫu

1. Đặt nút **Thêm NCS** hoặc **Thêm GVHD** cạnh nút **Nhập Excel** trên từng trang danh sách. Chỉ hiển thị nút khi người dùng có quyền tạo hồ sơ tương ứng.
2. Mở biểu mẫu cho một người. Cả hai biểu mẫu đều có họ tên, ngày sinh, giới tính, email và số điện thoại. Các trường riêng được đề xuất như sau.

   | Hồ sơ | Trường bắt buộc đề xuất | Thông tin bổ sung |
   |---|---|---|
   | NCS | MSHV, họ tên, ngày nhập học, trình độ đầu vào, phương thức đào tạo | CCCD/CMND, ngành đào tạo, khóa tuyển sinh, lớp |
   | GVHD | Mã giảng viên, họ tên, học hàm/học vị, chuyên ngành, nước tốt nghiệp | Đơn vị công tác |

3. Dùng danh mục hiện có để chọn ngành, khóa và đơn vị. Giữ số điện thoại và CCCD/CMND ở dạng chuỗi để tránh mất số 0 đầu. Khi người dùng bấm **Lưu hồ sơ**, khóa nút trong lúc gửi và hiển thị lỗi ngay dưới trường cần sửa.
4. Khi lưu thành công, đóng biểu mẫu, thông báo kết quả và làm mới danh sách. Nếu mã đã tồn tại, giữ dữ liệu vừa nhập và cho phép mở hồ sơ hiện có để đối chiếu.

### 6.2. API đề xuất

| Biểu mẫu | HTTP | Quyền tại gateway | Lệnh TCP đề xuất |
|---|---|---|---|
| [NCS](ncs.md) | `POST /api/v1/ncs` | `ncs.create` | `phd.ncs.create` |
| [GVHD](supervisor.md) | `POST /api/v1/gvhd` | `gvhd.create` | `phd.gvhd.create` |

Mỗi API nhận một đối tượng JSON và trả về hồ sơ vừa tạo cùng `id` khi thành công (HTTP 201). Gateway lấy `actorId` từ JWT và chuyển `{ actorId, data }` cho controller TCP. Backend xác định vai trò theo loại hồ sơ. Biểu mẫu không yêu cầu nhập mật khẩu, vai trò hay `userId`.

### 6.3. Xử lý tại backend

1. **Kiểm tra dữ liệu trước khi cấp tài khoản.** Bổ sung DTO cho từng biểu mẫu trong [ncs.dto.ts](../../backend/lib/contracts/src/dto/ncs.dto.ts) và [gvhd.dto.ts](../../backend/lib/contracts/src/dto/gvhd.dto.ts). Tách phần kiểm tra và chuẩn hóa dùng chung từ [NcsImportService](../../backend/apps/phd-service/src/ncs/ncs-import.service.ts) và [SupervisorService.importMany](../../backend/apps/phd-service/src/supervisor/supervisor.service.ts) để hai cách nhập áp dụng cùng quy tắc nghiệp vụ.
2. **Chỉ tạo mới.** Nếu đã có hồ sơ theo `mshv` hoặc `maGv`, trả 409 kèm tên trường bị trùng. Đặc biệt, nhập Excel GVHD hiện có thể cập nhật theo `maGv`. Form **Thêm GVHD** phải chặn trường hợp này để tránh ghi đè hồ sơ cũ.
3. **Liên kết tài khoản.** Tra cứu bằng MSHV hoặc mã giảng viên qua `auth.find-users`. Nếu chưa có, gọi nội bộ `auth.create-users` cho một người. Nếu đã có, chỉ liên kết khi tài khoản đang hoạt động, đúng vai trò và chưa gắn hồ sơ khác. Giữ nguyên giới hạn của `POST /auth/users` dành cho `ADMIN` và `GIAO_VU`.
4. **Lưu hồ sơ và nhật ký trong cùng giao dịch PhD.** Với NCS, dùng lại logic của [NcsService](../../backend/apps/phd-service/src/ncs/ncs.service.ts) để tính hạn đào tạo và tạo đủ 9 mốc. Với GVHD, tính `maxNcsChoPhep` theo học hàm/học vị và khởi tạo `soNcsDangHuongDan` bằng 0. Nhật ký cần ghi người thao tác và ID hồ sơ vừa tạo.

Nếu auth đã tạo tài khoản nhưng PhD lưu thất bại, lần thử lại cần tra cứu tài khoản theo mã trước khi tạo mới. Hai service dùng cơ sở dữ liệu riêng nên giao dịch PhD không thể hoàn tác thao tác bên auth.

### 6.4. Tiêu chí nghiệm thu biểu mẫu đơn lẻ

- Tạo một NCS từ biểu mẫu, kiểm tra tài khoản liên kết đúng hồ sơ, hạn đào tạo đúng trình độ đầu vào, mốc 1 `PASSED`, mốc 2 `UNLOCKED` và mốc 3–9 `LOCKED`.
- Tạo một GVHD có học vị tiến sĩ, kiểm tra định mức 3 và số NCS đang hướng dẫn bằng 0. Gửi lại cùng mã với tên khác phải trả 409 và giữ nguyên tên cũ.
- Thử dữ liệu sai, tài khoản sai vai trò và người gọi thiếu quyền. Kiểm tra lỗi đúng trường hoặc trả 403 khi thiếu quyền. Không phát sinh hồ sơ mới.
- Thử gửi hai yêu cầu cùng mã và thử lại sau lỗi lưu hồ sơ. Kiểm tra chỉ có một tài khoản và một hồ sơ tương ứng. Chạy lại luồng xem trước và xác nhận Excel cho cả NCS lẫn GVHD.

### 6.5. Xuất Excel danh sách tài khoản và mật khẩu khởi tạo sau khi nhập hồ sơ hàng loạt

Sau khi nhập hồ sơ NCS hoặc GVHD từ Excel thành công, đề xuất hiển thị danh sách tài khoản vừa cấp và nút **Xuất Excel tài khoản mới** ngay trên hộp thoại kết quả. Giáo vụ có thể tải tệp để bàn giao thông tin đăng nhập cho từng người. Nếu vô tình đóng hộp thoại trước khi tải, giáo vụ vẫn có thể quay lại danh sách trong lần làm việc đó.

**Luồng xử lý đề xuất**

1. **Nhận kết quả từ Auth.** [`auth.create-users`](../../backend/apps/auth-service/src/auth-service.service.ts) trả về các cặp `username` và `initialPassword` một lần khi tạo tài khoản. Hiện [`NcsImportService.confirm`](../../backend/apps/phd-service/src/ncs/ncs-import.service.ts) và [`SupervisorService.importMany`](../../backend/apps/phd-service/src/supervisor/supervisor.service.ts) chưa chuyển danh sách này về giao diện. Cần giữ kết quả, ghép với hồ sơ theo `username` và trả cho người thực hiện sau khi lưu hồ sơ thành công. Chỉ lấy tài khoản mới cấp trong đợt nhập, không đặt lại mật khẩu của tài khoản đã có.
2. **Hiển thị kết quả.** Trong [`ExcelImportModal`](../../frontend/src/components/academic/ExcelImportModal.tsx), thay thao tác tự đóng sau khi xác nhận bằng màn hình kết quả. Hiển thị riêng số hồ sơ đã lưu và số tài khoản mới. Nếu không phát sinh tài khoản mới, ẩn nút xuất và thông báo rõ lý do.
3. **Xuất tệp `.xlsx`.** Mỗi tài khoản mới ứng với một dòng gồm **STT, MSHV/Mã GV, Họ tên, Vai trò, Tên đăng nhập, Mật khẩu khởi tạo**. Ghi mã, tên đăng nhập và mật khẩu dưới dạng văn bản để giữ nguyên số 0 đầu và ký tự đặc biệt. Nếu tải tệp thất bại, giữ danh sách để người dùng thử lại mà không phải nhập lại hồ sơ.
4. **Tránh mất kết quả khi đóng nhầm.** Giữ danh sách tạm trong bộ nhớ của trang quản lý, bên ngoài hộp thoại. Khi đóng bằng nút X, phím Esc hoặc bấm ra ngoài, cho phép mở lại bằng nút **Xem kết quả nhập gần nhất**. Trước khi thay thế kết quả chưa xuất bằng đợt nhập mới, yêu cầu xác nhận. Chỉ xóa danh sách khi người dùng xác nhận **Đã lưu và đóng**, rời trang hoặc đăng xuất.

**Bảo mật và khôi phục.** Thông báo rõ rằng tải lại trang sẽ làm mất kết quả chưa xuất. Không lưu mật khẩu dạng rõ vào cơ sở dữ liệu, nhật ký hoặc `localStorage`. Tệp Excel chứa thông tin đăng nhập của nhiều người, chỉ người phụ trách được giữ tệp và mỗi người nhận chỉ được cấp thông tin của mình. Nếu đã mất kết quả và chưa lưu tệp, thực hiện [đặt lại mật khẩu](../auth-service/password-recovery.md) cho những tài khoản cần cấp lại.

**Kiểm tra nghiệm thu.** Nhập 10 hồ sơ hợp lệ, trong đó 7 người cần cấp tài khoản và 3 người đã có tài khoản. Tệp xuất phải có đúng 7 dòng dữ liệu, khớp từng người. Thử đóng nhầm hộp thoại, mở lại và tải tệp mà không tạo thêm tài khoản. Sau khi xác nhận đã lưu hoặc đăng xuất, danh sách mật khẩu không còn hiển thị.
