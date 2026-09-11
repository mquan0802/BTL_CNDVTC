# Đợt 4 — Hoàn thiện

**Thời lượng:** Tuần 13 đến tuần 15 · **Khối lượng:** ~28 ngày công · **Số gói:** 7
**Tổng quan và quy ước:** [phan-cong-tong-quan.md](2026-09-02-phan-cong-tong-quan.md)
**Đặc tả nguồn:** [design spec](../specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md) — Mục 7.13, 11, 13, 15

---

## Mục tiêu của đợt

Ba tuần cuối chia làm hai phần không cân nhau:

- **Hai tính năng còn lại** — chốt sổ và xuất bảng kê. Cả hai đều **cắt được** theo Mục 14 của đặc tả và đứng đầu danh sách cắt nếu tiến độ căng.
- **Phần còn lại là chuẩn bị bảo vệ** — đo hiệu năng, rà soát bảo mật, chạy đủ bảy kịch bản demo, và viết báo cáo. Phần này **không cắt được** vì nó chính là thứ được chấm.

**Phân bổ thời gian đề nghị.** Tuần 13 làm tính năng, tuần 14 làm kiểm thử và đo đạc, **tuần 15 chỉ dành cho demo và báo cáo, không viết mã mới**. Mã viết ở tuần cuối là mã chưa ai kiểm thử và là nguồn rủi ro lớn nhất cho buổi bảo vệ.

### Quyết định cần đưa ra ngay đầu đợt

Nhìn tình trạng thực tế cuối Đợt 3 rồi quyết luôn: có làm G4-1 và G4-2 không. Quyết sớm thì hai người rảnh ra để lo phần demo và báo cáo. Quyết muộn ở tuần 14 thì vừa không xong tính năng vừa không kịp chuẩn bị.

---

## Làn Backend

### G4-1 · Chốt sổ nhóm — **cắt được, ưu tiên cắt số 4**

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G1-5, G1-6, G2-5 |
| **Chặn** | G4-4 |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Nhóm ngắn hạn như một chuyến du lịch khác nhóm dài hạn như ở trọ chung: tới lúc nào đó nó *kết thúc*. Gói này cho phép chủ nhóm chốt sổ và sinh một bản tổng kết bất biến.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/closures/**`

**Giao diện công khai.**

```
POST /groups/:id/close     [OWNER]   -> sinh GROUP_CLOSURE, nhóm chuyển sang chỉ-đọc
POST /groups/:id/reopen    [OWNER]   -> mở lại khi phát sinh chi phí muộn
GET  /groups/:id/closure             -> bản tổng kết bất biến
```

**Quy tắc phải thực thi.** QT-21 — chỉ chốt sổ được khi **mọi số dư trong nhóm bằng 0**; nhóm đã chốt sổ là **chỉ-đọc**.

**Nội dung bản tổng kết** (Mục 7.13): tổng chi tiêu, chi tiêu theo danh mục, mức đóng góp của từng người, và danh sách các lần thanh toán. Bản tổng kết **bất biến tại thời điểm chốt** — nghĩa là lưu giá trị đã tính chứ không tính lại mỗi lần đọc. Đây là ngoại lệ duy nhất so với nguyên tắc "không lưu số dư" ở Mục 6.1, và lý do là chủ ý: bản chốt sổ ghi lại *trạng thái tại một thời điểm*, không phải trạng thái hiện tại.

**Phạm vi của "chỉ-đọc".** Nhóm đã chốt sổ: không thêm được khoản chi mới, không tạo được thanh toán, không sửa được gì — **nhưng vẫn xem được toàn bộ lịch sử**. Cách cài đặt gọn nhất là bổ sung vào `assertGroupWritable` của G1-3 (đã có sẵn từ Đợt 1) thay vì rải kiểm tra khắp nơi.

**Mở lại nhóm.** Chủ nhóm mở lại được nếu phát sinh chi phí muộn. Bản tổng kết cũ **giữ nguyên, không xóa** — nó là bản ghi lịch sử. Chốt sổ lần sau sinh bản tổng kết mới.

**Kiểm thử bắt buộc.**

- Chốt sổ khi còn số dư khác 0 → bị từ chối
- Nhóm đã chốt sổ: tạo khoản chi → bị từ chối; đọc lịch sử → vẫn được
- Mở lại rồi chốt lại → có hai bản tổng kết, bản cũ không bị sửa
- Bản tổng kết không đổi khi dữ liệu nhóm thay đổi sau lúc chốt
- `MEMBER` thường chốt sổ → 403

**Xong khi.**

- [ ] Năm ca kiểm thử trên xanh
- [ ] Chốt sổ và mở lại đều sinh `LEDGER_ENTRY`
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G4-2 · Xuất bảng kê CSV và PDF — **cắt được, ưu tiên cắt số 3**

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | G2-4, G1-5 |
| **Chặn** | G4-4 |
| **Ước lượng** | 5 ngày công |

**Mục tiêu.** Xuất danh sách khoản chi và bảng số dư ra tệp CSV để mở bằng Excel, và PDF để chia sẻ trong nhóm chat.

**Phạm vi file (sở hữu độc quyền).** `backend/src/modules/exports/**`

**Giao diện công khai.**

```
POST /groups/:id/exports   { format: 'CSV' | 'PDF', filter: ExpenseFilter, include: [...] }
     -> { jobId }             hoặc trả thẳng file nếu tập dữ liệu nhỏ
GET  /exports/:jobId                -> trạng thái và liên kết tải
```

**Yêu cầu quan trọng nhất** (Mục 7.13). **Phạm vi xuất theo đúng bộ lọc đang áp dụng ở Mục 7.11.** Nhờ vậy xuất được cả bảng kê một chuyến đi lẫn bảng kê cả năm. Cụ thể: tái dùng `ExpenseSearchService.streamAll` của G2-4, không viết truy vấn mới. Viết truy vấn mới nghĩa là hai chỗ lọc dữ liệu và chúng sẽ lệch nhau.

**Ba điểm kỹ thuật cần chú ý:**

1. **CSV với tiếng Việt.** Excel trên Windows đọc CSV theo bảng mã hệ thống nếu không có BOM. Phải ghi BOM UTF-8 ở đầu tệp, nếu không tên khoản chi tiếng Việt sẽ hiện thành ký tự lạ — và đây là thứ giảng viên sẽ nhìn thấy đầu tiên.
2. **Tiền trong CSV.** Ghi số nguyên trần không có dấu phân cách nghìn, để Excel nhận đúng là số. Định dạng hiển thị là việc của người mở tệp.
3. **PDF có tiếng Việt.** Nhúng phông chữ có đủ dấu tiếng Việt. Phông mặc định của phần lớn thư viện PDF không có, và lỗi biểu hiện ra dưới dạng ô vuông hoặc chữ mất dấu.

**Xuất bất đồng bộ hay đồng bộ.** Với 500 khoản chi thì đồng bộ vẫn kịp. Nếu chọn bất đồng bộ qua hàng đợi của G3-3 thì được thêm một ví dụ dùng hàng đợi để đưa vào báo cáo — nhưng đó là lựa chọn, không bắt buộc.

**Kiểm thử bắt buộc.**

- Xuất CSV với bộ lọc → số dòng và tổng tiền khớp đúng kết quả của `GET /groups/:id/expenses/search` với cùng bộ lọc
- CSV mở bằng Excel hiển thị đúng tiếng Việt — **kiểm thủ công, ghi lại bằng ảnh chụp màn hình**
- PDF hiển thị đúng tiếng Việt có dấu
- Tiền trong CSV là số nguyên trần, Excel nhận là số chứ không phải chuỗi
- Người ngoài nhóm gọi endpoint xuất → 403
- Liên kết tải không đoán được và có hạn dùng

**Xong khi.**

- [ ] Sáu ca kiểm thử trên xanh
- [ ] Đã mở thử tệp CSV bằng Excel thật và tệp PDF bằng trình đọc thật
- [ ] Tái dùng `streamAll` của G2-4, không có truy vấn lọc thứ hai
- [ ] Đã cập nhật decorator Swagger (`@ApiOperation`/`@ApiResponse`) cho endpoint mới

---

### G4-3 · Hiệu năng, giám sát và ghi log

| | |
|---|---|
| **Làn** | Backend |
| **Phụ thuộc** | Toàn bộ backend |
| **Chặn** | G4-7 (báo cáo cần số liệu) |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Đo và chứng minh các yêu cầu phi chức năng ở Mục 11 của đặc tả. Đây là gói biến những câu như "API đọc phản hồi dưới 500ms" từ mong muốn thành số liệu đưa được vào báo cáo.

**Phạm vi file (sở hữu độc quyền).** `backend/test/performance/**`, `docs/superpowers/specs/performance-report.md`, và các chỉnh sửa nhỏ về index và cache trong module người khác — **phải hỏi chủ sở hữu gói trước khi sửa**

**Nội dung.**

- Dựng dữ liệu ở đúng quy mô yêu cầu: **nhóm 20 thành viên và 500 khoản chi**.
- Đo phân vị 95 của các endpoint đọc chính: danh sách nhóm, danh sách khoản chi, tìm kiếm có lọc, số dư, gợi ý thanh toán, thống kê theo danh mục, nhật ký nhóm.
- So với số liệu nền đã ghi ở G2-13 để thấy diễn biến qua các đợt.
- Endpoint nào vượt 500ms thì tìm nguyên nhân bằng `EXPLAIN ANALYZE`, thêm index hoặc chỉnh cache. **Không được** đối phó bằng cách thêm cột số dư — Mục 6.1 cấm rõ điều này.
- Kiểm tra bộ nhớ đệm số dư: tỷ lệ trúng đệm, và xác nhận đệm được vô hiệu đúng lúc.
- Kiểm tra ghi log theo Mục 11: log có cấu trúc dạng JSON kèm mã truy vết cho mỗi request; có log riêng cho mọi thao tác tài chính và mọi webhook nhận được.
- Endpoint kiểm tra sức khỏe cho cả API và worker; số liệu độ dài hàng đợi và số job thất bại.

**Kiểm thử bắt buộc.**

- Bộ đo chạy được bằng một lệnh và in ra bảng phân vị 95 cho từng endpoint
- Grep toàn bộ log sau một lần chạy đầy đủ → **không tìm thấy** chuỗi access token, refresh token, số tài khoản ngân hàng hay chữ ký HMAC
- Mọi dòng log đều có mã truy vết
- Endpoint sức khỏe của API và của worker đều trả đúng trạng thái

**Xong khi.**

- [ ] Bốn ca kiểm thử trên xanh
- [ ] `performance-report.md` có bảng số liệu đầy đủ, sẵn sàng chép vào báo cáo
- [ ] Endpoint nào chưa đạt 500ms thì đã ghi rõ nguyên nhân và biện pháp đã làm
- [ ] Không có trường nhạy cảm nào lọt vào log

---

## Làn Mobile

### G4-4 · Chốt sổ và xuất bảng kê (giao diện)

| | |
|---|---|
| **Làn** | Mobile |
| **Phụ thuộc** | G4-1, G4-2, G2-10 |
| **Chặn** | Không |
| **Ước lượng** | 5 ngày công |
| **Ghi chú** | Cắt cùng lúc với G4-1 và G4-2 |

**Mục tiêu.** Giao diện cho hai tính năng cuối, cộng một lượt rà soát trải nghiệm toàn ứng dụng.

**Phạm vi file (sở hữu độc quyền).** `mobile/lib/features/closure/**`, `mobile/lib/features/export/**`

**Nội dung.**

- Nút chốt sổ trong màn hình cài đặt nhóm, chỉ hiện với chủ nhóm và chỉ bật khi mọi số dư bằng 0. Chưa cân bằng thì hiện rõ còn ai lệch bao nhiêu, thay vì chỉ vô hiệu nút.
- Màn hình bản tổng kết: tổng chi tiêu, biểu đồ theo danh mục, đóng góp từng người, danh sách thanh toán. Có nút chia sẻ.
- Nhóm đã chốt sổ hiển thị huy hiệu rõ ràng, ẩn mọi nút tạo và sửa.
- Xuất bảng kê từ màn hình tìm kiếm: giữ nguyên bộ lọc đang áp, chọn định dạng, tải xuống rồi mở bằng ứng dụng hệ thống hoặc chia sẻ.

**Lượt rà soát trải nghiệm cuối** (phần còn lại của gói, khoảng 2 ngày công):

- Mọi màn hình đều có trạng thái đang tải, trạng thái rỗng và trạng thái lỗi tử tế — không màn hình trắng, không vòng xoay vô tận.
- Mọi thông báo lỗi đều bằng tiếng Việt và nói được người dùng nên làm gì tiếp, không hiện mã lỗi trần.
- Đi hết một vòng ứng dụng trên thiết bị thật, ghi lại mọi chỗ vướng, sửa những chỗ sửa được trong nửa giờ.

**Xong khi.**

- [ ] Chốt sổ và xuất bảng kê chạy được đầu-cuối trên thiết bị thật
- [ ] Tệp CSV xuất từ điện thoại mở được bằng ứng dụng bảng tính trên chính điện thoại đó
- [ ] Đã đi hết một vòng ứng dụng và ghi lại danh sách vướng mắc kèm trạng thái xử lý
- [ ] `flutter analyze` sạch trên toàn dự án

---

## Làn Kiểm thử và Tài liệu

### G4-5 · Rà soát bảo mật

| | |
|---|---|
| **Làn** | Kiểm thử |
| **Phụ thuộc** | Toàn bộ hệ thống |
| **Chặn** | Cổng nghiệm thu |
| **Ước lượng** | 2 ngày công |

**Mục tiêu.** Rà một lượt các yêu cầu bảo mật ở Mục 11 trước khi bảo vệ. Gói này không viết tính năng, chỉ tìm lỗ hổng.

**Phạm vi file (sở hữu độc quyền).** `backend/test/security/**`, `docs/superpowers/specs/security-review.md`

**Danh mục rà soát.**

**Kiểm quyền theo nhóm** — đặc tả yêu cầu "kiểm tra quyền theo nhóm ở **mọi** endpoint". Liệt kê toàn bộ route của backend, đánh dấu route nào có `GroupMemberGuard` hoặc `GroupOwnerGuard`, và giải trình từng route không có. Với mỗi route có `:groupId`, viết một ca: người ngoài nhóm gọi → mong đợi 403.

**Rò rỉ dữ liệu giữa người dùng** — nhãn nhóm, danh sách nhóm, thống kê, hồ sơ, thông báo, nhật ký. A không được thấy bất cứ thứ gì của B mà B chưa chia sẻ.

**Token** — access token 15 phút, refresh token 7 ngày; xoay vòng hoạt động; đăng xuất thu hồi phía máy chủ; token đã thu hồi không dùng lại được; token của người dùng bị khóa mất hiệu lực ngay.

**Webhook** — sai chữ ký bị từ chối; phát lại bị từ chối; khóa chống trùng hoạt động. Chạy lại bộ của G3-11 và xác nhận vẫn xanh.

**Ghi log** — không có token, số tài khoản, chữ ký nào trong log. Đây là kiểm chồng với G4-3, cố ý làm hai lần.

**Bất biến tài chính** — không endpoint nào sửa được nhật ký; không endpoint nào của admin ghi vào bảng tài chính; khoản chi `LOCKED` không sửa được bằng **bất kỳ đường nào**, kể cả đường ngoại tuyến gửi lên.

**Xong khi.**

- [ ] Bảng liệt kê toàn bộ route kèm cột kiểm quyền đã hoàn thành, mọi ngoại lệ đều có giải trình
- [ ] Mỗi mục trong danh mục trên có ít nhất một ca kiểm thử tự động
- [ ] Lỗ hổng tìm được đã mở issue và đã sửa hoặc đã ghi rõ lý do không sửa
- [ ] `security-review.md` viết xong, dùng được làm một mục trong báo cáo

---

### G4-6 · Bảy kịch bản demo và dữ liệu trình diễn

| | |
|---|---|
| **Làn** | Kiểm thử |
| **Phụ thuộc** | Toàn bộ hệ thống |
| **Chặn** | Buổi bảo vệ |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Chuẩn bị và **chạy thử đầy đủ** bảy kịch bản demo ở Tầng 3 Mục 13 của đặc tả. Đặc tả yêu cầu chạy lại đầy đủ trước buổi bảo vệ — gói này biến yêu cầu đó thành việc có người chịu trách nhiệm.

**Phạm vi file (sở hữu độc quyền).** `docs/demo/**`, và bổ sung vào `backend/src/database/seeds/**` (phối hợp với người giữ G0-6)

**Bảy kịch bản, mỗi kịch bản một tệp trong `docs/demo/`** gồm: dữ liệu cần có trước, các bước bấm theo thứ tự, kết quả mong đợi ở từng bước, và phương án dự phòng nếu bước đó hỏng.

1. Nhóm du lịch 4 người, 6 khoản chi với đủ 4 kiểu chia, cân bằng công nợ bằng gợi ý tối ưu.
2. Nhóm ở trọ với chi tiêu định kỳ tiền điện cần xác nhận số tiền.
3. Thanh toán qua webhook thành công, và thanh toán chuyển thiếu tiền.
4. Webhook sai chữ ký và webhook lặp lại — chứng minh phòng vệ hoạt động.
5. Thử sửa khoản chi đã khóa, dùng bút toán điều chỉnh để sửa sai.
6. Nhóm 3 người, A trả 90.000 chia đều nên B và C mỗi người nợ 30.000. A tạo yêu cầu thanh toán 30.000 tới B; B quét mã QR trả; webhook về; số dư B về đúng 0. Thử cho A đòi tiếp B khi đã hết nợ — bị từ chối kèm giải thích.
7. **Bật chế độ máy bay, tạo hai khoản chi, tắt chế độ máy bay và cho cả lớp thấy chúng tự đồng bộ lên máy chủ.**

**Về kịch bản 7.** Đặc tả gọi đây là kịch bản gây ấn tượng nhất và đúng trọng tâm môn Lập trình di động. Nó cũng là kịch bản dễ hỏng nhất vì phụ thuộc mạng thật của phòng học. Cần: chạy thử ít nhất ba lần ở ba điều kiện mạng khác nhau, và chuẩn bị video quay sẵn làm phương án dự phòng.

**Phương án dự phòng chung.** Mỗi kịch bản ghi rõ làm gì khi hỏng giữa chừng. Ví dụ kịch bản 3: webhook không về thì chuyển ngay sang xác nhận thủ công và nói rõ đây là đường lui đã thiết kế sẵn — biến sự cố thành điểm trình bày thay vì lúng túng.

**Dữ liệu trình diễn.** Mở rộng seed của G0-6 sao cho `npm run seed` dựng đủ dữ liệu cho cả bảy kịch bản. Không được nhập tay trong buổi demo.

**Xong khi.**

- [ ] Bảy tệp kịch bản viết xong, mỗi tệp có các bước, kết quả mong đợi và phương án dự phòng
- [ ] Cả bảy kịch bản đã chạy thử đầy đủ **trên thiết bị thật**, ghi lại kết quả từng lần
- [ ] Kịch bản 7 đã chạy thử ba lần ở ba điều kiện mạng khác nhau
- [ ] Có video quay sẵn cho kịch bản 3, 4 và 7 làm phương án dự phòng
- [ ] `npm run seed` dựng đủ dữ liệu cho cả bảy kịch bản

---

### G4-7 · Báo cáo và tài liệu

| | |
|---|---|
| **Làn** | Tài liệu |
| **Phụ thuộc** | G4-3, G4-5, G4-6 |
| **Chặn** | Buổi bảo vệ |
| **Ước lượng** | 4 ngày công |

**Mục tiêu.** Viết báo cáo đồ án và hoàn thiện tài liệu kho mã.

**Phạm vi file (sở hữu độc quyền).** `docs/report/**`, `README.md`

**Nội dung báo cáo — bám theo cấu trúc của đặc tả thiết kế**, vì đặc tả đã sắp xếp sẵn theo trình tự hợp lý:

- Vấn đề và mục tiêu; phạm vi.
- **Bảy quyết định thiết kế cốt lõi ở Mục 4, mỗi quyết định kèm lý do.** Đây là phần thể hiện tư duy thiết kế rõ nhất, nên viết kỹ.
- Mô hình dữ liệu — dùng sơ đồ quan hệ thực tế từ `schema.md` của G0-1, không dùng mô hình khái niệm.
- **Lõi nghiệp vụ:** công thức số dư, quy tắc phân bổ đồng lẻ, bốn kiểu chia, và thuật toán tối ưu thanh toán.
- **Về thuật toán netting, trình bày trung thực đặc tính của nó** (Mục 6.5): thuật toán tham lam cho ra tối đa n−1 giao dịch với nhóm n người, so với tối đa n(n−1)/2 nếu trả theo từng cặp; bài toán tìm số giao dịch tối thiểu tuyệt đối là NP-hard, quy về bài toán phân hoạch tập hợp; nên đây là **thuật toán xấp xỉ, không phải tối ưu tuyệt đối**. Đặc tả ghi rõ: trình bày trung thực điểm này thể hiện hiểu biết thuật toán tốt hơn là tuyên bố "tối ưu".
- **Cách xử lý tiền** — vì sao dùng `decimal(20,0)` chứ không dùng số thực, vì sao truyền qua API dưới dạng chuỗi, vì sao tính bằng `BigInt`. Kèm ca kiểm thử đối chứng với số lớn hơn 2^53 để chứng minh.
- Kiến trúc hệ thống và nguyên tắc phân module.
- **Ba lớp phòng vệ của webhook** — chữ ký, dấu thời gian, khóa chống trùng.
- **Hoạt động ngoại tuyến** — dẫn lại tài liệu quyết định ở G2-12, gồm cả cách xử lý xung đột.
- Chiến lược kiểm thử ba tầng, kèm số ca thực tế và ảnh chụp CI xanh.
- Số liệu hiệu năng từ `performance-report.md` của G4-3.
- Rà soát bảo mật từ `security-review.md` của G4-5.
- **Hướng phát triển** — chép từ Mục 15 của đặc tả: nhận diện hóa đơn bằng AI, trợ lý AI, hỗ trợ thành viên chưa có tài khoản, cấn trừ xuyên nhóm, đa tiền tệ, cổng thanh toán thật, tách `notifications` thành service độc lập. Đặc tả ghi rõ ở Mục 14 rằng các tính năng AI phải đưa **dứt khoát** vào chương này và **không viết code** — nêu chúng như định hướng là đúng, sa đà vào làm là rủi ro.

**Cập nhật `README.md`.** Bản hiện tại mô tả kho mã lúc mới có bộ khung. Cập nhật lại: các module đã có, cách chạy đầy đủ gồm cả worker và cổng thanh toán giả, cách chạy seed, cách chạy từng loại kiểm thử.

**Xong khi.**

- [ ] Báo cáo viết xong, đủ các mục trên
- [ ] Sơ đồ trong báo cáo phản ánh hệ thống **đã xây**, không phải hệ thống đã thiết kế ban đầu — nếu có chỗ lệch, ghi rõ đã đổi gì và vì sao
- [ ] `README.md` khớp với kho mã ở trạng thái cuối
- [ ] Cả nhóm đã đọc và duyệt bản báo cáo

---

## Cổng nghiệm thu cuối cùng

Đây là danh sách kiểm tra cho buổi bảo vệ.

**Về mã nguồn và kiểm thử:**

- [ ] Toàn bộ kiểm thử Tầng 1 và Tầng 2 **xanh trên CI**, không có ca nào bị bỏ qua
- [ ] Property test 1.000 nhóm vẫn xanh
- [ ] Tổng số dư mọi nhóm trong dữ liệu demo bằng 0, kiểm bằng truy vấn SQL trực tiếp
- [ ] Không có cột số dư trong lược đồ; không có bảng gợi ý thanh toán; nhật ký không có API sửa hoặc xóa
- [ ] Không có trường nhạy cảm nào trong log

**Về sản phẩm:**

- [ ] Ứng dụng cài và chạy được trên **ít nhất hai thiết bị Android thật khác nhau**
- [ ] `docker compose up` cộng `npm run seed` dựng lại toàn bộ hệ thống trên máy sạch
- [ ] Đăng nhập demo bằng email và mật khẩu hoạt động, không cần mạng vào được Google
- [ ] Bảy kịch bản demo đều chạy được, có video dự phòng cho ba kịch bản rủi ro nhất

**Về tài liệu:**

- [ ] Báo cáo hoàn chỉnh
- [ ] Đặc tả thiết kế đã cập nhật phần quyết định mở ở Mục 7.14
- [ ] `README.md` khớp thực tế
- [ ] Số liệu hiệu năng và kết quả rà soát bảo mật đã có trong báo cáo

**Về buổi bảo vệ:**

- [ ] Đã chạy thử toàn bộ buổi demo ít nhất một lần từ đầu tới cuối, bấm giờ
- [ ] Mỗi người biết mình trình bày phần nào
- [ ] Đã chuẩn bị câu trả lời cho ba câu hỏi gần như chắc chắn sẽ được hỏi: vì sao không lưu số dư; thuật toán netting có tối ưu tuyệt đối không; xử lý xung đột ngoại tuyến thế nào
