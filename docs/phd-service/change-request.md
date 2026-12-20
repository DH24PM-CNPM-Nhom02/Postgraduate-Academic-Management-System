[← Tổng quan phd-service](phd.md)

# Đề nghị điều chỉnh (`change-request`)

Quản lý đổi đề tài, đổi người hướng dẫn và gia hạn. Xác định loại đơn và người gửi trước khi chọn bước xử lý tiếp theo. Hai đơn cùng loại có thể đi qua các bước khác nhau.

[Gateway](../../backend/apps/api-gateway/src/change-request/change-request.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/change-request.dto.ts) · [Controller TCP](../../backend/apps/phd-service/src/change-request/change-request.controller.ts) · [Service](../../backend/apps/phd-service/src/change-request/change-request.service.ts)

## Tra cứu API

Các đường dẫn dùng tiền tố `/api/v1`. Cột quyền ghi điều kiện tại gateway ngoài xác thực chung.

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Đầu vào ngoài tham số đường dẫn |
|---|---|---|---|
| `POST /change-request` | `changerequest.create` | `phd.change-request.create` | `CreateChangeRequestDto` |
| `GET /change-request` | `changerequest.read` | `phd.change-request.list` | Query `ListDeNghiQuery` |
| `GET /change-request/:id` | `changerequest.read` | `phd.change-request.detail` | — |
| `PATCH /change-request/:id/cancel` | `changerequest.cancel` | `phd.change-request.cancel` | — |
| `PATCH /change-request/:id/supervisor-review` | `changerequest.supervisor_review` | `phd.change-request.supervisor-review` | `SupervisorReviewDeNghiDto` |
| `PATCH /change-request/:id/reject` | `changerequest.review` | `phd.change-request.reject` | `RejectDeNghiDto` |
| `PATCH /change-request/:id/approve` | `changerequest.review` | `phd.change-request.approve` | `ApproveDeNghiDto` |

## Chọn quy trình theo người gửi

Mỗi đơn là một `DeNghiDieuChinh`. Gateway lấy `userId` từ JWT. NCS gửi cho chính mình có thể bỏ `ncsId`. GVHD gửi thay phải truyền `ncsId` và có phân công hiệu lực với hồ sơ đó. NCS phải ở `DANG_HOC` hoặc `GIA_HAN`. Khi tạo, service kiểm tra xem NCS đã có đơn ở một trong hai trạng thái chờ hay chưa, bất kể loại đơn. Nếu có, trả 409.

| `loai` | Người gửi | Trường riêng khi tạo | Trạng thái đầu | Quyết định khi duyệt |
|---|---|---|---|---|
| `DOI_DE_TAI` | NCS | `tenDeTaiMoi` | `CHO_GVHD_XAC_NHAN` | `GIAO_DE_TAI` |
| `DOI_DE_TAI` | GVHD | `ncsId`, `tenDeTaiMoi` | `CHO_DUYET` | `GIAO_DE_TAI` |
| `DOI_GVHD` | NCS hoặc GVHD | `phanCongCuId`, `gvhdMoiId`, thêm `ncsId` nếu gửi thay | `CHO_DUYET` | `PHAN_CONG_GVHD` |
| `GIA_HAN` | Chỉ NCS | `soThangGiaHan`, `fileId` | `CHO_GVHD_XAC_NHAN` | `GIA_HAN` |

Mọi đơn cần `loai` và `lyDo`. Nếu có file đính kèm, `kiemTraFile` gọi `document.get`, chỉ chấp nhận `DON_TU` hoặc `MINH_CHUNG_MOC` và chặn dùng lại tệp của đơn đang chờ hoặc đã duyệt. Khi GVHD tải đơn thay, dùng loại `DON_TU` và truyền `ncsId` của NCS đã chọn ở bước tải tệp. Phân biệt `fileId` của đơn với `fileId` của bản quyết định khi duyệt.

![alt text](image-2.png)

Với đơn cần xác nhận, service tạo một `XacNhanGvhdDeNghi` cho mỗi GVHD đang phụ trách. Khóa duy nhất là `[deNghiId, gvhdId]`. `dongY: null` nghĩa là chưa phản hồi. `supervisor-review` nhận `{"dongY":true,"nhanXet":"Đồng ý với kế hoạch"}`. GVHD phải thuộc danh sách và chỉ được phản hồi một lần. Một người từ chối là đủ để kết thúc đơn. Nếu đơn bị kẹt, kiểm tra các dòng chưa trả lời và liên kết tài khoản của từng GVHD.

**Phân biệt duyệt, từ chối và hủy.** `duyet` chỉ nhận `CHO_DUYET`. Trong mã hiện tại, `tuChoi` cho phép giáo vụ từ chối ở cả hai trạng thái chờ với `lyDoTuChoi`. `huyDeNghi` cho phép người gửi hoặc chính NCS của đơn hủy ở cả hai trạng thái chờ nếu qua kiểm tra quyền gateway.

## Quy tắc từng loại và dữ liệu thay đổi

### Đổi đề tài

Cần đề tài hiện tại còn hiệu lực và tên mới khác sau chuẩn hóa. Nếu mốc 8 đã ở `PENDING_REVIEW`, `REJECTED` hoặc `PASSED`, cần `batKhaKhang: true` và nên nêu rõ trong lý do (tại vì theo quy định 655 của trường là nếu không đạt được điều kiện đổi đề tài như: chưa tới mốc 8,... mà muốn đổi đề tài thì nó sẽ là trường hợp bất khả kháng). Hàm `kiemTraDoiDeTai` kiểm tra trạng thái đã qua bước mở mốc, kể cả lần nộp chưa đạt.

Khi duyệt, truyền `quyetDinhId`. Service dùng chung [khóa và kiểm tra quyết định](../../backend/apps/phd-service/src/thesis/thesis-decision.ts) với giao đề tài. Dòng cũ chuyển `DA_THAY_THE`, dòng mới có `HIEU_LUC`. Phản hồi có `deTaiCuId`, `deTaiMoiId` và `mocDaDatLai`.

`resetTuMoc` tùy chọn, chỉ nhận số nguyên 2–7 cho nhánh này. `datLaiTienTrinh` xử lý từ mốc được chọn đến cuối, từ chối minh chứng đang chờ, xóa thời điểm nộp/đạt trên tiến trình và tăng `version`. Mốc đầu chỉ mở nếu mốc liền trước đã đạt, các mốc sau bị khóa. Lịch sử nộp cũ vẫn còn. Nếu bỏ trường này, giữ tiến trình hiện tại.

### Đổi GVHD

`phanCongCuId` trỏ đến phân công đang hiệu lực của NCS. `gvhdMoiId` phải là người đang hoạt động, khác người cũ và chưa phụ trách NCS. Hạn gửi là `(hanGiaHan ?? hanChinhQuy)` trừ 12 tháng. Quá hạn cần `batKhaKhang: true`. Hàm hiện so sánh cả thời điểm với ngày chốt, nên cần kiểm thử ngay trong ngày cuối.

Khi duyệt, chọn `quyetDinhId` chưa từng dùng cho bất kỳ phân công nào của NCS này. Service kiểm tra lại tải, chuyển trọng số từ người cũ sang người mới, kết thúc phân công cũ và tạo phân công mới cùng vai trò, trọng số, lấy ngày ký làm ngày chuyển. Kiểm tra cả hai hồ sơ [GVHD](supervisor.md) và hai ID `phanCongCuId`, `phanCongMoiId` trong kết quả.

### Gia hạn

Ví dụ NCS gửi `POST /change-request` với tệp báo cáo đã tải lên.

```json
{
  "loai": "GIA_HAN",
  "lyDo": "Cần thêm thời gian hoàn thành đợt khảo sát cuối",
  "soThangGiaHan": 6,
  "fileId": "66666666-6666-4666-8666-666666666666"
}
```

- `kiemTraGiaHan` yêu cầu đã đạt mốc 2 và có GVHD hiệu lực. Hạn nộp là ngày cách hạn hiện tại hai tháng, tính cả ngày chốt. `batKhaKhang` không bỏ qua điều kiện này.
- Số tháng mỗi lần là số nguyên 1–24. Cộng các đơn gia hạn `DA_DUYET` trước đó, tổng tối đa 24 tháng. Nếu tổng bằng 0 nhưng hồ sơ đã có `hanGiaHan`, mã ước tính số tháng từ chênh lệch với `hanChinhQuy`.
- `hanMoiDeNghi` bằng hạn hiện tại cộng số tháng xin thêm, không được vượt `hanBuocThoiHoc`. Ví dụ hạn hiện tại 30/09/2027 thì hạn gửi là 30/07/2027. Gia hạn 6 tháng đưa hạn mới tới 30/03/2028 nếu còn đủ thời gian.
- Sau khi tất cả GVHD đồng ý, giáo vụ chọn `quyetDinhId` hợp lệ hoặc gửi `soQuyetDinh` và `ngayQuyetDinh` để tạo ngay trong giao dịch. Tệp `QUYET_DINH` và `ghiChu` tùy chọn ở nhánh tạo trực tiếp này. Kết quả cập nhật NCS sang `GIA_HAN` và lưu `hanGiaHan`.

### Kiểm tra chung khi duyệt

Quyết định có sẵn phải đúng loại, đúng NCS, còn `HIEU_LUC`, chưa dùng theo quy tắc của từng nhánh và ngày ký từ ngày gửi đơn trở đi. Với quyết định gia hạn nhập trực tiếp, service kiểm tra cả số, loại và ngày ký. `updateMany` kèm điều kiện `CHO_DUYET` bảo vệ bước chốt đơn. Nếu người khác đã xử lý, giao dịch thất bại với 409. Khi thành công, kết quả chứa `deNghi` cùng các trường của nhánh đã áp dụng.

## Danh sách, chi tiết và kiểm tra hồi quy

`GET /change-request` nhận `loai`, `trangThai`, `ncsId`, `page`, `limit`. Mặc định trang 1, 20 dòng, tối đa 100. Kết quả `{ data, total, page, limit }` không có `totalPages`. NCS thấy đơn của mình. GVHD thấy đơn mình gửi, đơn của NCS đang phụ trách và đơn có mình trong danh sách xác nhận. Chi tiết trả `isOwner`, `nguoiDeNghi` và `nguoiDuyet`. Người duyệt có thể rỗng nếu chưa xử lý hoặc tra auth thất bại.

- Dùng hai GVHD xác nhận lần lượt. Sau người đầu, đơn vẫn chờ. Sau người thứ hai, kiểm tra chuyển bước. Thử từ chối và hủy trên đơn khác.
- Thử ngày chốt gia hạn và ngày kế tiếp, tổng 24 và 25 tháng, quyết định ký trước ngày gửi. Đảm bảo đơn lỗi không đổi hạn hồ sơ.
- Duyệt đổi đề tài với `resetTuMoc: 4`, kiểm tra mốc 3, mốc 4, lịch sử nộp và mốc 5–9. Thử đổi GVHD khi người mới vừa đủ tải.
- Xem [bộ test đề nghị](../../backend/apps/phd-service/src/change-request/change-request-extension.spec.ts). Khi thêm loại mới, rà soát enum Prisma, DTO, phạm vi người gửi, các nhánh tạo/duyệt, nhật ký và mẫu thông báo.
