[← Tổng quan phd-service](phd.md)

# Quyết định (`decision`)

Lưu văn bản làm căn cứ cho nghiệp vụ khác và thực hiện một số thay đổi trạng thái học tập. Trước khi tạo quyết định, xác định loại nào có tác động ngay lên hồ sơ và tài khoản.

[Gateway](../../backend/apps/api-gateway/src/decision/decision.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/decision.dto.ts) · [Controller TCP](../../backend/apps/phd-service/src/decision/decision.controller.ts) · [Service](../../backend/apps/phd-service/src/decision/decision.service.ts)

## Tra cứu API

Các đường dẫn dùng tiền tố `/api/v1`. Cột quyền ghi điều kiện tại gateway ngoài xác thực chung.

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Đầu vào ngoài tham số đường dẫn |
|---|---|---|---|
| `POST /decisions` | `decision.create` | `phd.decision.create` | `CreateDecisionDto` |
| `GET /decisions` | `decision.read` | `phd.decision.list` | Query `ListDecisionQueryDto` |
| `GET /decisions/:id` | `decision.read` | `phd.decision.get` | — |
| `PATCH /decisions/:id/deactivate` | `decision.update` | `phd.decision.deactivate` | `DeactivateDecisionDto` |

## Tạo quyết định

Ví dụ `POST /decisions` sau khi tải bản PDF loại `QUYET_DINH` lên dịch vụ tài liệu.

```json
{
  "loai": "GIAO_DE_TAI",
  "soQuyetDinh": "123/QD-TEST",
  "ngayQuyetDinh": "2026-11-10",
  "ncsIds": ["11111111-1111-4111-8111-111111111111"],
  "fileId": "22222222-2222-4222-8222-222222222222"
}
```

1. `CreateDecisionDto` yêu cầu `fileId` dạng UUID, số văn bản dài 1–50 ký tự, ngày dạng `YYYY-MM-DD` và loại hợp lệ. [Hàm kiểm tra ngày ký](../../backend/apps/phd-service/src/helpers/validateData.util.ts) loại ngày không tồn tại hoặc sau hôm nay theo `Asia/Ho_Chi_Minh`.
2. `DecisionService.create` loại bỏ các ID trùng trong `ncsIds`, kiểm tra hồ sơ, trạng thái, ngày ký, số văn bản và loại tệp. Nếu có cùng loại và số thì phải cùng ngày ký. Nếu đã gắn cho một NCS được chọn, yêu cầu trả 409. Khóa duy nhất trong schema là `[loai, soQuyetDinh, ncsId]`.
3. Trong một giao dịch, service tạo một dòng `QuyetDinh` cho mỗi NCS, cập nhật hồ sơ nếu loại quyết định có tác động trực tiếp và ghi `TAO_QUYET_DINH`. Loại quyết định cho phép bỏ danh sách sẽ tạo một dòng `ncsId: null`. Quyết định dùng chung có thể không phù hợp với nghiệp vụ yêu cầu đúng NCS.
4. Kết quả là `{ quyetDinhs, canhBao }`. Chọn `quyetDinhs[i].id` theo `ncsId` để truyền cho nghiệp vụ tiếp theo. Sau khi ghi, service gọi `auth.set-active` nếu cần. `canhBao` có thể chứa thông tin thành công hoặc lỗi cần xử lý thủ công. Khi auth lỗi, quyết định vẫn đã được lưu.

**Lưu ý:** Kiểu dữ liệu khai báo ở `DecisionController.createDecision` phía TCP còn ghi `ncsId?`. Gateway chuyển nguyên payload và service đọc **`ncsIds` dạng mảng**. Khi sửa, đồng bộ cả ba vị trí và giữ kiểm thử nhiều NCS.

## Tác động theo loại văn bản

| Loại | Trạng thái đầu vào hoặc điều kiện | Tác động |
|---|---|---|
| `BAO_LUU` | `DANG_HOC`, `GIA_HAN` | Chuyển `BAO_LUU`, yêu cầu khóa tài khoản |
| `NGUNG_HOC`, `BUOC_THOI_HOC` | `DANG_HOC`, `GIA_HAN`, `BAO_LUU` | Chuyển sang trạng thái cùng tên, yêu cầu khóa tài khoản |
| `HOC_TIEP` | `BAO_LUU` | Chuyển `DANG_HOC`, yêu cầu mở lại tài khoản |
| `GIA_HAN` | `POST /decisions` trả 400 | Tạo hoặc chọn quyết định trong [duyệt đề nghị gia hạn](change-request.md) |
| `GIAO_DE_TAI` | Khi giao cần đúng NCS, quyết định chưa dùng | [Thesis](thesis.md) hoặc duyệt đổi đề tài mới ghi `DeTai` |
| `PHAN_CONG_GVHD` | Khi phân công cần đúng NCS | [Supervisor](supervisor.md) hoặc duyệt đổi GVHD ghi phân công và định mức |
| `CAN_CU_DUYET_MOC` | Khi duyệt cho phép dùng chung hoặc đúng NCS | [Progress](progress.md) gắn vào lần nộp được duyệt |
| `CONG_NHAN_TOT_NGHIEP` | Phải chọn NCS và mốc 9 đã khác `LOCKED` | [Xác nhận tốt nghiệp](graduation-assessment.md) kiểm tra đủ điều kiện trước khi đổi trạng thái |
| `THANH_LAP_TIEU_BAN`, `KHAC` | Theo kiểm tra chung | Lưu văn bản, giữ nguyên trạng thái học tập |

Các loại đổi trạng thái trực tiếp cần ít nhất một NCS. Ngày chuyển trạng thái lấy theo ngày ký, lý do lấy từ `ghiChu`. Danh sách lọc bằng `ncsId`, `soQuyetDinh`, `loai`, `trangThai` và hỗ trợ phân trang tùy chọn. Kết quả xếp ngày ký rồi ngày tạo giảm dần.

## Vô hiệu hóa và hoàn tác

Gửi `PATCH /decisions/:id/deactivate` với `{"lyDo":"Văn bản được ban hành thay thế"}`. Dùng ID dòng quyết định. Mỗi lần chỉ xử lý một dòng.

- Quyết định đã `DEACTIVATE` hoặc đã dùng để xác nhận tốt nghiệp bị chặn. Với loại không đổi trạng thái học tập hoặc không gắn NCS, service chỉ đổi trạng thái quyết định và nối lý do vào ghi chú. Đề tài, phân công hay mốc đã duyệt không tự bị hủy theo.
- Với quyết định đổi trạng thái, xử lý quyết định hiệu lực tạo sau trước, theo `createdAt`. Service tìm `TAO_QUYET_DINH` theo ID quyết định, so trạng thái hiện tại với `newValue` và kiểm tra đủ dữ liệu cũ. Nếu thiếu hoặc lệch, dừng để đối chiếu hồ sơ.
- Giao dịch khôi phục `trangThai`, `hanGiaHan`, `ngayChuyenTrangThai`, `lyDoChuyenTrangThai` và ghi `VO_HIEU_QUYET_DINH`. Kiểm tra lại trạng thái tài khoản và `canhBao` trong phản hồi `{ quyetDinh, canhBao }`.
- Đặc biệt, quyết định tạo ngay khi duyệt gia hạn ghi nhật ký `DE_NGHI_GIA_HAN_DUYET` cho đơn. Luồng hoàn tác tìm `TAO_QUYET_DINH` cho văn bản nên có thể từ chối do thiếu dữ liệu. Cần kiểm tra nhật ký thực tế trước khi xử lý.

## Kiểm tra hồi quy

- Tạo một số văn bản cho hai NCS, kiểm tra hai ID riêng. Gửi lại cho một người hoặc thay ngày ký phải nhận 409.
- Tạo bảo lưu, học tiếp rồi thử vô hiệu hóa bảo lưu trước. Hệ thống phải chặn cho đến khi xử lý quyết định mới hơn.
- Thử tạo quyết định tốt nghiệp khi mốc 9 còn khóa và khi vừa mở. Ở trường hợp thứ hai, NCS vẫn phải qua bước xét tốt nghiệp.
