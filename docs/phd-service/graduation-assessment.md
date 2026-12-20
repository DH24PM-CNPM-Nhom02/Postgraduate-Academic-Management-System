[← Tổng quan phd-service](phd.md)

# Xét và công nhận tốt nghiệp (`graduation-assessment`)

Giáo vụ ghi nhận ngoại ngữ và công nợ, kiểm tra điều kiện rồi xác nhận theo quyết định. Kết quả kiểm tra được tính lại từ dữ liệu hiện tại. Chỉ có bước xác nhận mới chuyển hồ sơ sang đã tốt nghiệp.

[Gateway](../../backend/apps/api-gateway/src/graduation/graduation.controller.ts) · [DTO](../../backend/lib/contracts/src/dto/graduation-assessment.dto.ts) · [Controller TCP](../../backend/apps/phd-service/src/graduation-assessment/graduation-assessment.controller.ts) · [Service](../../backend/apps/phd-service/src/graduation-assessment/graduation-assessment.service.ts)

## Tra cứu API

Các đường dẫn dùng tiền tố `/api/v1`. Cột quyền ghi điều kiện tại gateway ngoài xác thực chung.

| HTTP | Quyền hoặc phạm vi | Lệnh TCP | Đầu vào ngoài tham số đường dẫn |
|---|---|---|---|
| `PUT /graduation/ncs/:ncsId/ngoai-ngu` | `graduation.check` | `phd.graduation.assessment.ngoai_ngu` | `XacNhanNgoaiNguDto` |
| `PUT /graduation/ncs/:ncsId/cong-no` | `graduation.check` | `phd.graduation.assessment.cong_no` | `XacNhanCongNoDto` |
| `GET /graduation` | `graduation.check` | `phd.graduation.list` | Query `ListXetTotNghiepQueryDto` |
| `GET /graduation/graduated` | `graduation.check` + nhân viên | `phd.graduation.graduated` | — |
| `GET /graduation/graduated/export` | `graduation.check` + nhân viên | `phd.graduation.graduated` | — |
| `GET /graduation/me` | `milestone.read` + `NCS` | `phd.graduation.me` | — |
| `GET /graduation/ncs/:ncsId` | `graduation.check` | `phd.graduation.check` | — |
| `POST /graduation/confirm` | `graduation.check` | `phd.graduation.confirm` | `XacNhanTotNghiepDto` |
| `GET /graduation/ncs/:ncsId/quyet-dinh` | `graduation.check` | `phd.graduation.decisions` | — |

Trong bảng trên, nhân viên là `ADMIN` hoặc `GIAO_VU`. Hồ sơ xét `XetTotNghiep` có khóa duy nhất `ncsId`. Các lần cập nhật ngoại ngữ và công nợ cùng ghi vào dòng này bằng `upsert`.

## Từ danh sách xét đến kết quả từng điều kiện

`GET /graduation` chọn NCS đang học hoặc gia hạn, có ít nhất một tiến trình và tất cả tiến trình hiện có đã đạt. Sau đó service tính điều kiện, lọc `duDieuKien=true` hoặc `false` nếu được yêu cầu và mới phân trang trong bộ nhớ. Vì thế NCS còn mốc chưa đạt thường không có trong danh sách. Muốn biết lý do cho một hồ sơ cụ thể, dùng `GET /graduation/ncs/:ncsId`.

[`tinhKetQuaTotNghiep`](../../backend/apps/phd-service/src/graduation-assessment/confirm-graduation.ts) trả `duDieuKien` khi cả sáu kiểm tra đều đạt. Đọc `dieuKien[]` theo `ma`, `dat`, `ghiChu` và `fileId` nếu có. API chi tiết còn có `xacNhan.ngoaiNgu` và `xacNhan.congNo`. Giá trị `null` thể hiện chưa có xác nhận.

| Mã | Cách kiểm tra |
|---|---|
| `HOAN_THANH_MOC` | Số tiến trình `PASSED` bằng tổng số mốc trong danh mục và tổng lớn hơn 0 |
| `TRANG_THAI_HOC_TAP` | NCS ở `DANG_HOC` hoặc `GIA_HAN` |
| `THOI_HAN` | Ngày đạt mốc cuối không sau `hanBuocThoiHoc`. Nếu chưa đủ mốc hoặc thiếu `passedAt` cuối, dùng ngày hiện tại |
| `NGOAI_NGU` | `datNgoaiNgu = true` |
| `CONG_NO` | `khongConCongNo = true` |
| `DE_NGHI_CHO_DUYET` | Không có đơn `CHO_DUYET`. Truy vấn hiện chưa đếm `CHO_GVHD_XAC_NHAN` |

Một hồ sơ đạt mốc cuối đúng hạn vẫn có thể đủ điều kiện khi giáo vụ xét sau ngày giới hạn. Trường `daDuyetTotNghiep` biểu thị đã xác nhận trước đó. Đừng dùng riêng `duDieuKien` để suy ra một người đã tốt nghiệp.

## Xác nhận ngoại ngữ và tài chính

| API PUT theo NCS | Ví dụ body | Loại tệp nếu đính kèm `fileId` |
|---|---|---|
| `/graduation/ncs/:ncsId/ngoai-ngu` | `{"dat":true,"chuanDauRa":"B2","ngayCongNhanNgoaiNgu":"2026-10-15"}` | `MINH_CHUNG_NGOAI_NGU` |
| `/graduation/ncs/:ncsId/cong-no` | `{"khongConCongNo":true,"ghiChu":"Đã đối chiếu"}` | `MINH_CHUNG_CONG_NO` |

Ví dụ dùng B2 để minh họa dữ liệu nhập. Mã yêu cầu có tên chuẩn và ngày công nhận khi `dat=true`. Khi `dat=false`, tên chuẩn và ngày công nhận được đặt lại về `null`. Cả hai API lưu người xác nhận từ token và thời điểm xử lý. Service khóa dòng NCS, kiểm tra lại điều kiện trước khi ghi và chặn sửa nếu NCS đã `DA_TOT_NGHIEP` hoặc hồ sơ xét đã `DA_DUYET`.

## Công nhận theo lô

1. Tạo [quyết định](decision.md) loại `CONG_NHAN_TOT_NGHIEP` khi mốc 9 đã mở. Dùng `GET /graduation/ncs/:ncsId/quyet-dinh` để lấy quyết định còn hiệu lực, đúng NCS, chưa gắn kết quả đã duyệt.
2. Gửi `POST /graduation/confirm` với `danhSach` không rỗng. Mỗi NCS và mỗi ID quyết định chỉ xuất hiện một lần. `ngayTotNghiep` mặc định bằng ngày ký nếu bỏ trống.

```json
{
  "danhSach": [
    {
      "ncsId": "11111111-1111-4111-8111-111111111111",
      "quyetDinhId": "99999999-9999-4999-8999-999999999999",
      "ngayBaoVeCapTruong": "2026-11-05",
      "ngayTotNghiep": "2026-11-20",
      "soHieuBang": "TEST-001",
      "ngayCapBang": "2026-12-01"
    }
  ]
}
```

3. `xacNhanTotNghiep` kiểm tra từng cặp NCS và quyết định, rồi tính lại sáu điều kiện trước giao dịch. Nếu có người đã tốt nghiệp hoặc chưa đủ điều kiện, trả 400 với `chiTiet[]` kèm `lyDo`, không ghi một phần lô.
4. Trong giao dịch, `updateMany` chỉ chuyển NCS còn ở trạng thái được xét sang `DA_TOT_NGHIEP`. Nếu không khớp, trả 409 và hoàn tác lô. Service lưu `XetTotNghiep.trangThai = DA_DUYET`, ngày hiệu lực, thời điểm thao tác, người duyệt, quyết định, thông tin bằng và tên GVHD đang phụ trách. Nhật ký là `XAC_NHAN_TOT_NGHIEP` cho từng hồ sơ.
5. Sau giao dịch, service gửi thông báo tới NCS và GVHD. Kết quả `ketQua[]` gồm `ncsId`, `mshv`, `quyetDinhId` và `ngayTotNghiep`. Nếu bổ sung điều kiện có thể thay đổi đồng thời, xem xét kiểm tra lại điều kiện đó khi chốt. Bước ghi hiện chỉ ràng buộc trực tiếp trạng thái học tập của NCS.

## Hồ sơ lưu trữ và kiểm tra hồi quy

- `GET /graduation/graduated` đọc NCS `DA_TOT_NGHIEP`. Ưu tiên tên GVHD đã lưu lúc xác nhận, dùng phân công hiện hành nếu dữ liệu cũ chưa có danh sách tên. [Xuất Excel](../../backend/apps/api-gateway/src/graduation/graduation-excel.ts) dùng cùng danh sách và quyền.
- `GET /graduation/me` trả `{"data":null}` nếu tài khoản chưa có hồ sơ NCS đã tốt nghiệp. Khi có, `data` có thêm `quyetDinhFileId` nếu quyết định đúng loại và hồ sơ xét đã duyệt.
- Thử lô hai người, một người còn công nợ. Kiểm tra cả hai chưa bị chuyển trạng thái. Sau khi sửa điều kiện, xác nhận lại và đối chiếu hai nhật ký, ngày hiệu lực với ngày thao tác.
- Kiểm tra chặn sửa xác nhận, sửa hồ sơ NCS và vô hiệu hóa quyết định đã dùng. Thử xem kho lưu trữ bằng tài khoản NCS và xem hồ sơ cá nhân bằng tài khoản giáo vụ để kiểm tra giới hạn vai trò.
