[← Tổng quan phd-service](phd.md)

# Giảng viên và phân công hướng dẫn (`supervisor`)

Quản lý hồ sơ giảng viên hướng dẫn (GVHD), định mức và lịch sử phân công. Khi đổi người hướng dẫn, cần kiểm tra đồng thời phân công của NCS và tổng trọng số hướng dẫn của từng giảng viên.

[Gateway](../../backend/apps/api-gateway/src/gvhd/gvhd.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/gvhd.dto.ts) · [Controller TCP](../../backend/apps/phd-service/src/supervisor/supervisor.controller.ts) · [Service](../../backend/apps/phd-service/src/supervisor/supervisor.service.ts)

## Tra cứu API

Các đường dẫn dùng tiền tố `/api/v1`. Cột quyền ghi điều kiện tại gateway ngoài xác thực chung.

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Đầu vào ngoài tham số đường dẫn |
|---|---|---|---|
| `POST /gvhd/batch` | `gvhd.create` | `phd.gvhd.create-many` (đã tắt phía nhận) | `CreateGvhdBatchDto` |
| `GET /gvhd/import/template` | `gvhd.create` | Tạo mẫu tại gateway | — |
| `POST /gvhd/import/preview` | `gvhd.create` | `phd.gvhd.import-preview` | Form `file` |
| `POST /gvhd/import/confirm` | `gvhd.create` | `phd.gvhd.import-confirm` | Form `file` |
| `GET /gvhd` | `gvhd.read` | `phd.gvhd.list` | Query `ListGvhdQueryDto` |
| `POST /gvhd/export` | `gvhd.read` | `phd.gvhd.list` | `ExportExcelDto` |
| `GET /gvhd/candidates` | `changerequest.create` | `phd.gvhd.candidates` | — |
| `GET /gvhd/me` | Theo tài khoản | `phd.gvhd.get` | — |
| `PATCH /gvhd/me` | Vai trò `GVHD` | `phd.gvhd.update-me` | `UpdateContactProfileDto` |
| `GET /gvhd/me/ncs` | Theo tài khoản | `phd.gvhd.my-ncs` | — |
| `GET /gvhd/me/ncs/:ncsId` | Theo tài khoản | `phd.gvhd.my-ncs-detail` | — |
| `GET /gvhd/my-supervisors` | Theo tài khoản | `phd.gvhd.my-supervisors` | — |
| `POST /gvhd/assignments` | `assignment.create` | `phd.gvhd.assignment-create` | `CreateAssignmentDto` |
| `PATCH /gvhd/assignments/:id/deactivate` | `assignment.update` | `phd.gvhd.assignment-deactivate` | `DeactivateAssignmentDto` |
| `GET /gvhd/assignments` | `assignment.read` | `phd.gvhd.assignment-list` | Query `ListAssignmentQueryDto` |
| `GET /gvhd/don-vi` | `gvhd.read` | `phd.gvhd.don-vi.list` | Query `loai` |
| `GET /gvhd/catalogs/don-vi` | `gvhd.read` | `phd.gvhd.don-vi.list` | Query `loai` |
| `GET /gvhd/:id` | `gvhd.read` | `phd.gvhd.get` | — |
| `PATCH /gvhd/:id/status` | `gvhd.update` | `phd.gvhd.update-status` | `UpdateGvhdStatusDto` |
| `PATCH /gvhd/:id` | `gvhd.update` | `phd.gvhd.update` | `UpdateGvhdDto` |

[DTO phân công](../../backend/lib/contracts/src/dto/assignment.dto.ts) · [DTO liên hệ](../../backend/lib/contracts/src/dto/profile.dto.ts) · [Mẫu và bộ đọc Excel](../../backend/apps/api-gateway/src/gvhd/gvhd-excel.ts)

## Hồ sơ và phạm vi truy cập

- **Nhập Excel qua `import/preview` rồi `import/confirm`.** `POST /gvhd/batch` vẫn được khai báo ở gateway nhưng `@MessagePattern` nhận `phd.gvhd.create-many` đã bị chú thích trong controller TCP. Không dùng route này để nhập dữ liệu.
- `GET /gvhd` hỗ trợ phân trang tùy chọn, xếp theo `maGv`. `GET /gvhd/candidates` trả giảng viên đang hoạt động cùng định mức để lập đơn. Danh sách này có thể gồm người đã đủ tải. Bước phân công hoặc duyệt đơn kiểm tra lại điều kiện.
- `GET /gvhd/me/ncs` và chi tiết dành cho GVHD. `getMyNcsDetail` kiểm tra có phân công `DANG_HIEU_LUC` cho đúng cặp GVHD–NCS, thiếu quan hệ trả 403. NCS dùng `GET /gvhd/my-supervisors` để xem người hướng dẫn của mình.
- `phd.gvhd.accessible-ncs-ids` là lệnh nội bộ phục vụ [gateway tài liệu](../../backend/apps/api-gateway/src/document/document.controller.ts). Nó gom NCS từ phân công hiệu lực, đơn cần xác nhận, đơn do GVHD gửi hoặc có GVHD này là người được đề nghị thay thế. Phạm vi này rộng hơn danh sách được xem toàn bộ hồ sơ.
- `PATCH /gvhd/me` giới hạn ở `email` và `soDienThoai`. Với quyền quản lý có thể sửa thêm họ tên, ngày sinh, giới tính, học hàm/học vị, đơn vị, chuyên ngành và nước tốt nghiệp. Trường `donVi` khi PATCH nhận **ID đơn vị**. Hai route danh mục nhận `loai` để lọc `KHOA`, `BO_MON` hoặc `PHONG_BAN`.
- `PATCH /gvhd/:id/status` nhận `{"trangThai":false}` để vô hiệu hóa. Service ghi trạng thái và `GVHD_STATUS_UPDATE`, sau đó gọi `auth.set-active` nếu có tài khoản. Nếu RPC lỗi, đối chiếu cả hai nơi trước khi thử lại. Đổi trạng thái hồ sơ và kết thúc phân công là hai thao tác riêng.

## Nhập mới và cập nhật hàng loạt

`SupervisorService.importMany(actorId, rows, luuThat)` dùng chung logic cho hai bước. Gateway đọc trang tính đầu của `.xlsx` tối đa 2 MiB, 1–200 dòng. Hai tiêu đề bắt buộc là `Mã GV` và `Họ tên`. Cần điền cả chuyên ngành và nước tốt nghiệp để qua kiểm tra dữ liệu từng dòng. Nếu cung cấp đơn vị, dùng tên trong danh mục. Học vị bỏ trống được gán `TIEN_SI`, kể cả khi nhập lại hồ sơ cũ.

1. Xem trước trả tổng số dòng, `createCount`, `updateCount`, `newAccountCount`, `errorCount` và `rows[]`. Đối chiếu `hanhDong` là `TAO_MOI` hoặc `CAP_NHAT` theo `maGv`. Hồ sơ đã có được cập nhật theo mã, khác với nhập NCS vốn chặn MSHV đã có hồ sơ.
2. Gửi lại tệp khi xác nhận. Nếu còn lỗi, cả lô bị chặn. Service tạo tài khoản thiếu qua `auth.create-users`, tra lại `userId` rồi ghi hồ sơ và một nhật ký `GVHD_IMPORT` trong giao dịch PhD. Kết quả xác nhận là mảng các dòng được lưu. Nếu lỗi sau bước tạo tài khoản, đối chiếu tài khoản và hồ sơ theo `maGv` trước khi nhập lại.

## Định mức và phân công

| `hocHamHocVi` | `maxNcsChoPhep` |
|---|---:|
| `GIAO_SU` | 7 |
| `PHO_GIAO_SU` | 5 |
| `TIEN_SI_KHOA_HOC` | 5 |
| `TIEN_SI` | 3 |

`soNcsDangHuongDan` lưu tổng trọng số. Hướng dẫn chính cộng 1, đồng hướng dẫn cộng 0,5. Ví dụ một tiến sĩ có hai phân công chính và một đồng hướng dẫn đang dùng 2,5/3. Người này có thể nhận thêm một đồng hướng dẫn, nhưng không đủ định mức cho một phân công chính mới. Import và sửa hồ sơ đều chặn hạ định mức xuống dưới tải hiện tại.

Ví dụ `POST /gvhd/assignments` với ID hồ sơ và ID quyết định đã có.

```json
{
  "ncsId": "11111111-1111-4111-8111-111111111111",
  "gvhdId": "33333333-3333-4333-8333-333333333333",
  "vaiTro": "HUONG_DAN_CHINH",
  "quyetDinhId": "44444444-4444-4444-8444-444444444444"
}
```

`createAssignment` yêu cầu NCS `DANG_HOC` hoặc `GIA_HAN`, GVHD hoạt động và quyết định `PHAN_CONG_GVHD` hiệu lực của đúng NCS. Một NCS có tối đa một người chính và một người đồng hướng dẫn, không trùng người. Khi phân công trực tiếp, cùng quyết định có thể dùng tối đa hai lần cho hai vai trò và người khác nhau. Nếu đã có phân công bị hủy theo văn bản đó, phải chọn quyết định mới.

Service kiểm tra lại các ràng buộc trong giao dịch, cập nhật tải theo `version` của GVHD, tạo `PhanCongHuongDan` với `ngayBatDau` là ngày ký và ghi `ASSIGNMENT_CREATE`. Khi gặp 409 do dữ liệu thay đổi, tải lại `GET /gvhd/assignments?ncsId=…` và hồ sơ GVHD trước khi tiếp tục. Danh sách còn lọc theo `gvhdId`, `trangThai`.

### Kết thúc hoặc thay người chính

`PATCH /gvhd/assignments/:id/deactivate` nhận **ID phân công** và `lyDo`. Đơn ở `CHO_DUYET` hoặc `CHO_GVHD_XAC_NHAN` chặn thao tác. Khi hủy người chính, luôn gửi `gvhdChinhMoiId`.

| Tình huống | Dữ liệu thay thế | Kết quả trong giao dịch |
|---|---|---|
| Hủy đồng hướng dẫn | Chỉ cần lý do | Kết thúc phân công, giảm tải 0,5 |
| Nâng đồng hướng dẫn thành chính | `gvhdChinhMoiId` trỏ tới người đồng hướng dẫn | `PROMOTE` cập nhật dòng hiện tại, tăng thêm 0,5. Có thể giữ quyết định cũ hoặc truyền `quyetDinhMoiId` chưa dùng |
| Chọn người chính bên ngoài phân công hiện tại | `gvhdChinhMoiId` và `quyetDinhMoiId` mới chưa dùng | `CREATE` tạo dòng chính mới với trọng số 1 |

Người cũ được trừ tải và phân công cũ chuyển `DEACTIVATE`. Luồng [duyệt đơn đổi GVHD](change-request.md) thay đúng vai trò của phân công cũ, có quy tắc quyết định riêng.

## Kiểm tra hồi quy

- Xem trước tệp có GVHD đã tồn tại và học vị thấp hơn định mức đang dùng. Dòng phải báo lỗi, hồ sơ không thay đổi.
- Thử giao trùng vai trò, vượt tải và thêm người thứ ba. Đối chiếu tổng trọng số các phân công hiệu lực với trường lưu trên hồ sơ.
- Nâng người đồng hướng dẫn thành chính, kiểm tra còn một người chính, tải tăng đúng 0,5 và lịch sử `ASSIGNMENT_PROMOTE`. Thử thay bằng người đã đủ tải và xác minh giao dịch không để NCS mất người chính.
- Khi trường đổi định mức, sửa cả `importMany` lẫn `updateSupervisor`, rà soát hồ sơ hiện có và kiểm tra lại `createAssignment`, `deactivateAssignment` cùng nhánh đổi GVHD trong đơn.
