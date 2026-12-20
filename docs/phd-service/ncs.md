[← Tổng quan phd-service](phd.md)

# Hồ sơ nghiên cứu sinh (`ncs`)

Quản lý hồ sơ nghiên cứu sinh (NCS), khóa tuyển sinh và ngành đào tạo. Khi nhập học, module liên kết tài khoản, tính hạn đào tạo và tạo tiến trình cho từng NCS.

[Gateway](../../backend/apps/api-gateway/src/ncs/ncs.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/ncs.dto.ts) · [Controller TCP](../../backend/apps/phd-service/src/ncs/ncd.controller.ts) · [Service](../../backend/apps/phd-service/src/ncs/ncs.service.ts)

## Tra cứu API

Các đường dẫn dùng tiền tố `/api/v1`. Cột quyền ghi điều kiện tại gateway ngoài xác thực chung.

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Đầu vào ngoài tham số đường dẫn |
|---|---|---|---|
| `GET /ncs/import/template` | `ncs.create` | Tạo mẫu tại gateway | — |
| `POST /ncs/import/preview` | `ncs.create` | `phd.ncs.import-preview` | Form `file` |
| `POST /ncs/import/confirm` | `ncs.create` | `phd.ncs.import-confirm` | Form `file` |
| `GET /ncs` | `ncs.read` | `phd.ncs.list` | Query `ListNcsQueryDto` |
| `POST /ncs/export` | `ncs.read` | `phd.ncs.list` | `ExportExcelDto` |
| `GET /ncs/me` | Theo tài khoản | `phd.ncs.get` | — |
| `PATCH /ncs/me` | Vai trò `NCS` | `phd.ncs.update-me` | `UpdateMyNcsProfileDto` |
| `GET /ncs/:id` | `ncs.read` | `phd.ncs.get` | — |
| `PATCH /ncs/:id` | `ncs.update` | `phd.ncs.update` | `UpdateNcsDto` |
| `PATCH /ncs/:id/status` | `ncs.update` | Chỉ trả thông báo | `UpdateNcsStatusDto` |

### Danh mục dùng chung

Cả mười thao tác đều qua `CatalogStaffGuard`, yêu cầu vai trò `ADMIN` hoặc `GIAO_VU` cùng kiểm tra quyền cấp lớp.

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Đầu vào ngoài tham số đường dẫn |
|---|---|---|---|
| `GET /ncs/catalogs/khoa-hoc` | `ncs.read` | `phd.ncs.catalog.cohorts` | — |
| `GET /ncs/catalogs/khoa-hoc/:id` | `ncs.read` | `phd.ncs.catalog.cohorts.get` | — |
| `POST /ncs/catalogs/khoa-hoc` | `ncs.read` | `phd.ncs.catalog.cohorts.create` | `CreateCohortDto` |
| `PATCH /ncs/catalogs/khoa-hoc/:id` | `ncs.read` | `phd.ncs.catalog.cohorts.update` | `UpdateCohortDto` |
| `DELETE /ncs/catalogs/khoa-hoc/:id` | `ncs.read` | `phd.ncs.catalog.cohorts.delete` | — |
| `GET /ncs/catalogs/nganh-dao-tao` | `ncs.read` | `phd.ncs.catalog.majors` | — |
| `GET /ncs/catalogs/nganh-dao-tao/:id` | `ncs.read` | `phd.ncs.catalog.majors.get` | — |
| `POST /ncs/catalogs/nganh-dao-tao` | `ncs.read` | `phd.ncs.catalog.majors.create` | `CreateMajorDto` |
| `PATCH /ncs/catalogs/nganh-dao-tao/:id` | `ncs.read` | `phd.ncs.catalog.majors.update` | `UpdateMajorDto` |
| `DELETE /ncs/catalogs/nganh-dao-tao/:id` | `ncs.read` | `phd.ncs.catalog.majors.delete` | — |

[Gateway danh mục](../../backend/apps/api-gateway/src/ncs/ncs-catalog.controller.ts) · [DTO danh mục](../../backend/lib/contracts/src/dto/ncs-catalog.dto.ts) · [Khóa tuyển sinh](../../backend/apps/phd-service/src/ncs/cohort.service.ts) · [Ngành đào tạo](../../backend/apps/phd-service/src/ncs/training-major.service.ts)

Khóa có ID chuỗi, `maKhoaHoc` duy nhất, `namTuyenSinh` và `ghiChu` tùy chọn. Ngành có ID số nguyên, `maNganh` duy nhất và `tenNganh`. Khi PATCH phải có trường cần sửa. [Bộ chuyển lỗi Prisma](../../backend/apps/phd-service/src/ncs/catalog-result.ts) trả 409 khi mã trùng hoặc xóa danh mục đang được sử dụng, 404 khi không tìm thấy bản ghi. Khi đổi mã khóa, kiểm tra cả trường chuỗi `NghienCuuSinh.khoaHoc` và liên kết `khoaHocId` vì một số truy vấn vẫn đọc mã lưu trên hồ sơ.

## Nhập học từ Excel

[Đọc và tạo mẫu Excel](../../backend/apps/api-gateway/src/ncs/ncs-excel.ts) · [NcsImportService](../../backend/apps/phd-service/src/ncs/ncs-import.service.ts)

1. Tải mẫu, điền trang tính đầu tiên. Dòng 1 phải có tiêu đề `MSHV`, `Họ tên`, `Ngày nhập học`. Cột được nhận diện bằng tên. Định dạng mã, số điện thoại và giấy tờ dưới dạng văn bản để giữ số 0 đầu. Gateway nhận `.xlsx` tối đa 2 MiB, 1–200 dòng dữ liệu.
2. Gửi tệp đến `preview`. Mỗi dòng cần MSHV, ngày nhập học hợp lệ và họ tên nếu cần tạo tài khoản. Kiểm tra trùng trong tệp và dữ liệu đã có, gồm MSHV, CCCD/CMND và điện thoại. `checkEmails` kiểm tra email trùng cho các dòng cần tạo tài khoản mới. `CCCD_PATTERN` nhận 12 hoặc 9 chữ số. Nếu có ngành, mã hoặc tên phải tra được trong danh mục. Khóa mới có thể được tạo trong bước lưu.
3. Xem `total`, `validCount`, `errorCount`, `newAccountCount`, `newKhoaHocCount` và `rows[]`. Mỗi dòng có `row`, `ok`, `errors` và `willCreateAccount`. Sửa theo số dòng Excel rồi xem trước lại. Bước này chưa lưu hồ sơ.
4. Gửi lại **chính tệp đã kiểm tra** tới `confirm`. Service phân tích lại dữ liệu, trả 400 kèm `rows` lỗi nếu còn dòng sai. Tài khoản có sẵn phải đang hoạt động và có vai trò NCS. Tài khoản thiếu được tạo qua `auth.create-users` với tên đăng nhập là MSHV.
5. `NcsService.createMany` đọc lại tài khoản, kiểm tra danh mục và số mốc. `luuTatCa` ghi khóa mới, hồ sơ, tiến trình và `NCS_CREATE` trong một giao dịch PhD. Kết quả gồm `createdAccounts`, `createdKhoaHoc`, `createdProfiles` và `profiles` chứa ID cùng các hạn đã tính.

**Khi xác nhận lỗi giữa chừng**, kiểm tra tài khoản theo MSHV tại auth, hồ sơ theo `mshv` tại PhD và xem trước lại. Việc tạo tài khoản xảy ra trước giao dịch PhD. Ví dụ thiếu danh mục 9 mốc có thể khiến tài khoản đã tồn tại trong khi hồ sơ chưa được tạo. Không tự xóa tài khoản hoặc gửi lại toàn bộ lô khi chưa đối chiếu.

## Dữ liệu sau khởi tạo

| Trường | Công thức hoặc giá trị ban đầu |
|---|---|
| `trinhDoDauVao`, `phuongThucDaoTao` | Mặc định `THAC_SI`, `PHUONG_THUC_2` nếu bỏ trống |
| `hanChinhQuy` | Ngày nhập học cộng 36 tháng với thạc sĩ, 48 tháng với đại học |
| `hanBuocThoiHoc` | Ngày nhập học cộng 72 tháng |
| `hanGiaHan` | Ban đầu rỗng, cập nhật khi [duyệt gia hạn](change-request.md) |
| `TienTrinhNcs` | Đúng 9 dòng. Mốc 1 `PASSED`, mốc 2 `UNLOCKED`, mốc 3–9 `LOCKED` |

[Hàm cộng tháng](../../backend/apps/phd-service/src/helpers/date.util.ts) dùng UTC và lấy ngày cuối tháng đích nếu cần. `passedAt` mốc 1 dùng thời điểm tạo hồ sơ, trong khi hạn đào tạo dựa trên `ngayNhapHoc`. Khi nhập dữ liệu lịch sử cần phân biệt hai mốc thời gian này.

## Đọc và cập nhật

- `GET /ncs` hỗ trợ `trangThai`, `khoaHocId`, `nganhId`, `search` và phân trang tùy chọn. Từ khóa khớp họ tên, MSHV, email, điện thoại hoặc lớp. Đọc chi tiết theo ID hồ sơ, hoặc theo `userId` của phiên ở `/me`.
- `PATCH /ncs/me` cho phép `email` và `soDienThoai`. `PATCH /ncs/:id` còn nhận `hoTen`, `ngaySinh`, `gioiTinh`, `nganh`, `khoaHoc`, `lop`. Khi sửa, ngành phải khớp mã hoặc tên và khóa phải khớp mã đã có. `DA_TOT_NGHIEP` chặn cập nhật hồ sơ. Thay đổi hợp lệ ghi `NCS_UPDATE`.
- **`PATCH /ncs/:id/status` chỉ trả chuỗi hướng dẫn.** Handler TCP `phd.ncs.update-status` vẫn tồn tại nhưng gateway không gọi. Dùng [quyết định](decision.md), [đề nghị gia hạn](change-request.md) hoặc [xác nhận tốt nghiệp](graduation-assessment.md) theo nghiệp vụ. Tương tự, `phd.ncs.create-many` còn ở TCP nhưng `POST /ncs/batch` đã bị tắt tại gateway.

## Kiểm tra hồi quy

- Nhập một hồ sơ hợp lệ và một dòng trùng MSHV. Xác nhận phải báo dòng sai và chưa tạo hồ sơ nào trong lô. Sửa rồi kiểm tra đúng 9 mốc cho mỗi NCS.
- Kiểm tra hai trình độ đầu vào với cùng ngày nhập học và trường hợp 29/02. So sánh hạn với `congThang`.
- Thử xóa khóa đã gắn hồ sơ, cập nhật sau tốt nghiệp và dùng tài khoản khác để gọi `/me`. Kiểm tra lỗi hoặc dữ liệu trả về đúng phạm vi. Khi thêm cột import, sửa đồng thời mẫu, parser, `ImportNcsRow`, `validateRow`, `toItem` và `taoDuLieuHoSo`.
