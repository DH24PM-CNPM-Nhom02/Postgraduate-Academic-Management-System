[← Tổng quan phd-service](phd.md)

# Tiến trình, minh chứng và phiếu nhận xét (`progress`)

Theo dõi từng mốc của NCS từ lúc mở đến lúc đạt. Khi xử lý lỗi, phân biệt mốc trong danh mục, tiến trình cá nhân, lần nộp và phiếu nhận xét.

[Gateway](../../backend/apps/api-gateway/src/progress/progress.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/progress.dto.ts) · [Controller TCP](../../backend/apps/phd-service/src/progress/progress.controller.ts) · [Service](../../backend/apps/phd-service/src/progress/progress.service.ts)

## Tra cứu API

Các đường dẫn dùng tiền tố `/api/v1`. Cột quyền ghi điều kiện tại gateway ngoài xác thực chung.

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Đầu vào ngoài tham số đường dẫn |
|---|---|---|---|
| `POST /progress/milestones/:thuTu/submit` | `milestone.submit` | `phd.progress.submit` | `SubmitMilestoneDto` |
| `GET /progress/me` | `milestone.read` | `phd.progress.my` | — |
| `GET /progress/pending` | `milestone.approve` | `phd.progress.pending` | Query `ListPendingMilestonesQueryDto` |
| `GET /progress/ncs/:ncsId` | `milestone.approve` | `phd.progress.ncs` | — |
| `POST /progress/reviews/:tienTrinhId/approve` | `milestone.approve` | `phd.progress.approve` | `ApproveMilestoneDto` |
| `POST /progress/reviews/:tienTrinhId/reject` | `milestone.reject` | `phd.progress.reject` | `RejectMilestoneDto` |
| `POST /progress/evidences/:minhChungId/evaluations` | `milestone.approve` | `phd.evaluation.create` | `CreateEvaluationDto` |
| `PATCH /progress/evidences/:minhChungId/evaluations/:phieuId` | `milestone.approve` | `phd.evaluation.update` | `UpdateEvaluationDto` |
| `DELETE /progress/evidences/:minhChungId/evaluations/:phieuId` | `milestone.approve` | `phd.evaluation.delete` | — |
| `GET /progress/evidences/:minhChungId/evaluations` | `milestone.approve` | `phd.evaluation.list` | — |
| `PATCH /progress/milestones/:tienTrinhId/plan-deadline` | `milestone.approve` | `phd.progress.plan-deadline` | `SetPlanDeadlineDto` |

## Phân biệt các ID trước khi gọi API

| Lấy từ đâu | Dùng cho thao tác nào |
|---|---|
| `tienTrinhs[i].moc.thuTu` | NCS nộp theo số thứ tự 2–9. `mocId` là khóa của danh mục chung. |
| `tienTrinhs[i].id` hoặc `id` trong hàng chờ | `tienTrinhId` để duyệt, từ chối hoặc đặt hạn cho mốc của một NCS |
| `minhChungMoiNhat.id` trong hàng chờ | `minhChungId` để quản lý phiếu của đúng lần nộp |
| `phieus[i].id` | `phieuId` để sửa hoặc xóa một phiếu thuộc lần nộp đã chọn |

`GET /progress/me` và `GET /progress/ncs/:ncsId` trả `{ ncs, hanCuaNcs, tienTrinhs }`. Mỗi tiến trình có thông tin mốc, hạn, cờ `coTheNop` và `minhChungs` xếp theo lần nộp tăng dần. `GET /progress/pending?thuTu=2&page=1&limit=20` trả hàng chờ theo thời điểm nộp, kèm lần nộp mới nhất. Bộ lọc `thuTu` nhận 1–9.

## Vòng đời một mốc

![alt text](image-1.png)

[Nhập hồ sơ](ncs.md) tạo mốc 1 đã đạt, mốc 2 mở và các mốc còn lại khóa. Ngoài vòng đời trên, [duyệt đổi đề tài](change-request.md) có thể đặt lại một số mốc đã đạt.

### Ví dụ duyệt tiểu luận tổng quan

1. **NCS kiểm tra trước khi tải PDF.** Hồ sơ phải `DANG_HOC` hoặc `GIA_HAN`, chưa vượt `hanBuocThoiHoc`, có đề tài `HIEU_LUC` và ít nhất một phân công `DANG_HIEU_LUC`. Mốc phải `UNLOCKED` hoặc `REJECTED`. `coTheNop` chỉ xét trạng thái học, hạn tối đa và trạng thái mốc. Kiểm tra thêm đề tài và GVHD để tránh tải tệp rồi bị từ chối.
2. **NCS nộp.** Tải PDF loại `MINH_CHUNG_MOC` rồi gửi `POST /progress/milestones/2/submit` với `{"fileId":"66666666-6666-4666-8666-666666666666","ghiChu":"Bản đã chỉnh sửa"}`. `nopMinhChung` kiểm tra tệp chưa dùng, tăng `version`, chuyển sang `PENDING_REVIEW` và tạo `MinhChungMoc` với `lanNop` tăng một. Phản hồi là lần nộp mới.
3. **Giáo vụ nhập phiếu.** Lấy `minhChungMoiNhat.id` từ hàng chờ. Gửi ba lần `POST /progress/evidences/:minhChungId/evaluations` cho ba người chấm. Ví dụ một phiếu là `{"tenNguoiCham":"Người chấm A","diem":8,"nhanXet":"Đạt yêu cầu"}`. Mỗi lần trả `{ phieu, tongHop }`. Đọc lại danh sách trả `{ phieus, tongHop }`.
4. **Giáo vụ duyệt.** Gửi `POST /progress/reviews/:tienTrinhId/approve` với `{"quyetDinhId":"77777777-7777-4777-8777-777777777777"}`. Quyết định phải thuộc `CAN_CU_DUYET_MOC`, còn hiệu lực, đúng NCS hoặc dùng chung. Service kiểm tra trạng thái học và hạn tối đa, cập nhật tiến trình cùng minh chứng, ghi `MILESTONE_APPROVE` và mở mốc kế nếu đang khóa.
5. **Nếu cần làm lại**, thay bước duyệt bằng `POST /progress/reviews/:tienTrinhId/reject` với `{"lyDo":"Cần bổ sung phần phương pháp"}`. Cả mốc và lần nộp chuyển `REJECTED`, có nhật ký `MILESTONE_REJECT`. NCS nộp file mới, giữ lịch sử lần trước.

Ví dụ kết quả duyệt với điểm 7, 8 và 9 khi mốc 3 đang khóa. `mocKeTiep` là `null` nếu không có mốc được mở thêm.

```json
{
  "tienTrinhId": "88888888-8888-4888-8888-888888888888",
  "trangThai": "PASSED",
  "diemTrungBinh": 8,
  "mocKeTiep": 3
}
```

## Quy tắc phiếu nhận xét

- Chỉ thao tác trên mốc `yeuCauDiem` khi cả tiến trình và minh chứng ở `PENDING_REVIEW`. Các thao tác thêm, sửa, xóa và duyệt sử dụng chung `TienTrinhNcs.version`. Lệnh cập nhật kèm phiên bản cũ phải khớp một dòng. Nếu không, trả 409 và cần đọc lại dữ liệu.
- Điểm từ 0 đến 10, tối đa một chữ số thập phân. Khi thêm/sửa từ hai phiếu trở lên, chênh lệch cao nhất và thấp nhất không quá 3 điểm, mỗi điểm cách điểm trung bình của các phiếu còn lại không quá 2 điểm (Này code theo quy chế của trường). Vi phạm sẽ làm giao dịch thất bại.
- `tongHopPhieu` tính trên `deletedAt: null`, làm tròn trung bình hai chữ số thập phân. Mốc 2, 4 và 5 cần đúng ba phiếu và trung bình từ 7. Thêm phiếu thứ tư hoặc duyệt dữ liệu cũ thừa phiếu trả `400 PHIEU_VUOT_TOI_DA`. Điểm thấp khiến thao tác duyệt thất bại, giáo vụ phải chủ động từ chối.
- Trùng tên và đơn vị sau chuẩn hóa trả `409 PHIEU_TRUNG_NGUOI_CHAM`. Chỉ cần gửi `xacNhanTrung: true` sau khi xác minh là hai người khác nhau nhưng mà trùng tên. PDF tùy chọn phải loại `PHIEU_NHAN_XET`. Trùng `fileId` trả `409 PHIEU_TRUNG_FILE`.
- Khi PATCH, bỏ `fileId` để giữ nguyên, gửi `null` để gỡ hoặc UUID mới để thay. DELETE đánh dấu `deletedAt` và `xoaBoiId`, không xóa PDF. Phiếu xóa mềm còn giữ `fileId` nên ràng buộc duy nhất vẫn chặn dùng lại file đó. Các thao tác ghi `EVALUATION_CREATE`, `EVALUATION_UPDATE`, `EVALUATION_DELETE`.
- **Lưu ý**: Tên người chấm và đơn vị của người chấm đang được nhập tay, không liên kết với GVHD trong trường, vì có thể người chấm là người ngoài trường, nếu có cải thiện thì nghiên cứu kỹ về quy chế và thực tế để có thể cho phép giáo vụ chọn người chấm từ danh sách GVHD hoặc nhập tay thì hợp lý hơn.

## Danh mục mốc và cách tính hạn

Bảng dưới dựa trên [seed](../../backend/apps/phd-service/prisma/seed.ts) và [DeadlineService](../../backend/apps/phd-service/src/progress/deadline.service.ts). Gọi `H` là `hanGiaHan ?? hanChinhQuy`. Khi chẩn đoán môi trường đang chạy, so sánh cả dữ liệu `MocHan` trong DB với seed.

| Thứ tự | Mốc | Chấm điểm | Hạn dùng để tính |
|---:|---|---|---|
| 1 | Nhập học | Không | Đạt khi tạo hồ sơ |
| 2 | Tiểu luận tổng quan | Có | Nhập học + 6 tháng |
| 3 | Đề cương chi tiết | Không | Nhập học + 6 tháng |
| 4 | Chuyên đề 1 | Có | H − 3 tháng. Hạn mềm đăng ký là nhập học + 12 tháng |
| 5 | Chuyên đề 2 | Có | H − 3 tháng |
| 6 | Bảo vệ giữa kỳ | Không | Khi chưa đạt, bổ sung kỳ báo cáo gần nhất 30/06 hoặc 31/12 |
| 7 | Seminar cuối khóa | Không | H − 3 tháng |
| 8 | Bảo vệ cấp Bộ môn | Không | H − 3 tháng cho việc nộp hồ sơ |
| 9 | Bảo vệ cấp Trường và Phản biện kín | Không | Từ ngày đạt mốc 8, có hạn 60 ngày làm việc gửi phản biện và 12 tháng bảo vệ |

`tinhHanCacMoc` bỏ qua hạn chưa có ngày gốc, chặn từng hạn ở `hanBuocThoiHoc`, lấy hạn cứng sớm nhất và ưu tiên `hanKeHoach` nếu có. [Ngày làm việc](../../backend/apps/phd-service/src/helpers/date.util.ts) loại thứ Bảy và Chủ nhật, chưa trừ ngày lễ. Hạn kế hoạch dùng `YYYY-MM-DD` hoặc `null` để xóa. Không thể sửa mốc đã đạt, đặt trước ngày nhập học, trong quá khứ hoặc sau hạn cứng/hạn tối đa.

Cờ `SAP_HET_HAN` ứng với 0–30 ngày còn lại. `QUA_HAN` của một mốc là thông tin cảnh báo. `nopMinhChung` kiểm tra hạn tối đa của hồ sơ, nên một mốc trễ kế hoạch vẫn có thể được nộp.

``Bổ sung``: phần này có 1 phần mở rộng là đặt hạn kế hoạch cho mốc trong [Hạn kế hoạch](../../backend/apps/phd-service/src/progress/deadline.service.ts)

### Lịch nhắc tự động

[PhdCronService](../../backend/apps/phd-service/src/cron/phd-cron.service.ts) dùng lịch theo múi giờ tiến trình. Kiểm tra múi giờ container nếu giờ gửi lệch. Các tác vụ lọc NCS `DANG_HOC` hoặc `GIA_HAN`.

| Lịch | Người nhận và điều kiện |
|---|---|
| 06:00 mỗi ngày | NCS và GVHD khi còn đúng 30, 15 hoặc 7 ngày tới hạn hiệu lực của mốc chưa đạt |
| 06:00 ngày 01/06 và 01/12 | NCS chưa đạt mốc 6 và GVHD, nhắc hạn báo cáo cuối tháng |
| 06:00 thứ Hai | NCS, GVHD và giáo vụ nếu còn 1–180 ngày tới hạn đào tạo tối đa |

## Kiểm tra hồi quy và thay quy định

- Thử nộp khi thiếu đề tài, sau khi có cả đề tài và GVHD, rồi thử lại khi đang chờ. Kiểm tra số lần nộp chỉ tăng ở lần thành công.
- Nhập hai phiếu và thử duyệt, thêm phiếu thứ ba, thử phiếu thứ tư. Xóa mềm một phiếu rồi kiểm tra số lượng, trung bình và khả năng thêm lại bằng tệp khác.
- Thử sửa phiếu đồng thời với duyệt. Đọc lại `version`, trạng thái, điểm đã lưu và lịch sử. Thử mốc 9 khi chưa có ngày đạt mốc 8.
- Nếu thay số mốc, rà soát `NcsService.layDanhSachMoc`, seed, giới hạn ở gateway/DTO, `MOC_GIOI_HAN_PHIEU`, điều kiện đổi đề tài, gia hạn và quyết định tốt nghiệp. Cần bổ sung dữ liệu tiến trình cho hồ sơ cũ. Chỉ sửa seed sẽ để các NCS hiện hữu thiếu mốc.
