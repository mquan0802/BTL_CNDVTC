# Đối chiếu mã task cũ sang mã mới

Mã task trong sheet phân việc đã đánh lại theo thứ tự phân hệ (`01.1`, `01.2`, …).
Mã cũ (`G1-6.1`, `G3-2.4`, …) vẫn còn trong cột **Mã cũ** của sheet, và còn nằm rải rác
trong `docs/superpowers/specs/`, `docs/superpowers/plans/`, comment mã nguồn và **tên nhánh git**
(`feature/g1-6-settlements`, `origin/G2-3`, …). Bảng này để tra ngược.

| Mã cũ | Mã mới | Phân hệ | Tên công việc |
|---|---|---|---|
| `DMO-1` | `18.21` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Thiết bị] Chuẩn bị điện thoại thật, cáp kết nối trình chiếu và mạng hotspot dự phòng |
| `DMO-2` | `18.22` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Tổng duyệt] Chạy thử trực tiếp toàn bộ kịch bản demo chính với backend staging/production |
| `DMO-3` | `18.23` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Dự phòng] Kiểm tra tính sẵn sàng của video quay sẵn và kịch bản ứng phó sự cố mạng |
| `DOC-1` | `18.9` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Biên tập] Soạn thảo và chuẩn hóa format báo cáo Word theo mẫu quy định của môn học |
| `DOC-2` | `18.10` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Hình ảnh] Chèn ảnh chụp giao diện di động thực tế và sơ đồ kiến trúc hệ thống rõ nét |
| `DOC-3` | `18.11` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Nội dung] Tổng hợp ma trận đóng góp thành viên, bảng phân công và minh chứng kết quả |
| `FIN-1` | `18.24` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Mã nguồn] Dọn dẹp repo, đóng gói mã nguồn Backend, Frontend Mobile và database seed |
| `FIN-2` | `18.25` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Nộp bài] Kiểm tra link nộp bài tập lớn trên hệ thống LMS/Email theo hạn chót |
| `FIN-3` | `18.26` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Hậu cần] Kiểm tra máy tính mang đi thi, đầu chuyển HDMI/VGA và tài khoản demo |
| `G1-1.1` | `01.1` | 01. XÁC THỰC VÀ PHIÊN ĐĂNG NHẬP | [CRUD] Xây dựng API POST /auth/login, POST /auth/refresh, POST /auth/logout |
| `G1-1.2` | `01.2` | 01. XÁC THỰC VÀ PHIÊN ĐĂNG NHẬP | [Logic] Xử lý Refresh Token Rotation và thu hồi token cũ khi làm mới |
| `G1-1.3` | `01.3` | 01. XÁC THỰC VÀ PHIÊN ĐĂNG NHẬP | [Logic] Xây dựng API POST /auth/logout-all thu hồi token trên mọi thiết bị |
| `G1-1.4` | `01.4` | 01. XÁC THỰC VÀ PHIÊN ĐĂNG NHẬP | [Bảo mật] Kiểm soát biến DEMO_LOGIN_ENABLED (404 khi tắt) và lọc sạch token khỏi log |
| `G1-1.5` | `01.5` | 01. XÁC THỰC VÀ PHIÊN ĐĂNG NHẬP | [Test] Viết test kiểm tra token hết hạn (401), xoay vòng và logout-all |
| `G1-10.1` | `03.14` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [UI] form tạo nhóm( Yêu cầu validate các trường ở UI - validate sẽ xem entity be valida... |
| `G1-10.2` | `03.15` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [UI] Thiết kế màn hình danh sách nhóm kèm trạng thái loading và empty state |
| `G1-10.3` | `03.16` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [UI] Thiết kế màn hình chi tiết nhóm và tab hiển thị dòng thời gian nhật ký của nhóm |
| `G1-10.4` | `03.17` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [Tích hợp] Kết nối gọi API backend thật, phân trang nhật ký |
| `G1-11.1` | `05.11` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [UI] Màn hình tạo, sửa khoản chi, danh sách khoản chi |
| `G1-11.2` | `05.12` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [Widget] Xây dựng 4 widget chia tiền kèm xem trước số tiền tương ứng từng người |
| `G1-11.3` | `05.13` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [Validation] Khóa nút lưu và báo lỗi khi tổng % != 100% hoặc tổng tiền lệch |
| `G1-11.4` | `05.14` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [Logic] Thuật toán làm tròn chia tiền lẻ (gán phần dư còn lại cho người trả) |
| `G1-11.5` | `05.15` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [UI/Logic] Ẩn nút chỉnh sửa khi những trường liên quan đến số dư khi khoản chi ở trạng ... |
| `G1-12.1` | `06.11` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [UI] Màn hình hiển thị số dư từng cá nhân và tổng quan công nợ nhóm |
| `G1-12.2` | `06.12` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [UI/Logic] Hiển thị gợi ý chuyển tiền rút gọn (A nợ B, B nợ C → A trả C) |
| `G1-12.3` | `06.13` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [UI] Tạo form yêu cầu thanh toán và giao diện xác nhận nợ giữa hai thành viên |
| `G1-13.1` | `06.14` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [Logic] Thêm cột settlements.actual_amount, số dư dùng COALESCE(actual_amount, amount) |
| `G1-13.2` | `06.15` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [UI] Màn chi tiết settlement, nơi duy nhất thực hiện thao tác lên một thanh toán |
| `G1-2.1` | `02.1` | 02. HỒ SƠ NGƯỜI DÙNG VÀ TÀI KHOẢN NHẬN TIỀN | [CRUD] Xây dựng API GET /users/:id che thông tin nhạy cảm (email, số tài khoản) |
| `G1-2.2` | `02.2` | 02. HỒ SƠ NGƯỜI DÙNG VÀ TÀI KHOẢN NHẬN TIỀN | [CRUD] Xây dựng API PATCH /users/me chặn thay đổi email hoặc user id |
| `G1-2.3` | `02.3` | 02. HỒ SƠ NGƯỜI DÙNG VÀ TÀI KHOẢN NHẬN TIỀN | [Logic] Lưu tài khoản nhận tiền và bảo đảm không in số tài khoản ra log |
| `G1-2.4` | `02.4` | 02. HỒ SƠ NGƯỜI DÙNG VÀ TÀI KHOẢN NHẬN TIỀN | [Test] Viết test xác thực chặn sửa email/id và bảo mật dữ liệu cá nhân |
| `G1-2.5` | `02.5` | 02. HỒ SƠ NGƯỜI DÙNG VÀ TÀI KHOẢN NHẬN TIỀN | [UI] Thiết kế màn hình xem và cập nhật hồ sơ cá nhân (Avatar, Tên hiển thị, Số điện thoại) |
| `G1-2.6` | `02.6` | 02. HỒ SƠ NGƯỜI DÙNG VÀ TÀI KHOẢN NHẬN TIỀN | [UI/Logic] Thiết lập thông tin tài khoản ngân hàng nhận tiền và mã QR thanh toán cá nhân |
| `G1-2.7` | `02.7` | 02. HỒ SƠ NGƯỜI DÙNG VÀ TÀI KHOẢN NHẬN TIỀN | [Tích hợp] Kết nối API GET /users/:id và PATCH /users/me, validate khóa trường email/ID |
| `G1-2.8` | `02.8` | 02. HỒ SƠ NGƯỜI DÙNG VÀ TÀI KHOẢN NHẬN TIỀN | [Test] Viết widget test màn hình hồ sơ và kiểm thử cập nhật thông tin thành công |
| `G1-3.1` | `03.1` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [CRUD] Xây dựng API tạo nhóm, lấy chi tiết GET /groups/:id và sửa nhóm PATCH /groups/:id |
| `G1-3.2` | `03.2` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [Phân quyền] Chặn người ngoài nhóm (403), chỉ OWNER mới có quyền PATCH thông tin nhóm |
| `G1-3.3` | `03.3` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [Logic] Xóa thành viên & lưu trữ nhóm (chặn thao tác nếu số dư khác 0) |
| `G1-3.4` | `03.4` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [Logic] Bỏ lưu trữ nhóm về trạng thái hoạt động & bảo lưu lịch sử người rời nhóm |
| `G1-3.5` | `03.5` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [Test] Viết test kiểm tra DELETE /groups/:id trả 404/405 và các ca số dư tầng 2 |
| `G1-4.1` | `05.1` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [CRUD] Xây dựng API POST/PATCH /groups/:id/expenses tạo và điều chỉnh khoản chi |
| `G1-4.2` | `05.2` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [Logic] Thuật toán tính toán cho 4 kiểu chia (đều, phần trăm, số phần, số tiền cụ thể) |
| `G1-4.3` | `05.3` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [Logic] Quản lý vòng đời trạng thái Mục 7.4 và liên kết ngược delta điều chỉnh |
| `G1-4.4` | `05.4` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [Database] Đảm bảo Transaction rollback hoàn toàn khi xảy ra lỗi ghi share giữa chừng |
| `G1-4.5` | `05.5` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [Test & Docs] Viết test cho 4 kiểu chia và cập nhật Swagger decorator đầy đủ |
| `G1-5.1` | `06.1` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [CRUD] Xây dựng API GET /groups/:id/balances lấy số dư chi tiết các thành viên |
| `G1-5.2` | `06.2` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [Logic] Cài đặt thuật toán tối ưu hóa công nợ (Debt Simplification) |
| `G1-5.3` | `06.3` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [Logic] Cơ chế vô hiệu hóa cache khi tạo khoản chi hoặc ghi nhận thanh toán(tạm thời ch... |
| `G1-5.4` | `06.4` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [Logic] Loại trừ khoản chi xóa mềm và bảo lưu số dư lịch sử của người đã rời nhóm |
| `G1-5.5` | `06.5` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [Test] Viết test kiểm tra bảo toàn số dư (tổng số dư toàn nhóm luôn bằng 0) |
| `G1-6.1` | `06.6` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [CRUD] Xây dựng API tạo yêu cầu thanh toán POST /settlements và xác nhận nợ |
| `G1-6.2` | `06.7` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [Validation] Chặn tạo yêu cầu khi số dư = 0, vượt min số dư, hoặc đang có yêu cầu PENDING |
| `G1-6.3` | `06.8` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [Logic] Khóa toàn bộ khoản chi ACTIVE sang LOCKED khi thanh toán hoàn tất |
| `G1-6.4` | `06.9` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [Phân quyền] Chặn người ngoài xác nhận (403) và chặn sửa các khoản chi đã LOCKED |
| `G1-6.5` | `06.10` | 06. SỐ DƯ, THANH TOÁN THỦ CÔNG VÀ QUẢN LÝ CÔNG NỢ | [Test] Viết test rollback sạch khi xác nhận lỗi và kiểm tra tính toàn vẹn trạng thái |
| `G1-7.1` | `03.6` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [CRUD] Xây dựng API GET /groups/:id/ledger hỗ trợ phân trang nhật ký nhóm |
| `G1-7.2` | `03.7` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [Logic] Hook tự động ghi bản ghi nhật ký khi có biến động tài chính và thành viên |
| `G1-7.3` | `03.8` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [Bảo mật & Test] Chặn mọi thao tác PATCH/DELETE trên nhật ký (404), bảo đảm bất biến |
| `G1-8.1` | `17.1` | 17. KIỂM THỬ TÍCH HỢP HỆ THỐNG | [Test] Rà soát và hoàn thiện bộ kiểm thử tự động cho toàn bộ API G1 |
| `G1-8.2` | `17.2` | 17. KIỂM THỬ TÍCH HỢP HỆ THỐNG | [Chuẩn hóa] Chú thích rõ ràng mã quy tắc QT-xx vào từng ca kiểm thử tương ứng |
| `G1-8.3` | `17.3` | 17. KIỂM THỬ TÍCH HỢP HỆ THỐNG | [CI/CD] Cấu hình pipeline CI thực thi test và bảo đảm 100% ca kiểm thử pass xanh |
| `G1-9.1` | `01.6` | 01. XÁC THỰC VÀ PHIÊN ĐĂNG NHẬP | [UI] Thiết kế giao diện đăng nhập (hỗ trợ Google Sign-In và tài khoản Demo) |
| `G1-9.2` | `01.7` | 01. XÁC THỰC VÀ PHIÊN ĐĂNG NHẬP | [Mobile] Tích hợp Google Sign-In SDK hoạt động trên thiết bị Android thật |
| `G1-9.3` | `01.8` | 01. XÁC THỰC VÀ PHIÊN ĐĂNG NHẬP | [Lưu trữ] Lưu token an toàn vào Secure Storage và duy trì phiên đăng nhập khi mở lại |
| `G1-9.4` | `01.9` | 01. XÁC THỰC VÀ PHIÊN ĐĂNG NHẬP | [Logic] Tích hợp HTTP Interceptor tự động refresh token khi nhận lỗi 401 |
| `G2-1.1` | `07.1` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [CRUD] Xây dựng API gửi lời mời kết bạn POST /friends/request và chấp nhận POST /friend... |
| `G2-1.2` | `07.2` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [CRUD] Xây dựng API xóa bạn DELETE /friends/:id và lấy danh sách GET /friends |
| `G2-1.3` | `07.3` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [Logic] Ràng buộc nghiệp vụ: chặn tự kết bạn, chặn kết bạn trùng |
| `G2-1.4` | `07.4` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [Logic] Xóa bạn: bảo lưu nhóm chung, bảo toàn số dư giữa hai người, không kích hoạt job... |
| `G2-1.5` | `07.5` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [Test] Viết test xác thực các ca biên kết bạn và kiểm tra không ảnh hưởng số dư nhóm |
| `G2-10.1` | `10.5` | 10. TÌM KIẾM VÀ LỌC KHOẢN CHI | [UI] Màn hình tìm kiếm khoản chi kèm thanh lọc đa tiêu chí (danh mục, người, thời gian) |
| `G2-10.2` | `10.6` | 10. TÌM KIẾM VÀ LỌC KHOẢN CHI | [UI] Hiển thị tổng số tiền từ server và phân trang cuộn vô tận (infinite scroll) |
| `G2-10.3` | `10.7` | 10. TÌM KIẾM VÀ LỌC KHOẢN CHI | [Test] Viết widget test áp dụng/gỡ bộ lọc và kiểm tra trạng thái rỗng/không có kết quả |
| `G2-11.1` | `11.6` | 11. THỐNG KÊ VÀ BIỂU ĐỒ CHI TIÊU | [UI] Màn hình thống kê chi tiêu theo danh mục (Pie/Bar Chart) và theo thời gian |
| `G2-11.2` | `11.7` | 11. THỐNG KÊ VÀ BIỂU ĐỒ CHI TIÊU | [Widget] Tích hợp thư viện biểu đồ, hiển thị nhãn tiền chuẩn xác từ chuỗi API |
| `G2-11.3` | `11.8` | 11. THỐNG KÊ VÀ BIỂU ĐỒ CHI TIÊU | [Logic] Bộ chọn khoảng thời gian (tháng, năm) và cập nhật dữ liệu biểu đồ tức thì |
| `G2-11.4` | `11.9` | 11. THỐNG KÊ VÀ BIỂU ĐỒ CHI TIÊU | [Test] Viết widget test dựng biểu đồ với dữ liệu mẫu và trường hợp dữ liệu rỗng |
| `G2-12.1` | `17.4` | 17. KIỂM THỬ TÍCH HỢP HỆ THỐNG | [Test] Chạy bộ kiểm thử hồi quy bảo đảm toàn bộ test case G1 không bị lỗi |
| `G2-12.2` | `17.5` | 17. KIỂM THỬ TÍCH HỢP HỆ THỐNG | [Test] Chạy và hoàn thiện 100% test suite đợt G2 (kết bạn, nhãn, tìm kiếm, thống kê) |
| `G2-12.3` | `17.6` | 17. KIỂM THỬ TÍCH HỢP HỆ THỐNG | [CI/CD] Đảm bảo toàn bộ pipeline CI pass xanh trước khi đóng cổng G2 |
| `G2-13.1` | `04.5` | 04. QUẢN TRỊ HỆ THỐNG VÀ KÊNH CHIA SẺ (Mục 7.10) | [CRUD] API bảng share_channels: GET /share-channels và GET/POST/PATCH /admin/share-chan... |
| `G2-13.2` | `04.6` | 04. QUẢN TRỊ HỆ THỐNG VÀ KÊNH CHIA SẺ (Mục 7.10) | [Validation] Kiểm tra dữ liệu kênh chia sẻ trước khi lưu |
| `G2-13.3` | `04.7` | 04. QUẢN TRỊ HỆ THỐNG VÀ KÊNH CHIA SẺ (Mục 7.10) | [Xác thực] Trả cờ isAdmin trong GET /users/me tính từ biến môi trường ADMIN_EMAILS |
| `G2-13.4` | `04.8` | 04. QUẢN TRỊ HỆ THỐNG VÀ KÊNH CHIA SẺ (Mục 7.10) | [UI] Màn Quản trị trong ứng dụng di động, chỉ hiện khi isAdmin = true |
| `G2-13.5` | `04.9` | 04. QUẢN TRỊ HỆ THỐNG VÀ KÊNH CHIA SẺ (Mục 7.10) | [UI] Màn tạo/sửa kênh chia sẻ, đổi có hiệu lực ngay không cần phát hành lại app |
| `G2-13.6` | `04.10` | 04. QUẢN TRỊ HỆ THỐNG VÀ KÊNH CHIA SẺ (Mục 7.10) | [Test] Widget test màn Quản trị và test phân quyền AdminGuard |
| `G2-2.1` | `07.6` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [CRUD] Xây dựng API tạo token mời POST /groups/:id/invites và giải mã GET /invites/:token |
| `G2-2.2` | `07.7` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [CRUD] Xây dựng API tham gia nhóm bằng token POST /invites/:token/join |
| `G2-2.3` | `07.8` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [Phân quyền] Chặn thành viên thường tạo link mời (403), chỉ OWNER/ADMIN được phép |
| `G2-2.4` | `07.9` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [Bảo mật & Logic] GET /invites/:token public không lộ thành viên; chặn nhóm lưu trữ & c... |
| `G2-2.5` | `07.10` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [Test] Viết test kiểm tra hạn dùng token, lỗi nhóm lưu trữ và phân quyền |
| `G2-3.1` | `09.1` | 09. NHÃN NHÓM | [CRUD] Xây dựng API CRUD nhãn cá nhân: POST/GET/PATCH/DELETE /labels |
| `G2-3.2` | `09.2` | 09. NHÃN NHÓM | [CRUD] Xây dựng API gán/gỡ nhãn cho nhóm: POST/DELETE /groups/:id/labels/:labelId |
| `G2-3.3` | `09.3` | 09. NHÃN NHÓM | [Logic & Phân quyền] Đảm bảo tính cô lập: nhãn là dữ liệu cá nhân, A không thấy/sửa đượ... |
| `G2-3.4` | `09.4` | 09. NHÃN NHÓM | [Logic] Xóa nhãn chỉ gỡ liên kết trong bảng trung gian, nhóm giữ nguyên vẹn |
| `G2-3.5` | `09.5` | 09. NHÃN NHÓM | [Test] Viết test kiểm tra tính riêng tư và phân quyền đa người dùng của nhãn |
| `G2-4.1` | `10.1` | 10. TÌM KIẾM VÀ LỌC KHOẢN CHI | [CRUD] Xây dựng API GET /groups/:id/expenses/search hỗ trợ 4 bộ lọc kết hợp |
| `G2-4.2` | `10.2` | 10. TÌM KIẾM VÀ LỌC KHOẢN CHI | [Logic] Triển khai Keyset Pagination (con trỏ spent_at + id) chống nhảy cóc/lặp trang |
| `G2-4.3` | `10.3` | 10. TÌM KIẾM VÀ LỌC KHOẢN CHI | [Logic] Tính toán totalAmount toàn tập kết quả bằng BigInt ở tầng service |
| `G2-4.4` | `10.4` | 10. TÌM KIẾM VÀ LỌC KHOẢN CHI | [Tìm kiếm & Test] Tìm kiếm toàn văn tiếng Việt có dấu và viết test xác thực 4 bộ lọc |
| `G2-5.1` | `11.1` | 11. THỐNG KÊ VÀ BIỂU ĐỒ CHI TIÊU | [CRUD] Xây dựng API lấy ra thống kê theo nhóm theo khoảng thời gian( danh mục, diễn biế... |
| `G2-5.2` | `11.2` | 11. THỐNG KÊ VÀ BIỂU ĐỒ CHI TIÊU | [Logic] Tổng hợp số liệu theo danh mục và kiểm tra khớp tổng chi tiêu (dùng BigInt) |
| `G2-5.3` | `11.3` | 11. THỐNG KÊ VÀ BIỂU ĐỒ CHI TIÊU | [Logic] Xử lý nhóm theo múi giờ Việt Nam (Asia/Ho_Chi_Minh) khi gom granularity=month |
| `G2-5.4` | `11.4` | 11. THỐNG KÊ VÀ BIỂU ĐỒ CHI TIÊU | [Logic] Loại trừ khoản chi đã xóa mềm và chỉ thống kê các nhóm người dùng tham gia |
| `G2-5.5` | `11.5` | 11. THỐNG KÊ VÀ BIỂU ĐỒ CHI TIÊU | [Test] Viết test kiểm tra khoảng thời gian rỗng và tính chuẩn xác của các chỉ số |
| `G2-6.1` | `03.9` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [CRUD] Xây dựng API chuyển chủ quyền trưởng nhóm và rời nhóm |
| `G2-6.2` | `03.10` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [Logic] Ràng buộc chuyển quyền: chặn chuyển cho chính mình hoặc người đã rời nhóm |
| `G2-6.3` | `03.11` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [Logic] Ràng buộc rời nhóm: chặn chủ nhóm rời khi chưa bàn giao, chặn khi số dư != 0 |
| `G2-6.4` | `03.12` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [Logic] Xử lý nhóm 1 thành viên: tự động chuyển sang lưu trữ khi chủ nhóm rời |
| `G2-6.5` | `03.13` | 03. NHÓM, THÀNH VIÊN VÀ NHẬT KÝ NHÓM | [Test] Viết test phân quyền sau khi chuyển giao (chủ cũ gọi quyền OWNER trả 403) |
| `G2-7.1` | `04.1` | 04. QUẢN TRỊ HỆ THỐNG VÀ KÊNH CHIA SẺ (Mục 7.10) | [CRUD] Xây dựng API Admin: xem danh sách user, nhóm, khóa or mở khóa |
| `G2-7.2` | `04.2` | 04. QUẢN TRỊ HỆ THỐNG VÀ KÊNH CHIA SẺ (Mục 7.10) | [Phân quyền] Middleware AdminAuth: chặn người dùng thường truy cập (trả 403) |
| `G2-7.3` | `04.3` | 04. QUẢN TRỊ HỆ THỐNG VÀ KÊNH CHIA SẺ (Mục 7.10) | [Bảo mật] Khi khóa tài khoản: lập tức thu hồi toàn bộ refresh token và phiên làm việc |
| `G2-7.4` | `04.4` | 04. QUẢN TRỊ HỆ THỐNG VÀ KÊNH CHIA SẺ (Mục 7.10) | [Bảo mật & Test] Kiểm tra bảo mật: Admin không có route ghi tài chính hoặc xóa nhật ký |
| `G2-8.1` | `07.11` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [UI] Màn hình danh sách bạn bè, gửi lời mời và quét mã QR kết bạn |
| `G2-8.2` | `07.12` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [Widget] Xây dựng widget hiển thị mã QR mời vào nhóm và nút chia sẻ liên kết |
| `G2-8.3` | `07.13` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [Mobile] Cấu hình App Links / Deep Links xử lý mở app từ liên kết ngoài |
| `G2-8.4` | `07.14` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [Test] Viết widget test cho màn hình bạn bè và test parser liên kết deep link |
| `G2-8.5` | `07.15` | 07. KẾT BẠN VÀ MỜI NHÓM (QR VÀ DEEPLINK) | [Test thủ công] Thực hiện kịch bản cài đặt mới từ link mời trên thiết bị thật |
| `G2-9.1` | `09.6` | 09. NHÃN NHÓM | [UI] Giao diện quản lý nhãn nhóm: tạo mới, đổi tên, chọn màu sắc |
| `G2-9.2` | `09.7` | 09. NHÃN NHÓM | [UI] Bộ lọc nhóm theo nhãn trên trang chủ danh sách nhóm |
| `G2-9.3` | `09.8` | 09. NHÃN NHÓM | [Tích hợp] Kết nối API Backend nhãn nhóm và viết widget test các trạng thái |
| `G3-0a` | `12.1` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [CRUD] Hằng số VIETQR_BANKS và API GET /users/banks cho bộ chọn ngân hàng |
| `G3-0b` | `02.9` | 02. HỒ SƠ NGƯỜI DÙNG VÀ TÀI KHOẢN NHẬN TIỀN | [UI/Validation] Màn thiết lập tài khoản nhận tiền trong Hồ sơ, có bộ chọn ngân hàng |
| `G3-1.1` | `12.24` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [CRUD] Xây dựng service tạo giao dịch thanh toán và sinh mã VietQR chuẩn |
| `G3-1.2` | `12.25` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Logic] Tính chữ ký HMAC-SHA256 trên body request và xác minh với khóa bí mật |
| `G3-1.3` | `12.26` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Webhook] Mô phỏng gửi Webhook kèm mã tham chiếu và số tiền thực nhận |
| `G3-1.4` | `12.27` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Bảo mật] Kiểm tra khóa chống trùng (Idempotency Key) và bảo toàn timestamp |
| `G3-1.5` | `12.28` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Test] Viết test kiểm tra chữ ký HMAC và tính toàn vẹn payload thanh toán |
| `G3-10.1` | `14.11` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [Cấu hình] Tích hợp Firebase Cloud Messaging (FCM) trên nền tảng Android |
| `G3-10.2` | `14.12` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [Xử lý] Tiếp nhận thông báo ở cả 3 trạng thái: Foreground, Background, Terminated |
| `G3-10.3` | `14.13` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [Deeplink] Điều hướng thông minh: bấm vào thông báo mở chính xác màn hình liên quan |
| `G3-10.4` | `14.14` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [UI] Màn hình cài đặt bật/tắt từng nhóm loại thông báo đẩy |
| `G3-11.1` | `12.16` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Test Bảo mật] Kiểm thử từ chối webhook sai chữ ký HMAC hoặc giả mạo payload |
| `G3-11.2` | `12.17` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Test Chống trùng] Kiểm tra kịch bản webhook gửi lặp 3 lần chỉ ghi nhận 1 thanh toán |
| `G3-11.3` | `12.18` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Test Tấn công] Kiểm thử từ chối webhook có timestamp quá cũ (Replay attack) |
| `G3-11.4` | `12.19` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Test Nghiệp vụ] Kiểm thử webhook lệch số tiền, nạp thừa đảo chiều số dư và khóa khoản chi |
| `G3-11.5` | `12.20` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Kiểm tra Log] Xác nhận tuyệt đối không in chuỗi chữ ký HMAC trong log máy chủ |
| `G3-12.1` | `12.21` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Test Bảo mật] Sửa X-Timestamp của yêu cầu cũ thành giờ hiện tại phải bị chặn ở lớp chữ ký |
| `G3-12.2` | `12.22` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Test Nghiệp vụ] Sự kiện tiền ra tới muộn khi đã COMPLETED phải IM LẶNG, không cảnh báo |
| `G3-12.3` | `12.23` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Test] Sự kiện xếp hàng 3 tiếng rồi mới gửi, ký lại với giờ mới, phải qua được |
| `G3-1a` | `12.2` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Nghiệp vụ] Sinh mã VietQR chuẩn EMVCo quét được bằng app ngân hàng thật |
| `G3-1b` | `12.3` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [CRUD] Bảng bank_rules và màn quản trị cấu hình ngân hàng, thêm bank không cần sửa mã |
| `G3-1c` | `12.4` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Bảo mật] Bảng listener_devices, đăng ký và thu hồi thiết bị |
| `G3-2.1` | `12.29` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [CRUD] Xây dựng endpoint POST /webhooks/payment tiếp nhận thanh toán |
| `G3-2.2` | `12.30` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Xác thực] Kiểm tra tính hợp lệ chữ ký HMAC và chặn tấn công phát lại (replay attack) |
| `G3-2.3` | `12.31` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Logic] Cơ chế xử lý Idempotency chống xử lý trùng lặp giao dịch |
| `G3-2.4` | `12.32` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Nghiệp vụ] Đối soát số tiền thực nhận, cập nhật công nợ và chuyển khoản chi sang LOCKED |
| `G3-2.5` | `12.33` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Test] Viết integration test các tình huống đối soát (đúng tiền, lệch tiền, gửi trùng) |
| `G3-2a` | `12.5` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Xác thực] Endpoint POST /payments/bank-notifications với bốn lớp phòng vệ |
| `G3-2b` | `12.6` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Nghiệp vụ] Parse theo bank_rules và đối soát trong một transaction duy nhất |
| `G3-2c` | `12.7` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Logic] Trùng khoá KHÔNG đồng nghĩa đã xử lý, tránh mất giao dịch im lặng |
| `G3-3.1` | `14.1` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [Hạ tầng] Cấu hình Message Queue (BullMQ / Redis) quản lý job thông báo |
| `G3-3.2` | `14.2` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [Worker] Xây dựng background worker xử lý gửi email và thông báo đẩy |
| `G3-3.3` | `14.3` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [Độ tin cậy] Cơ chế Retry 3 lần kèm Dead-Letter Queue khi job thất bại liên tục |
| `G3-3.4` | `14.4` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [Cô lập] Đảm bảo lỗi gửi thông báo không làm gián đoạn API tạo khoản chi (trả 201) |
| `G3-3.5` | `14.5` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [Giám sát] Cung cấp endpoint Healthcheck kiểm tra kết nối Redis và độ dài hàng đợi |
| `G3-4.1` | `14.6` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [CRUD] Xây dựng API GET/PATCH /users/me/notification-settings |
| `G3-4.2` | `14.7` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [CRUD] Xây dựng API gửi nhắc nợ POST /settlements/:id/remind |
| `G3-4.3` | `14.8` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [Rate Limit] Giới hạn tần suất nhắc nợ 1 lần/ngày/cặp người dùng (trả lỗi 429 nếu vượt) |
| `G3-4.4` | `14.9` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [Phân quyền] Chặn gửi nhắc nợ cho người không có quan hệ nợ nần |
| `G3-4.5` | `14.10` | 14. HỆ THỐNG THÔNG BÁO ĐẨY (FCM) VÀ NHẮC NỢ | [Test] Viết test kiểm tra cấu hình mặc định (bật hết) và logic rate-limit nhắc nợ |
| `G3-5.1` | `05.6` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [CRUD] Xây dựng API quản lý quy tắc chi tiêu định kỳ POST/GET/DELETE /recurring-rules |
| `G3-5.2` | `05.7` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [Scheduler] Thiết lập Cron job quét và sinh khoản chi/nhắc nhở định kỳ theo lịch |
| `G3-5.3` | `05.8` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [Logic] Chế độ xác nhận: tạo bản ghi chờ & gửi nhắc nhở, không đổi số dư trước |
| `G3-5.4` | `05.9` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [Logic] Chế độ tự động: sinh khoản chi tức thì và chia tiền theo quy tắc |
| `G3-5.5` | `05.10` | 05. KHOẢN CHI VÀ CÁC KIỂU CHIA TIỀN | [Bảo vệ & Test] Chặn chạy trùng lịch (idempotent scheduler) và xử lý kỳ bỏ lỡ khi tắt s... |
| `G3-6.1` | `13.1` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [Lưu trữ] Thiết lập cơ sở dữ liệu cục bộ (Isar/Hive/SQLite) trên thiết bị di động |
| `G3-6.2` | `13.2` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [Caching] Tự động đồng bộ và lưu cache danh sách nhóm, khoản chi, số dư |
| `G3-6.3` | `13.3` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [Offline] Hỗ trợ đọc dữ liệu mượt mà khi mất mạng và gắn nhãn 'Tạm tính' |
| `G3-6.4` | `13.4` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [UI] Xử lý trạng thái rỗng thân thiện khi kho cục bộ chưa có dữ liệu |
| `G3-6.5` | `13.5` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [Logic] Tự động làm mới dữ liệu khi thiết bị kết nối mạng trở lại |
| `G3-7.1` | `13.6` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [Offline] Cho phép tạo khoản chi ngoại tuyến và lưu vào Action Queue cục bộ |
| `G3-7.2` | `13.7` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [UI] Đánh dấu trạng thái 'Chờ đồng bộ' trực quan trên giao diện khoản chi mới |
| `G3-7.3` | `13.8` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [Đồng bộ] Tự động đẩy hàng đợi lên máy chủ ngay khi có mạng trở lại |
| `G3-7.4` | `13.9` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [Idempotency] Gửi kèm Idempotency Key bảo đảm server chỉ ghi một bản ghi duy nhất |
| `G3-7.5` | `13.10` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [Validation] Khóa nút thanh toán khi đang ngoại tuyến kèm thông báo giải thích rõ |
| `G3-8.1` | `13.11` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [UI] Màn hình hiển thị danh sách các tác vụ đang chờ đồng bộ và tiến độ |
| `G3-8.2` | `13.12` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [Xung đột] Phát hiện xung đột phiên bản dữ liệu giữa máy khách và máy chủ |
| `G3-8.3` | `13.13` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [UI Giải quyết] Giao diện đối chiếu dữ liệu xung đột cho phép người dùng chọn phương án |
| `G3-8.4` | `13.14` | 13. CHẾ ĐỘ NGOẠI TUYẾN (OFFLINE) VÀ ĐỒNG BỘ DỮ LIỆU | [Logic] Cập nhật hàng đợi thao tác sau khi giải quyết xong xung đột |
| `G3-8a` | `12.8` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Mobile] NotificationListenerService bằng Kotlin, tự lọc và tự gửi không cần Dart |
| `G3-8b` | `12.9` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Mobile] Hàng đợi gửi nằm trong Kotlin, trần 10 lần rồi nhắc xác nhận thủ công |
| `G3-8c` | `12.10` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [UI] Màn công bố quyền, chọn kênh nghe và nhật ký listener |
| `G3-8d` | `12.11` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Logic] Chế độ hứng mẫu 10 phút cho admin, giải bài toán con gà quả trứng |
| `G3-9.1` | `12.12` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [UI] Màn hình tạo và quét mã VietQR thanh toán hiển thị đúng số tiền & người nhận |
| `G3-9.2` | `12.34` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Realtime] Lắng nghe trạng thái webhook và hiển thị kết quả thành công tức thì |
| `G3-9.3` | `12.13` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Xử lý lệch tiền] Hiển thị rõ số tiền thực nhận và số dư còn lại nếu nạp thiếu/thừa |
| `G3-9.4` | `12.14` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Timeout] Hiển thị tùy chọn chuyển sang xác nhận thủ công sau 10 phút chờ |
| `G3-9.5` | `12.15` | 12. CỔNG LẮNG NGHE THÔNG BÁO NGÂN HÀNG VÀ VIETQR (thay mock gateway — spec 2026-10-16) | [Validation] Chặn tạo mã QR và cảnh báo rõ nếu người nhận chưa cài đặt số tài khoản |
| `G4-2.1` | `15.1` | 15. XUẤT BẢNG KÊ CHI TIÊU (CSV VÀ PDF) VÀ LƯU TRỮ | [CRUD] Xây dựng API xuất dữ liệu GET /groups/:id/export?format=csv\|pdf |
| `G4-2.2` | `15.2` | 15. XUẤT BẢNG KÊ CHI TIÊU (CSV VÀ PDF) VÀ LƯU TRỮ | [Logic CSV] Định dạng CSV với UTF-8 BOM, tiền dạng số nguyên trần để Excel đọc tiếng Vi... |
| `G4-2.3` | `15.3` | 15. XUẤT BẢNG KÊ CHI TIÊU (CSV VÀ PDF) VÀ LƯU TRỮ | [Logic PDF] Thiết kế mẫu PDF bảng kê thu chi hỗ trợ font tiếng Việt có dấu |
| `G4-2.4` | `15.4` | 15. XUẤT BẢNG KÊ CHI TIÊU (CSV VÀ PDF) VÀ LƯU TRỮ | [Bảo mật] Tạo link tải bảo mật (Signed URL / One-time token có hạn dùng) và kiểm quyền 403 |
| `G4-2.5` | `15.5` | 15. XUẤT BẢNG KÊ CHI TIÊU (CSV VÀ PDF) VÀ LƯU TRỮ | [Tối ưu & Docs] Tái dùng streamAll tránh tràn bộ nhớ và cập nhật Swagger decorator |
| `G4-3.1` | `16.1` | 16. TỐI ƯU HIỆU NĂNG, BẢO MẬT VÀ KIỂM THỬ TẢI | [Dữ liệu mẫu] Viết kịch bản seed dữ liệu kiểm thử tải: nhóm 20 thành viên, 500 khoản chi |
| `G4-3.2` | `16.2` | 16. TỐI ƯU HIỆU NĂNG, BẢO MẬT VÀ KIỂM THỬ TẢI | [Benchmark] Xây dựng bộ công cụ đo lường tải tự động, xuất báo cáo P95 (performance-rep... |
| `G4-3.3` | `16.3` | 16. TỐI ƯU HIỆU NĂNG, BẢO MẬT VÀ KIỂM THỬ TẢI | [Ghi log] Cấu hình chuẩn hóa log kèm traceId và bộ lọc dữ liệu nhạy cảm (token, STK, HMAC) |
| `G4-3.4` | `16.4` | 16. TỐI ƯU HIỆU NĂNG, BẢO MẬT VÀ KIỂM THỬ TẢI | [Giám sát] Xây dựng endpoint Healthcheck toàn diện cho API server và background worker |
| `G4-4.1` | `15.6` | 15. XUẤT BẢNG KÊ CHI TIÊU (CSV VÀ PDF) VÀ LƯU TRỮ | [UI] Thêm tùy chọn lưu trữ/bỏ lưu trữ trong cài đặt nhóm |
| `G4-4.2` | `15.7` | 15. XUẤT BẢNG KÊ CHI TIÊU (CSV VÀ PDF) VÀ LƯU TRỮ | [UI & Tải file] Giao diện xuất báo cáo chi tiêu, tải và mở tệp CSV/PDF trực tiếp trên đ... |
| `G4-4.3` | `15.8` | 15. XUẤT BẢNG KÊ CHI TIÊU (CSV VÀ PDF) VÀ LƯU TRỮ | [UX/UI] Chuẩn hóa trạng thái Loading, Empty, Error bằng tiếng Việt trên toàn bộ ứng dụng |
| `G4-4.4` | `15.9` | 15. XUẤT BẢNG KÊ CHI TIÊU (CSV VÀ PDF) VÀ LƯU TRỮ | [Chất lượng mã] Rà soát và giải quyết triệt để cảnh báo 'flutter analyze' |
| `G4-5.1` | `16.5` | 16. TỐI ƯU HIỆU NĂNG, BẢO MẬT VÀ KIỂM THỬ TẢI | [Audit Route] Lập bảng ma trận phân quyền cho toàn bộ API routes và giải trình ngoại lệ |
| `G4-5.2` | `16.6` | 16. TỐI ƯU HIỆU NĂNG, BẢO MẬT VÀ KIỂM THỬ TẢI | [Kiểm thử Quyền] Kiểm thử thâm nhập (Pen-test): chặn rò rỉ dữ liệu chéo giữa các tài khoản |
| `G4-5.3` | `16.7` | 16. TỐI ƯU HIỆU NĂNG, BẢO MẬT VÀ KIỂM THỬ TẢI | [Kiểm thử Token] Rà soát vòng đời Token (hạn 15p/7 ngày, xoay vòng, thu hồi khi logout/... |
| `G4-5.4` | `16.8` | 16. TỐI ƯU HIỆU NĂNG, BẢO MẬT VÀ KIỂM THỬ TẢI | [Kiểm thử Bất biến] Xác nhận các bất biến tài chính (LOCKED không sửa, nhật ký bất biến) |
| `G4-5.5` | `16.9` | 16. TỐI ƯU HIỆU NĂNG, BẢO MẬT VÀ KIỂM THỬ TẢI | [Tài liệu] Viết và hoàn thiện báo cáo đánh giá an toàn bảo mật (security-review.md) |
| `G4-6.1` | `18.1` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Kịch bản] Soạn thảo chi tiết 7 kịch bản demo trong thư mục docs/demo/ |
| `G4-6.2` | `18.2` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Dữ liệu] Hoàn thiện script 'npm run seed' tạo dữ liệu chuẩn cho 7 kịch bản trình diễn |
| `G4-6.3` | `18.3` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Kiểm thử Demo] Chạy thử thông suốt 7 kịch bản trên máy thật (đặc biệt kịch bản Offline... |
| `G4-6.4` | `18.4` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Dự phòng] Quay video demo màn hình chất lượng cao cho kịch bản 3, 4 và 7 phòng sự cố |
| `G4-7.1` | `18.5` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Báo cáo] Viết báo cáo kỹ thuật hoàn chỉnh theo cấu trúc đặc tả (7 quyết định, kiến trú... |
| `G4-7.2` | `18.6` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Sơ đồ] Cập nhật các sơ đồ kiến trúc hệ thống, ERD và luồng Webhook khớp thực tế kho mã |
| `G4-7.3` | `18.7` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Hướng dẫn] Hoàn thiện tài liệu README.md (cách cài đặt, chạy backend, worker, seed, test) |
| `G4-7.4` | `18.8` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Rà soát] Tổ chức họp nhóm đọc phản biện và thống nhất duyệt tài liệu báo cáo cuối |
| `G4-8.1` | `08.1` | 08. TỔNG NỢ SONG PHƯƠNG VỚI BẠN BÈ (Mục 7.15) | [CRUD] API GET /friends/debt-summary?cursor=&limit=20 phân trang keyset theo friendId |
| `G4-8.2` | `08.2` | 08. TỔNG NỢ SONG PHƯƠNG VỚI BẠN BÈ (Mục 7.15) | [Nghiệp vụ] Công thức cộng dồn nợ song phương qua mọi nhóm chung, kể cả nhóm đã lưu trữ |
| `G4-8.3` | `08.3` | 08. TỔNG NỢ SONG PHƯƠNG VỚI BẠN BÈ (Mục 7.15) | [Logic] Chống N+1 bằng HAI truy vấn GROUP BY riêng rồi cộng ở tầng service |
| `G4-8.4` | `08.4` | 08. TỔNG NỢ SONG PHƯƠNG VỚI BẠN BÈ (Mục 7.15) | [CRUD] API POST /friends/:userId/remind-debt tái dùng rate-limit QT-15 |
| `G4-8.5` | `08.5` | 08. TỔNG NỢ SONG PHƯƠNG VỚI BẠN BÈ (Mục 7.15) | [Test] Test công thức nợ song phương và ngoại lệ QT-24 |
| `G4-8.6` | `08.6` | 08. TỔNG NỢ SONG PHƯƠNG VỚI BẠN BÈ (Mục 7.15) | [UI] Hiển thị tổng nợ cạnh mỗi người bạn trong màn danh sách bạn bè kèm nút Nhắc nợ |
| `G4-8.7` | `08.7` | 08. TỔNG NỢ SONG PHƯƠNG VỚI BẠN BÈ (Mục 7.15) | [Test] Widget test màn bạn bè có số tiền và trạng thái rỗng |
| `PRS-1` | `18.18` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Phân công] Phân chia thời lượng trình bày cho từng thành viên theo thế mạnh |
| `PRS-2` | `18.19` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Kịch bản] Soạn script lời nói chi tiết cho từng slide trình chiếu |
| `PRS-3` | `18.20` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Tập dượt] Tổ chức tập dượt thuyết trình khớp thời gian quy định (time-boxing) |
| `REV-1` | `18.12` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Đọc soát] Kiểm tra lỗi chính tả, câu từ, căn lề và đánh số trang báo cáo Word |
| `REV-2` | `18.13` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Đối chiếu] Đối chiếu nội dung báo cáo với tiêu chí chấm điểm và rubric của giảng viên |
| `REV-3` | `18.14` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Chốt bản in] Xuất tệp PDF bản in chuẩn chất lượng cao để nộp bài |
| `SLD-1` | `18.15` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Thiết kế] Thiết kế template slide chuyên nghiệp, đồng bộ màu sắc nhận diện đồ án |
| `SLD-2` | `18.16` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Nội dung] Trình bày cô đọng bài toán giải quyết, kiến trúc kỹ thuật và tính năng nổi bật |
| `SLD-3` | `18.17` | 18. BÁO CÁO ĐỒ ÁN, SLIDE VÀ NGHIỆM THU | [Biểu diễn] Chèn biểu đồ hiệu năng, kết quả kiểm thử và video clip demo dự phòng |
