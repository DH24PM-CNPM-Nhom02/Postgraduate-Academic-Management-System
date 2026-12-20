[← Tổng quan phd-service](phd.md)

# Giao và hủy đề tài (`thesis`)

Dùng module này để giao đề tài cho NCS chưa có đề tài hiệu lực, hủy giao hoặc xem lịch sử. Khi thay đề tài theo đơn được duyệt, xem [đề nghị điều chỉnh](change-request.md).

[Gateway](../../backend/apps/api-gateway/src/thesis/thesis.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/thesis.dto.ts) · [Controller TCP](../../backend/apps/phd-service/src/thesis/thesis.controller.ts) · [Service](../../backend/apps/phd-service/src/thesis/thesis.service.ts)

## Tra cứu API

Các đường dẫn dùng tiền tố `/api/v1`. Cột quyền ghi điều kiện tại gateway ngoài xác thực chung.

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Đầu vào ngoài tham số đường dẫn |
|---|---|---|---|
| `POST /thesis` | `assignment.create` | `phd.thesis.assign` | `AssignThesisDto` |
| `PATCH /thesis/:id/deactivate` | `assignment.update` | `phd.thesis.deactivate` | `DeactivateThesisAssignmentDto` |
| `GET /thesis` | `assignment.read` | `phd.thesis.list` | Query `ThesisListQueryDto` |
| `POST /thesis/export` | `assignment.read` | `phd.thesis.list` | `ExportExcelDto` |
| `GET /thesis/ncs/me` | `thesis_change.create` | `phd.thesis.ncs-me` | — |
| `GET /thesis/admin/:ncsId` | `assignment.read` | `phd.thesis.detail` | — |

## Giao đề tài lần đầu

Ví dụ `POST /thesis` sau khi tạo [quyết định](decision.md) cho NCS. Endpoint dùng nhóm quyền `assignment.*`. Riêng trang đề tài cá nhân yêu cầu `thesis_change.create`.

```json
{
  "ncsId": "11111111-1111-4111-8111-111111111111",
  "quyetDinhId": "55555555-5555-4555-8555-555555555555",
  "tenDeTai": "Đánh giá khả năng chịu hạn của các giống lúa"
}
```

1. `ThesisService.assign` cắt khoảng trắng, chặn tên rỗng. DTO giới hạn 500 ký tự. Trong giao dịch, service khóa dòng quyết định rồi khóa dòng NCS bằng `FOR UPDATE`.
2. NCS phải `DANG_HOC` hoặc `GIA_HAN`. Quyết định phải loại `GIAO_DE_TAI`, còn `HIEU_LUC` và gắn đúng NCS. [`assertUnusedThesisDecision`](../../backend/apps/phd-service/src/thesis/thesis-decision.ts) đếm mọi `DeTai` đã gắn quyết định, kể cả đề tài bị hủy hoặc thay thế.
3. Đã có đề tài hiệu lực hoặc đề nghị `CHO_DUYET` thì trả 409. Bước giao có thể thực hiện trước khi phân công GVHD. [Nộp minh chứng](progress.md) mới yêu cầu đồng thời cả hai.
4. Service tạo `DeTai` ở `HIEU_LUC`, ghi `THESIS_ASSIGN`, trả bản ghi đề tài và gửi thông báo cho NCS cùng các GVHD đang phụ trách có tài khoản.

## Hủy, đổi và đọc lịch sử

| Thao tác | Cách thực hiện | Dữ liệu sau xử lý |
|---|---|---|
| Hủy giao | `PATCH /thesis/:id/deactivate` với ID **đề tài** và `{"lyDo":"Giao nhầm hồ sơ"}` | Đề tài chuyển `DA_HUY`, có `ngayKetThuc` và nhật ký `THESIS_CANCEL` |
| Thay thế | Duyệt đơn `DOI_DE_TAI` với quyết định mới | Đề tài cũ thành `DA_THAY_THE`, tạo dòng `HIEU_LUC` mới và có thể đặt lại tiến trình |
| Xem chi tiết | `GET /thesis/admin/:ncsId` hoặc `GET /thesis/ncs/me` | Trả `deTais`, `phanCongs`, `deTaiHienTai`, `phanCongsHienTai` và `trangThaiHocTap` |

Hủy chỉ áp dụng cho đề tài hiệu lực của NCS đang học hoặc gia hạn. Service khóa đề tài cùng hồ sơ liên quan và kiểm tra đề nghị đang chờ. Cả giao và hủy trực tiếp chỉ tìm `CHO_DUYET`, trong khi [hủy phân công](supervisor.md) kiểm tra thêm `CHO_GVHD_XAC_NHAN`. Khi cần thống nhất hai nghiệp vụ, hãy bổ sung kiểm thử cho từng trạng thái trước khi thay điều kiện.

Lưu ý khi sửa thông báo. `assign` gửi sau giao dịch, còn `deactivate` đang gọi `thongBao.gui` bên trong giao dịch. Khi xử lý lỗi gửi thông báo hoặc lỗi commit, đối chiếu lại dữ liệu đã lưu và nhật ký.

### Hiểu đúng danh sách

`GET /thesis` trả **một dòng cho mỗi NCS** với phân trang tùy chọn. Lọc `khoaHocId` theo khóa, `gvhdId` theo phân công còn hiệu lực. `POST /thesis/export` nhận ID hồ sơ NCS vì [gateway Excel](../../backend/apps/api-gateway/src/thesis/thesis-excel.ts) xuất theo các dòng này.

- `CHUA_GIAO` là giá trị suy ra khi không có đề tài `HIEU_LUC`. Một hồ sơ từng bị hủy vẫn có thể thuộc nhóm này.
- Lọc `DA_THAY_THE` hoặc `DA_HUY` tìm NCS có ít nhất một bản ghi lịch sử khớp. `trangThaiDeTai` lại mô tả đề tài hiện tại, nên vẫn có thể là `HIEU_LUC`. Đọc `deTais[]` để hiển thị đúng lần thay thế hoặc hủy.

## Kiểm tra hồi quy

- Giao, hủy rồi giao lại cùng tên bằng quyết định cũ phải trả 409. Quyết định mới đúng NCS phải dùng được. Xem [test dùng lại quyết định](../../backend/apps/phd-service/src/thesis/thesis-decision.spec.ts).
- Cho hai yêu cầu giao cùng NCS chạy đồng thời. Kiểm tra chỉ một đề tài còn hiệu lực và chỉ một nhật ký giao thành công.
- Sau khi đổi đề tài, lọc `DA_THAY_THE` và kiểm tra cả tên cũ trong lịch sử lẫn tên mới ở `deTaiHienTai`. Khi sửa quy tắc dùng lại quyết định, kiểm tra cả `ThesisService.assign` và `ChangeRequestService.kiemTraQuyetDinh`.
