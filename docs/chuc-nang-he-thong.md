# Tài liệu chức năng hệ thống

**Ứng dụng:** Quản lý chi tiêu, chia tiền và theo dõi công nợ nhóm
**Cập nhật lần cuối:** 2026-12-13

Tài liệu mô tả những chức năng người dùng **đã dùng được** trong ứng dụng: chức năng làm gì, dùng thế nào, và cần lưu ý điều gì. Chức năng chưa hoàn thành không nằm ở đây mà ở mục [Sắp ra mắt](#sắp-ra-mắt).

---

## Danh sách chức năng

| Mã | Chức năng | Nhóm | Trạng thái |
|---|---|---|---|
| [CN-TK-01](#cn-tk-01--đăng-nhập-bằng-google) | Đăng nhập bằng Google | Tài khoản | Hoạt động |
| [CN-TK-02](#cn-tk-02--đăng-nhập-bằng-email-và-mật-khẩu) | Đăng nhập bằng email và mật khẩu | Tài khoản | Hoạt động |
| [CN-TK-03](#cn-tk-03--giữ-đăng-nhập) | Giữ đăng nhập | Tài khoản | Hoạt động |
| [CN-TK-04](#cn-tk-04--đăng-xuất) | Đăng xuất | Tài khoản | Hoạt động |
| [CN-HS-01](#cn-hs-01--xem-hồ-sơ-cá-nhân) | Xem hồ sơ cá nhân | Hồ sơ | Hoạt động một phần |
| [CN-HS-02](#cn-hs-02--chỉnh-sửa-hồ-sơ-và-ảnh-đại-diện) | Chỉnh sửa hồ sơ và ảnh đại diện | Hồ sơ | Hoạt động một phần |
| [CN-XT-01](#cn-xt-01--xác-minh-danh-tính-ekyc) | Xác minh danh tính (eKYC) | Xác thực | Hoạt động một phần |
| [CN-XT-02](#cn-xt-02--quét-mặt-khi-đổi-tài-khoản-nhận-tiền) | Quét mặt khi đổi tài khoản nhận tiền | Xác thực | Hoạt động một phần |
| [CN-XT-03](#cn-xt-03--chia-sẻ-hồ-sơ-cho-tổ-chức-tín-dụng) | Chia sẻ hồ sơ cho tổ chức tín dụng | Xác thực | Hoạt động một phần |
| [CN-GD-01](#cn-gd-01--chế-độ-sáng--tối) | Chế độ sáng / tối | Giao diện | Hoạt động |
| [CN-BB-01](#cn-bb-01--chia-sẻ-liên-kết-kết-bạn) | Chia sẻ liên kết kết bạn | Bạn bè | Hoạt động một phần |
| [CN-BB-02](#cn-bb-02--xem-danh-sách-bạn-bè) | Xem danh sách bạn bè | Bạn bè | Hoạt động một phần |
| [CN-NH-01](#cn-nh-01--xem-chi-tiết-nhóm) | Xem chi tiết nhóm | Nhóm | Hoạt động một phần |
| [CN-NH-02](#cn-nh-02--nhật-ký-hoạt-động-nhóm) | Nhật ký hoạt động nhóm | Nhóm | Hoạt động một phần |
| [CN-NH-03](#cn-nh-03--thêm-thành-viên-vào-nhóm) | Thêm thành viên vào nhóm | Nhóm | Hoạt động một phần |
| [CN-NH-04](#cn-nh-04--chuyển-quyền-trưởng-nhóm) | Chuyển quyền trưởng nhóm | Nhóm | Hoạt động |
| [CN-NH-05](#cn-nh-05--cấu-hình-duyệt-thành-viên--rời-nhóm) | Cấu hình duyệt thành viên & rời nhóm | Nhóm | Hoạt động một phần |
| [CN-NH-06](#cn-nh-06--chia-sẻ-liên-kết--mã-qr-mời-vào-nhóm) | Chia sẻ liên kết & mã QR mời vào nhóm | Nhóm | Hoạt động một phần |
| [CN-NH-07](#cn-nh-07--xem-danh-sách-nhóm-của-tôi) | Xem danh sách nhóm của tôi | Nhóm | Hoạt động |
| [CN-NH-08](#cn-nh-08--tạo-nhóm) | Tạo nhóm | Nhóm | Hoạt động một phần |
| [CN-KC-01](#cn-kc-01--tạo-khoản-chi-và-chia-tiền) | Tạo khoản chi và chia tiền | Khoản chi | Hoạt động |
| [CN-KC-02](#cn-kc-02--xem-tìm-và-lọc-khoản-chi) | Xem, tìm và lọc khoản chi | Khoản chi | Hoạt động |
| [CN-KC-03](#cn-kc-03--sửa-khoản-chi-đã-đồng-bộ) | Sửa khoản chi đã đồng bộ | Khoản chi | Hoạt động một phần |
| [CN-KC-04](#cn-kc-04--xử-lý-khoản-chi-chưa-đồng-bộ) | Xử lý khoản chi chưa đồng bộ | Khoản chi | Hoạt động |
| [CN-TT-01](#cn-tt-01--xem-số-dư-nhóm) | Xem số dư nhóm | Thanh toán | Hoạt động |
| [CN-TT-02](#cn-tt-02--gợi-ý-thanh-toán-và-ghi-nhận-đã-trả) | Gợi ý thanh toán và ghi nhận đã trả | Thanh toán | Hoạt động |
| [CN-TT-03](#cn-tt-03--tạo-yêu-cầu-thanh-toán) | Tạo yêu cầu thanh toán | Thanh toán | Hoạt động |
| [CN-QT-01](#cn-qt-01--cấu-hình-kênh-chia-sẻ) | Cấu hình kênh chia sẻ | Quản trị | Hoạt động một phần |
| [CN-HT-01](#cn-ht-01--chế-độ-bảo-trì) | Chế độ bảo trì | Hệ thống | Hoạt động |
| [CN-HT-02](#cn-ht-02--dùng-ứng-dụng-khi-ngoại-tuyến) | Dùng ứng dụng khi ngoại tuyến | Hệ thống | Hoạt động |

**Trạng thái:**
- **Hoạt động:** dùng được đầy đủ như mô tả.
- **Hoạt động một phần:** dùng được, nhưng có giới hạn ghi trong mục *Lưu ý*.

---

## Tài khoản

### CN-TK-01 · Đăng nhập bằng Google

| | |
|---|---|
| **Màn hình** | Đăng nhập |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-09 |

**Mô tả**
Đăng nhập bằng tài khoản Google có sẵn, không cần tạo mật khẩu riêng. Lần đầu đăng nhập, hệ thống tự tạo tài khoản với tên và ảnh đại diện lấy từ Google.

**Cách sử dụng**
1. Mở ứng dụng. Màn hình đăng nhập hiện ra nếu bạn chưa đăng nhập.
2. Ở phần *hoặc tiếp tục với*, bấm nút **Google**.
3. Chọn tài khoản Google muốn dùng.
4. Đăng nhập thành công thì ứng dụng chuyển sang **Trang chủ**.

**Lưu ý**
- Nếu email Google trùng với email của một tài khoản đã có, hai tài khoản được gộp làm một: bạn đăng nhập được bằng cả hai cách.
- Đóng hộp chọn tài khoản giữa chừng thì ứng dụng báo *"Đã hủy chọn tài khoản Google"* và bạn vẫn ở màn đăng nhập.
- Cần có kết nối mạng.

---

### CN-TK-02 · Đăng nhập bằng email và mật khẩu

| | |
|---|---|
| **Màn hình** | Đăng nhập |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-09 |

**Mô tả**
Đăng nhập bằng email và mật khẩu. Đường này dành cho **tài khoản thử nghiệm do nhóm phát triển cấp**, để giảng viên và người kiểm thử dùng được ứng dụng mà không cần tài khoản Google.

**Cách sử dụng**
1. Nhập email vào ô **Số điện thoại hoặc Email**.
2. Nhập mật khẩu vào ô **Mật khẩu**. Bấm biểu tượng con mắt để hiện hoặc ẩn mật khẩu.
3. Bấm **Đăng nhập**.

**Lưu ý**
- Hiện chỉ nhận **email**, chưa nhận số điện thoại dù nhãn ô nhập có ghi.
- Tài khoản tạo bằng Google không có mật khẩu, nên không đăng nhập được bằng cách này.
- Bỏ trống ô nào thì ứng dụng nhắc ngay dưới ô đó.
- Sai email hoặc mật khẩu thì ứng dụng báo lỗi và bạn nhập lại.
- Ô **Nhớ tài khoản**, liên kết **Quên mật khẩu?** và nút **Apple** chưa hoạt động.

---

### CN-TK-03 · Giữ đăng nhập

| | |
|---|---|
| **Màn hình** | Toàn ứng dụng |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-09 |

**Mô tả**
Sau khi đăng nhập, bạn không phải đăng nhập lại mỗi lần mở ứng dụng. Phiên đăng nhập tự gia hạn khi bạn dùng ứng dụng.

**Cách sử dụng**
Không cần thao tác gì. Mở lại ứng dụng là vào thẳng **Trang chủ**.

**Lưu ý**
- Không mở ứng dụng quá **7 ngày** thì phiên hết hạn và bạn phải đăng nhập lại.
- Thông tin đăng nhập được lưu trong vùng lưu trữ bảo mật của điện thoại.

---

### CN-TK-04 · Đăng xuất

| | |
|---|---|
| **Màn hình** | Hồ sơ cá nhân |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-09 |

**Mô tả**
Thoát khỏi tài khoản trên thiết bị này. Phiên đăng nhập bị hủy cả trên máy chủ, nên dù ai đó sao chép được thông tin đăng nhập cũ cũng không dùng lại được.

**Cách sử dụng**
1. Mở tab **Profile** ở thanh điều hướng dưới cùng.
2. Kéo xuống mục **Hỗ trợ & Pháp lý**, bấm **Đăng xuất**.
3. Trong hộp **Xác nhận đăng xuất**, bấm **Đăng xuất**. Bấm **Hủy** nếu đổi ý.
4. Ứng dụng quay về màn hình đăng nhập.

**Lưu ý**
- Đăng xuất xóa các cài đặt lưu trên máy (chế độ sáng/tối, thông tin hồ sơ đã sửa). Lần đăng nhập sau sẽ dùng lại giá trị mặc định.
- Chỉ đăng xuất trên thiết bị đang dùng. Chưa có nút đăng xuất khỏi mọi thiết bị.

---

## Hồ sơ

### CN-HS-01 · Xem hồ sơ cá nhân

| | |
|---|---|
| **Màn hình** | Hồ sơ cá nhân (tab **Profile**) |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-09 |

**Mô tả**
Xem thông tin tài khoản (ảnh đại diện, họ tên, liên kết kết bạn, số lượng bạn bè) và các cài đặt của ứng dụng ở cùng một chỗ.

**Cách sử dụng**
Bấm tab **Profile** ở thanh điều hướng dưới cùng.

**Lưu ý**
- Thông tin lấy từ máy chủ mỗi khi đăng nhập; giữa các lần mở app trong cùng một phiên, ứng dụng hiện ngay dữ liệu đã lưu trên máy rồi mới âm thầm đồng bộ lại ở nền.
- Không còn hiển thị email hay số điện thoại ở đây — thay bằng liên kết kết bạn cá nhân (xem [CN-BB-01](#cn-bb-01--chia-sẻ-liên-kết-kết-bạn)).
- Tài khoản nằm trong danh sách quản trị viên sẽ thấy thêm mục **Quản trị** (xem [CN-QT-01](#cn-qt-01--cấu-hình-kênh-chia-sẻ)).
- Các mục **Đổi mật khẩu**, **Tiền tệ mặc định**, **Ngôn ngữ**, **Thông báo**, **Trợ giúp**, **Điều khoản** mới có giao diện, chưa hoạt động.

---

### CN-HS-02 · Chỉnh sửa hồ sơ và ảnh đại diện

| | |
|---|---|
| **Màn hình** | Hồ sơ cá nhân → hộp **Chỉnh sửa hồ sơ** |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-09 |

**Mô tả**
Đổi họ tên và ảnh đại diện.

**Cách sử dụng**
1. Ở tab **Profile**, chạm vào ảnh đại diện hoặc biểu tượng bút chì trên ảnh.
2. Đổi ảnh: chạm vào ảnh đại diện trong hộp thoại, chọn một ảnh trong thư viện. Chờ dòng *"Đang tải ảnh lên..."* biến mất.
3. Sửa **Họ và tên** nếu cần.
4. Bấm **Lưu**.

**Lưu ý**
- Thay đổi được lưu lên máy chủ ngay khi bấm **Lưu**: đăng nhập trên máy khác cũng thấy tên và ảnh mới.
- Chưa sửa được email hay số điện thoại — email cố định theo tài khoản đăng nhập, số điện thoại đã bỏ khỏi hồ sơ.
- Ảnh tối đa 5 MB, chỉ nhận tệp ảnh.
- Trong lúc ảnh đang tải lên hoặc đang lưu, nút **Lưu** và **Hủy** tạm khóa.

---

## Xác thực

### CN-XT-01 · Xác minh danh tính (eKYC)

| | |
|---|---|
| **Màn hình** | Hồ sơ cá nhân → **Xác minh danh tính** |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-12 |

**Mô tả**
Gắn tài khoản với một người thật bằng ảnh căn cước công dân (CCCD) hai mặt và ảnh chân dung. Mỗi CCCD chỉ xác minh được cho một tài khoản.

**Cách sử dụng**
1. Mở tab **Profile**, bấm **Xác minh danh tính** (dòng đầu tiên ở thẻ thứ nhất).
2. Đọc cách dữ liệu được xử lý, tích ô đồng ý xử lý dữ liệu sinh trắc học, bấm **Bắt đầu**.
3. Bấm **Chụp ảnh** lần lượt cho mặt trước CCCD, mặt sau CCCD và ảnh chân dung (camera trước). Bấm **Chụp lại** nếu ảnh mờ, **Tiếp tục** để sang bước sau.
4. Ở bước ảnh chân dung, bấm **Gửi xác minh** và chờ kết quả.
5. Đạt: dòng **Xác minh danh tính** hiện *"Đã xác minh · HỌ TÊN THEO CCCD"*. Chưa đạt: màn kết quả ghi lý do và số lần còn thử được, bấm **Thử lại**.
6. Đã xác minh, bấm vào dòng đó để xem họ tên theo CCCD và ngày xác minh, hoặc bấm **Huỷ xác minh**.

**Lưu ý**
- Hiện chạy với **nhà cung cấp eKYC giả lập**: máy chủ không nhận diện ảnh thật, mặc định luôn đạt, họ tên theo CCCD lấy từ tên hiển thị. Các kịch bản bị từ chối chỉ thử được qua Swagger (trường `mockScenario`).
- Chưa có bước chớp mắt/quay đầu trên máy; chống ảnh giả do nhà cung cấp eKYC phía máy chủ đảm nhận.
- Tối đa **5 lần thử mỗi 24 giờ**. Bị từ chối vì *"CCCD này đã được xác minh cho một tài khoản khác"* thì không có nút **Thử lại**.
- Ảnh CCCD không được lưu. Số CCCD chỉ lưu dạng mã băm. Ảnh chân dung lưu dạng mã hoá và bị xoá khi **Huỷ xác minh**.
- Cần đủ 18 tuổi và CCCD còn hạn.
- **Cần có mạng.**

---

### CN-XT-02 · Quét mặt khi đổi tài khoản nhận tiền

| | |
|---|---|
| **Màn hình** | Hồ sơ cá nhân → **Tài khoản nhận tiền** |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-12 |

**Mô tả**
Chặn người chiếm được phiên đăng nhập đổi tài khoản nhận tiền sang số của họ. Chỉ tài khoản đã xác minh danh tính mới khai báo được tài khoản nhận tiền, tên chủ tài khoản lấy theo họ tên trên CCCD, và đổi sang số khác phải quét khuôn mặt.

**Cách sử dụng**
1. Mở tab **Profile**, bấm **Tài khoản nhận tiền**. Chưa xác minh danh tính thì bấm **Xác minh ngay** trước (xem CN-XT-01).
2. Chọn ngân hàng, nhập số tài khoản. Ô **Tên chủ tài khoản** tự điền theo CCCD, không sửa được.
3. Bấm **Lưu**. Nếu đang đổi sang số khác, hộp **Xác nhận bằng khuôn mặt** hiện ra: bấm **Quét khuôn mặt** và chụp bằng camera trước.
4. Khớp mặt: tài khoản mới được lưu, mọi mã QR đang trỏ vào số cũ bị huỷ, và bạn nhận thông báo *"Tài khoản nhận tiền vừa được đổi"*. Không khớp: hộp ghi lý do và số lần còn thử, bấm **Quét lại**.

**Lưu ý**
- Khai báo lần đầu trong 15 phút sau khi xác minh danh tính thì không phải quét lại. Chỉ sửa lại tên, giữ nguyên số thì cũng không phải quét.
- Quét sai **5 lần trong 24 giờ** thì tạm khoá việc đổi tài khoản.
- Thông báo *"Tài khoản nhận tiền vừa được đổi"* không tắt được.
- Tên chủ tài khoản chỉ được so với CCCD, chưa tra cứu tên thật của tài khoản ngân hàng.
- Đang chạy **nhà cung cấp eKYC giả lập**: quét mặt luôn khớp; kịch bản không khớp chỉ thử được qua Swagger (`mockScenario`).
- **Cần có mạng.**

---

### CN-XT-03 · Chia sẻ hồ sơ cho tổ chức tín dụng

| | |
|---|---|
| **Màn hình** | Hồ sơ cá nhân → **Chia sẻ hồ sơ** |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-12 |

**Mô tả**
Tổ chức tín dụng chỉ xem được hồ sơ uy tín của người dùng khi người dùng đồng ý bằng khuôn mặt. Mỗi bước (yêu cầu, đồng ý, từ chối, rút lại) và mỗi lần tổ chức tín dụng đọc hồ sơ đều được ghi lại kèm mã băm để neo lên blockchain sau này.

**Cách sử dụng**
1. Khi có tổ chức tín dụng xin xem hồ sơ, bạn nhận thông báo *"Yêu cầu xem hồ sơ uy tín"*. Bấm vào, hoặc mở tab **Profile** → **Chia sẻ hồ sơ**.
2. Đọc 4 thông tin: **Ai xem**, **Xem gì**, **Để làm gì**, **Đến khi nào**.
3. Bấm **Đồng ý và quét mặt** rồi chụp khuôn mặt bằng camera trước, hoặc bấm **Từ chối**. Chưa xác minh danh tính thì app mở màn xác minh trước (xem CN-XT-01).
4. Đồng ý đang hiệu lực nằm ở mục **Đang cho xem**, có số lần tổ chức đó đã xem và lần xem gần nhất. Bấm **Rút lại đồng ý** để chặn họ xem tiếp.

**Hồ sơ gửi cho tổ chức tín dụng**
- Họ tên theo CCCD, ngày xác minh danh tính, ngày tạo tài khoản.
- Số liệu 12 tháng gần nhất từ các khoản trả nợ trong nhóm mà bạn là người trả: số lần trả đã được xác nhận, tỉ lệ trả xong trong 7 ngày, tổng tiền đã trả, khoản đang chờ, số lần bị từ chối xác nhận, số nhóm đang tham gia.
- Phạm vi *kèm lịch sử 12 tháng* có thêm số lần trả và số tiền theo từng tháng.
- **Không có điểm tín dụng**: chỉ gửi số liệu thật, tổ chức tín dụng tự chấm.

**Lưu ý**
- Rút lại không cần quét mặt. Từ lúc rút, tổ chức tín dụng nhận lỗi `CONSENT_REVOKED`.
- Đồng ý tối đa **30 ngày**, hết hạn thì tự hết hiệu lực.
- Chưa có tổ chức tín dụng thật. Quản trị viên gửi yêu cầu thử từ màn **Quản trị** → **Yêu cầu xem hồ sơ thử**, thay cho *"Công ty Tài chính Demo"*. API cho đối tác (`/partner/*`) dùng khoá ở biến `PARTNER_DEMO_API_KEY`.
- **Cần có mạng.**

---

## Giao diện

### CN-GD-01 · Chế độ sáng / tối

| | |
|---|---|
| **Màn hình** | Hồ sơ cá nhân → mục **Tùy chọn** |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-09 |

**Mô tả**
Chuyển toàn bộ ứng dụng giữa nền sáng và nền tối. Giao diện tối dễ nhìn hơn khi dùng ban đêm và tiết kiệm pin trên màn hình OLED.

**Cách sử dụng**
1. Mở tab **Profile**.
2. Ở mục **Tùy chọn**, bật hoặc tắt công tắc **Chế độ tối/sáng**.
3. Giao diện đổi ngay, không cần khởi động lại.

**Lưu ý**
- Lựa chọn được ghi nhớ khi tắt và mở lại ứng dụng.
- Lựa chọn chỉ lưu trên thiết bị này và bị xóa khi đăng xuất.

---

## Bạn bè

### CN-BB-01 · Chia sẻ liên kết kết bạn

| | |
|---|---|
| **Màn hình** | Hồ sơ cá nhân |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-09 |

**Mô tả**
Mỗi tài khoản có một liên kết kết bạn cố định, không hết hạn. Sao chép hoặc chia sẻ liên kết này cho người khác để họ gửi lời mời kết bạn với bạn.

**Cách sử dụng**
1. Mở tab **Profile**.
2. Xem số bạn bè hiện tại ngay dưới tên (không bấm được).
3. Bấm nút tròn **Sao chép liên kết** để chép liên kết vào bộ nhớ tạm, tự dán vào tin nhắn/ứng dụng khác.
4. Hoặc bấm **Chia sẻ liên kết** để mở bảng chọn kênh chia sẻ (SMS, Zalo, hoặc "Khác" mở bảng chia sẻ mặc định của điện thoại). Danh sách kênh do quản trị viên cấu hình, có thể thay đổi theo thời gian.

**Lưu ý**
- Đây là bước **gửi liên kết ra ngoài**; màn hình xem trước và bấm "Thêm bạn bè" khi có người **mở** liên kết đó chưa được xây trên ứng dụng di động, dù máy chủ đã sẵn sàng.
- Kênh **Zalo** hiện tự sao chép liên kết rồi cố mở app Zalo; nếu máy chưa cài Zalo hoặc mở không thành công, ứng dụng tự chuyển sang bảng chia sẻ mặc định của điện thoại.
- Gửi/nhận/chấp nhận lời mời kết bạn trực tiếp trong ứng dụng chưa có giao diện — xem [Sắp ra mắt](#sắp-ra-mắt). Danh sách bạn bè đã xem được, xem [CN-BB-02](#cn-bb-02--xem-danh-sách-bạn-bè).

---

### CN-BB-02 · Xem danh sách bạn bè

| | |
|---|---|
| **Màn hình** | Nhóm của tôi (tab **Groups**) → tab con **Bạn bè** |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-10 |

**Mô tả**
Xem danh sách những người đã kết bạn với bạn, kèm số lượng.

**Cách sử dụng**
1. Bấm tab **Groups** ở thanh điều hướng dưới cùng.
2. Chọn tab con **Bạn bè** (có hiển thị số lượng bên cạnh).

**Lưu ý**
- Danh sách chỉ để xem: mỗi dòng chỉ có ảnh đại diện và tên, **không bấm được**, chưa có thao tác nào (chưa mời vào nhóm, chưa xem chi tiết, chưa xóa bạn).
- **Cần có mạng.** Danh sách này không được lưu để xem ngoại tuyến, khác với danh sách nhóm và khoản chi.
- Muốn thêm bạn thì chia sẻ liên kết kết bạn ([CN-BB-01](#cn-bb-01--chia-sẻ-liên-kết-kết-bạn)); chưa có màn hình nhận và chấp nhận lời mời trong ứng dụng.

---

## Nhóm

### CN-NH-01 · Xem chi tiết nhóm

| | |
|---|---|
| **Màn hình** | Nhóm của tôi hoặc Trang chủ → chọn một nhóm |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-09 (cập nhật 2026-10) |

**Mô tả**
Xem tên nhóm, danh sách thành viên, tổng chi tiêu, số dư của bạn và 4 tab của một nhóm cụ thể (Khoản chi, Số dư, Thống kê, Nhật ký).

**Cách sử dụng**
1. Chạm một nhóm ở tab **Groups** (xem [CN-NH-07](#cn-nh-07--xem-danh-sách-nhóm-của-tôi)) hoặc trong mục **Nhóm của bạn** ở **Trang chủ**.
2. Màn **chi tiết nhóm** hiện ra: tên nhóm, hàng thành viên (tối đa 4 ảnh đại diện + tổng số thành viên), chip **Đang diễn ra** / **Đã lưu trữ**.
3. Thẻ **TỔNG CHI TIÊU NHÓM** hiện tổng tiền, thời điểm khoản chi gần nhất và chip số dư của bạn: **Bạn đã cân bằng** / **Bạn phải trả …** / **Bạn được nhận …**.
4. Chọn tab muốn xem: **Khoản chi** ([CN-KC-02](#cn-kc-02--xem-tìm-và-lọc-khoản-chi)), **Số dư** ([CN-TT-01](#cn-tt-01--xem-số-dư-nhóm)), **Thống kê**, **Nhật ký** ([CN-NH-02](#cn-nh-02--nhật-ký-hoạt-động-nhóm)).

**Lưu ý**
- Tab **Thống kê** vẫn là màn giữ chỗ, chỉ ghi "Sắp ra mắt".
- Trong 3 nút thao tác, chỉ **Thêm chi** hoạt động (mở form tạo khoản chi). **Giải quyết nợ** và **Nhắc nợ** chỉ hiện thông báo *"Tính năng đang được phát triển"*.
- **Xem được khi ngoại tuyến** nếu nhóm đã tải về máy ít nhất một lần; số liệu khi đó có nhãn **Số liệu tạm tính, chưa đồng bộ**. Chi tiết ở [CN-HT-02](#cn-ht-02--dùng-ứng-dụng-khi-ngoại-tuyến).
- Nhóm chưa từng tải về máy mà đang mất mạng: *"Chưa có dữ liệu ngoại tuyến cho nhóm này. Cần kết nối mạng một lần để tải."*
- Khi đang mở tab **Khoản chi** hoặc **Số dư**, ứng dụng tự đồng bộ lại nhóm mỗi 30 giây và dừng khi bạn chuyển ứng dụng khác.
- Nếu bạn bị xóa khỏi nhóm hoặc nhóm bị xóa, nhóm **tự biến mất** khỏi máy trong lượt đồng bộ kế tiếp mà không có thông báo nào.

---

### CN-NH-02 · Nhật ký hoạt động nhóm

| | |
|---|---|
| **Màn hình** | Chi tiết nhóm → tab **Nhật ký** |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-09 (cập nhật 2026-10) |

**Mô tả**
Xem dòng thời gian các sự kiện đã xảy ra trong nhóm: tạo nhóm, thành viên tham gia/rời nhóm, chuyển quyền trưởng nhóm, lưu trữ/bỏ lưu trữ nhóm, tạo/sửa/xóa khoản chi, ghi nhận và xác nhận thanh toán.

**Cách sử dụng**
1. Vào **chi tiết nhóm** ([CN-NH-01](#cn-nh-01--xem-chi-tiết-nhóm)).
2. Chọn tab **Nhật ký**. Phần đầu hiện **DÒNG THỜI GIAN HOẠT ĐỘNG** kèm chip tổng số sự kiện.
3. Danh sách sự kiện hiện theo thứ tự mới nhất trước, kèm tên người thực hiện, mô tả và thời gian.

**Lưu ý**
- Chỉ hiện **20 sự kiện gần nhất**; chưa có nút xem thêm cho các sự kiện cũ hơn. Chip tổng số có thể lớn hơn 20 — đó là tổng thật trên máy chủ, không phải số dòng đang hiện.
- Trang nhật ký mới nhất được lưu lại để **xem được khi ngoại tuyến**. Khi lượt tải mới thất bại mà vẫn còn bản lưu, phía trên hiện mốc *"Nhật ký cập nhật lúc …"*.
- Chưa từng tải nhật ký nhóm này mà đang mất mạng: *"Chưa có nhật ký ngoại tuyến cho nhóm này. Cần kết nối mạng một lần để tải."* Nếu máy có mạng nhưng máy chủ không phản hồi thì hiện *"Không thể kết nối máy chủ"* kèm nút thử lại.
- Nhật ký chỉ để xem: không lọc, không tìm, không bấm vào từng dòng được.
- Sự kiện không nhận diện được (loại hành động mới, chưa có giao diện riêng) sẽ hiện mã hành động kèm mô tả "đã thực hiện một thay đổi". Không tra được tên người thực hiện thì ghi "Một thành viên".

---

### CN-NH-03 · Thêm thành viên vào nhóm

| | |
|---|---|
| **Màn hình** | Chi tiết nhóm → biểu tượng **Cấu hình nhóm** → **Thêm thành viên** |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-09 |

**Mô tả**
Trưởng nhóm thêm thẳng bạn bè đã kết bạn vào nhóm, không cần gửi liên kết mời.

**Cách sử dụng**
1. Ở màn chi tiết nhóm, bấm biểu tượng **bánh răng** trên góc phải.
2. Bấm **Thêm thành viên**.
3. Trong danh sách bạn bè chưa ở nhóm, bấm **Thêm** ở người muốn mời.

**Lưu ý**
- Chỉ hiện được với tài khoản đang là trưởng nhóm.
- Chỉ chọn được trong danh sách bạn bè đã kết bạn, chưa có ô tìm theo tên/số điện thoại người lạ.
- Thêm xong không cần người kia xác nhận — vào nhóm ngay lập tức, khác với cách mời bằng liên kết/mã QR ([CN-NH-06](#cn-nh-06--chia-sẻ-liên-kết--mã-qr-mời-vào-nhóm)).

---

### CN-NH-04 · Chuyển quyền trưởng nhóm

| | |
|---|---|
| **Màn hình** | Chi tiết nhóm → biểu tượng **Cấu hình nhóm** → **Chuyển quyền trưởng nhóm** |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-09 |

**Mô tả**
Trưởng nhóm chuyển vai trò trưởng nhóm cho một thành viên khác; người chuyển trở thành thành viên thường.

**Cách sử dụng**
1. Ở màn chi tiết nhóm, bấm biểu tượng **bánh răng** → **Chuyển quyền trưởng nhóm**.
2. Tìm và chọn thành viên muốn chuyển quyền, bấm **Tiếp tục chuyển quyền**.
3. Đọc cảnh báo trong hộp xác nhận, bấm **Chuyển quyền** để hoàn tất hoặc **Hủy** để dừng lại.

**Lưu ý**
- Chỉ trưởng nhóm hiện tại mới thấy mục này, và nhóm phải có ít nhất một thành viên khác.
- Sau khi chuyển, không tự hoàn tác được — phải nhờ trưởng nhóm mới chuyển lại.

---

### CN-NH-05 · Cấu hình duyệt thành viên & rời nhóm

| | |
|---|---|
| **Màn hình** | Chi tiết nhóm → biểu tượng **Cấu hình nhóm** |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-09 |

**Mô tả**
Trưởng nhóm bật/tắt yêu cầu "cần duyệt" khi có người vào nhóm qua liên kết/mã QR. Mọi thành viên rời được nhóm mình đang tham gia.

**Cách sử dụng**
1. Ở màn chi tiết nhóm, bấm biểu tượng **bánh răng**.
2. Gạt công tắc **Cần duyệt yêu cầu vào nhóm** (chỉ trưởng nhóm thấy được).
3. Bấm **Rời nhóm**, xác nhận trong hộp thoại để rời khỏi nhóm.

**Lưu ý**
- Trưởng nhóm phải chuyển quyền cho người khác trước khi rời nhóm, nếu nhóm còn thành viên khác.
- Bật **Cần duyệt yêu cầu vào nhóm** mới chỉ đổi cấu hình phía máy chủ — màn hình danh sách yêu cầu chờ duyệt để trưởng nhóm chấp nhận/từ chối chưa được xây trên ứng dụng di động.

---

### CN-NH-06 · Chia sẻ liên kết & mã QR mời vào nhóm

| | |
|---|---|
| **Màn hình** | Chi tiết nhóm → biểu tượng **Cấu hình nhóm** → **Link nhóm** |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-09 |

**Mô tả**
Trưởng nhóm lấy liên kết sâu (deep link) của nhóm để chia sẻ, hoặc tạo mã QR có hạn dùng riêng để mời người khác vào nhóm.

**Cách sử dụng**
1. Ở màn chi tiết nhóm, bấm biểu tượng **bánh răng** → **Link nhóm**.
2. Bấm **Sao chép** hoặc **Chia sẻ** để gửi liên kết sâu của nhóm. Bấm **Tạo lại link** nếu muốn liên kết cũ mất hiệu lực.
3. Ở mục **Mã QR** (chỉ trưởng nhóm thấy), bấm **Tạo mã mới**, chọn hạn dùng (tối đa 30 ngày), rồi chia sẻ mã QR hiện ra.
4. Bấm **Thu hồi** ở một mã QR đang dùng để vô hiệu hóa mã đó ngay.

**Lưu ý**
- Đây là bước **tạo và chia sẻ** liên kết/mã QR phía trưởng nhóm; màn hình xem trước và tham gia nhóm khi có người **mở** liên kết hoặc quét mã QR đó chưa được xây trên ứng dụng di động, dù máy chủ đã sẵn sàng.
- Liên kết sâu không có hạn dùng và không tự đổi trừ khi bấm **Tạo lại link**. Mã QR luôn có hạn dùng và không sửa lại được sau khi tạo, chỉ thu hồi.

---

### CN-NH-07 · Xem danh sách nhóm của tôi

| | |
|---|---|
| **Màn hình** | Nhóm của tôi (tab **Groups**) |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-10 |

**Mô tả**
Xem mọi nhóm bạn đang tham gia, kèm vai trò, số khoản chi, tổng chi tiêu và số dư của bạn trong từng nhóm.

**Cách sử dụng**
1. Bấm tab **Groups** ở thanh điều hướng dưới cùng. Phần đầu ghi **Nhóm của tôi** và *"Bạn đang tham gia N nhóm chi tiêu"*.
2. Mỗi thẻ nhóm hiện: tên nhóm, dòng **Chủ nhóm · N khoản chi** hoặc **Thành viên · N khoản chi**, số dư của bạn với nhãn **Bạn cần nhận** / **Bạn nợ** / **Đã cân bằng**, và **Tổng chi: …** ở chân thẻ.
3. Chạm vào thẻ (hoặc **Xem chi tiết**) để vào chi tiết nhóm.
4. Kéo danh sách xuống để làm mới.

**Lưu ý**
- **Xem được khi ngoại tuyến** từ dữ liệu đã tải về máy. Nhóm chưa đồng bộ lần nào hiện **Chưa đồng bộ** và số dư là dấu **—**.
- Chưa có dữ liệu mà đang mất mạng: *"Chưa có dữ liệu ngoại tuyến. Cần kết nối mạng một lần để tải."* Chưa tham gia nhóm nào: *"Bạn chưa tham gia nhóm nào"*.
- Danh sách này hiện **toàn bộ** nhóm. Mục **Nhóm của bạn** ở **Trang chủ** cũng hiện cùng dữ liệu nhưng không có kéo-làm-mới.
- Số dư ở **Trang chủ** lấy từ máy chủ, còn ở màn này tính tại máy từ dữ liệu đã đồng bộ — hai chỗ có thể lệch nhau trong thời gian ngắn trước khi đồng bộ xong.
- Thanh điều hướng dưới cùng dùng nhãn tiếng Anh: **Home**, **Groups**, **Activity**, **Profile**. Tab **Activity** vẫn là màn giữ chỗ ("Hoạt động — Đang phát triển").

---

### CN-NH-08 · Tạo nhóm

| | |
|---|---|
| **Màn hình** | Nhóm của tôi → **Tạo nhóm**, hoặc Trang chủ → **Tạo nhóm** |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-10 |

**Mô tả**
Tạo một nhóm chi tiêu mới. Người tạo tự động trở thành trưởng nhóm.

**Cách sử dụng**
1. Ở tab **Groups**, bấm chữ **Tạo nhóm** góc trên phải hoặc nút **+** tròn góc dưới phải. (Ở **Trang chủ**, bấm **Tạo nhóm** trong mục **Thao tác nhanh** — cùng một hộp thoại.)
2. Nhập **Tên nhóm** (ví dụ: *Da Lat trip*), tối đa 150 ký tự. Ảnh đại diện nhóm tự lấy chữ cái đầu của tên.
3. Chọn **Loại nhóm**: Du lịch / Ăn uống / Sinh hoạt / Dã ngoại / Khác.
4. Bấm **Tạo nhóm**. Tạo xong, ứng dụng vào thẳng màn chi tiết nhóm mới.

**Lưu ý**
- **Cần có mạng** — tạo nhóm gọi thẳng máy chủ, không vào hàng đợi ngoại tuyến như khoản chi.
- Trường **Loại nhóm** hiện **chưa được lưu**: máy chủ chưa nhận trường này, nên chọn gì cũng không ảnh hưởng và không xem lại được sau khi tạo.
- Bỏ trống tên hoặc chỉ nhập khoảng trắng thì báo *"Nhập tên nhóm"*.
- Chưa có chức năng đổi tên, đổi ảnh, lưu trữ hay xóa nhóm trên ứng dụng.

---

## Khoản chi

### CN-KC-01 · Tạo khoản chi và chia tiền

| | |
|---|---|
| **Màn hình** | Chi tiết nhóm → **Thêm chi**, hoặc Trang chủ → **Thêm chi tiêu** |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-10 |

**Mô tả**
Ghi một khoản chi của nhóm và chia tiền cho các thành viên theo 4 cách: chia đều, phần trăm, số tiền tùy chỉnh, hoặc theo suất. Ứng dụng tự tính phần mỗi người phải chịu và cập nhật số dư nhóm.

**Cách sử dụng**
1. Vào chi tiết nhóm, bấm **Thêm chi**. (Hoặc ở **Trang chủ** bấm **Thêm chi tiêu**, rồi chọn nhóm ở ô **Thuộc nhóm**.)
2. Nhập **Tên khoản chi** (bắt buộc) và **Mô tả (không bắt buộc)**.
3. Nhập **Số tiền (VNĐ)** — chỉ nhận số nguyên, không dấu thập phân.
4. Chọn **Người trả tiền** — mặc định là bạn, nhưng chọn được người khác nếu họ trả hộ.
5. Chọn **Thời điểm chi** (mặc định là lúc hiện tại).
6. Chọn **Phương thức chia** và nhập phần chia:
   - **Chia đều** — tích chọn những người cùng chịu (mặc định tích hết). Phần dư do làm tròn dồn cho người trả tiền.
   - **Phần trăm** — nhập % cho từng người, tổng phải đúng **100%**.
   - **Tùy chỉnh** — nhập số tiền cho từng người, tổng phải **đúng bằng** số tiền khoản chi.
   - **Theo suất** — nhập số tiền cố định cho một số người; tổng không được vượt số tiền khoản chi, phần **còn lại** tự thuộc về người trả tiền.
7. Xem phần chia từng người hiện ngay bên dưới. Nếu còn lệch, ứng dụng ghi rõ lỗi và nút lưu bị khóa.
8. (Không bắt buộc) Bấm **Chọn ảnh** ở mục **Ảnh hóa đơn** để đính kèm ảnh từ thư viện.
9. Bấm **Lưu khoản chi**.

**Lưu ý**
- **Dùng được hoàn toàn khi ngoại tuyến** (trừ ảnh hóa đơn). Khoản chi được lưu vào máy và gửi lên khi có mạng; màn hình đóng ngay, không phải chờ máy chủ. Thông báo tương ứng:
  - đang có mạng: *"Đã thêm khoản chi"*
  - máy mất mạng: *"Đã lưu, sẽ đồng bộ khi có mạng"*
  - máy có mạng nhưng máy chủ không phản hồi: *"Đã lưu, sẽ đồng bộ khi máy chủ phản hồi lại"*
  Cách theo dõi và xử lý các khoản chi này ở [CN-KC-04](#cn-kc-04--xử-lý-khoản-chi-chưa-đồng-bộ).
- **Ảnh hóa đơn cần có mạng**: ngoại tuyến thì nút **Chọn ảnh** bị khóa kèm chú thích *"Cần mạng để đính kèm ảnh — có thể thêm sau khi đồng bộ"*. Ảnh chỉ chọn từ **thư viện**, chưa chụp trực tiếp bằng camera được, và chưa xóa được ảnh đã đính kèm.
- Nút **Lưu khoản chi** bị khóa (màu xám) khi chưa nhập số tiền hoặc phần chia còn lệch. Thiếu thông tin bắt buộc thì báo *"Điền đủ tên khoản chi, số tiền và người trả tiền"*.
- Nhãn **Theo suất** dễ hiểu nhầm: ô nhập là **số tiền**, không phải số suất kiểu 1/2/3.
- Chọn được **thời điểm trong tương lai** — ứng dụng không chặn.
- Chưa có trường **danh mục** cho khoản chi.
- Nhóm đã lưu trữ không hiện trong danh sách chọn nhóm.

---

### CN-KC-02 · Xem, tìm và lọc khoản chi

| | |
|---|---|
| **Màn hình** | Chi tiết nhóm → tab **Khoản chi** |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-10 |

**Mô tả**
Xem mọi khoản chi của nhóm kèm phần tiền bạn phải chịu hoặc được nhận, tìm theo từ khóa và lọc theo thời gian, trạng thái, người trả, người chịu.

**Cách sử dụng**
1. Vào chi tiết nhóm, chọn tab **Khoản chi (N)**.
2. Mỗi dòng hiện: tên khoản chi, chip **Đang mở** / **Đã khóa**, *"Đã trả bởi … · thời gian"*, *"Chia N người"*, tổng tiền, và phần của bạn: **… · Bạn cần nhận** (xanh) hoặc **… · Bạn nợ** (đỏ).
3. Tìm kiếm: gõ vào ô tìm phía trên. Tìm được cả tên và mô tả, **không cần dấu** — gõ "ca phe" vẫn khớp "Cà phê".
4. Lọc: bấm biểu tượng **Bộ lọc**, rồi chọn:
   - **Khoảng thời gian** — **Từ ngày** / **Đến ngày**
   - **Trạng thái** — **Đang mở** / **Đã khóa**
   - **Người đã trả** — tích chọn thành viên
   - **Thành viên phải chịu** — tích chọn thành viên
   Bấm **Áp dụng**.
5. Các điều kiện đang áp hiện thành chip phía trên; bấm dấu **x** để bỏ từng điều kiện hoặc **Xóa tất cả**.
6. Dòng **Tổng cộng (N)** hiện số khoản chi và tổng tiền của tập đang lọc.

**Lưu ý**
- **Dùng được khi ngoại tuyến**: tìm và lọc chạy trên dữ liệu đã tải về máy, không gọi máy chủ.
- **Lọc theo "Đến ngày" tính tới 00:00 của ngày đó**, nên chọn **Đến ngày** là hôm nay sẽ **loại** các khoản chi phát sinh trong hôm nay. Muốn bao gồm hôm nay thì chọn ngày mai.
- Chưa lọc theo **danh mục** (máy chủ có hỗ trợ nhưng ứng dụng chưa có danh sách danh mục).
- Danh sách nạp dần 50 dòng mỗi lần cuộn, không có phân trang hiện rõ.
- **Chưa mở được màn chi tiết một khoản chi** — bấm vào dòng đã đồng bộ không có tác dụng (chỉ dòng chưa đồng bộ mới mở bảng thao tác). **Chưa có chức năng xóa** khoản chi đã đồng bộ.
- Khoản chi bị máy chủ từ chối vẫn hiện trong danh sách nhưng **không** tính vào tổng tiền và số đếm.
- Danh sách rỗng: *"Nhóm chưa có khoản chi nào"*; lọc không ra kết quả: *"Không tìm thấy khoản chi nào khớp"*.

---

### CN-KC-03 · Sửa khoản chi đã đồng bộ

| | |
|---|---|
| **Màn hình** | Chi tiết nhóm → tab **Khoản chi** → biểu tượng bút chì ở dòng khoản chi |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-10 |

**Mô tả**
Người tạo khoản chi sửa lại thông tin đã ghi: tên, mô tả, số tiền, người trả, thời điểm, phần chia và ảnh hóa đơn.

**Cách sử dụng**
1. Ở tab **Khoản chi**, bấm biểu tượng **bút chì** bên cạnh số tiền của dòng cần sửa.
2. Form **Sửa khoản chi** mở ra với dữ liệu cũ đã điền sẵn.
3. Sửa những gì cần đổi, bấm **Lưu thay đổi**. Thành công thì báo *"Đã lưu thay đổi"*.

**Lưu ý**
- **Chỉ người tạo khoản chi** thấy nút sửa (không phải trưởng nhóm, không phải người trả tiền). Người khác không thấy nút này.
- **Cần có mạng.** Ngoại tuyến thì nút bị khóa, chú thích *"Cần có mạng để sửa khoản chi"* (máy mất mạng) hoặc *"Không kết nối được máy chủ"* (máy chủ không phản hồi). Khác với tạo mới, sửa **không** đi qua hàng đợi ngoại tuyến.
- Khoản chi **Đã khóa** (nhóm đã có thanh toán hoàn tất) chỉ sửa được **tên, mô tả và ảnh hóa đơn**; form ghi rõ: *"Khoản chi đã khóa (nhóm đã có thanh toán) — chỉ sửa được tên, mô tả và ảnh hóa đơn. Tạo khoản chi mới nếu cần bù số tiền chênh lệch."*
- Khoản chi chia theo **Phần trăm** hoặc **Theo suất**: các ô nhập mở ra **trống**, vì hệ thống chỉ lưu số tiền đã tính chứ không lưu % hay số suất ban đầu. Nếu muốn đổi số tiền hoặc người trả thì phải nhập lại toàn bộ phần chia. Kiểu **Chia đều** và **Tùy chỉnh** thì điền lại đầy đủ.
- Nếu hai người sửa cùng lúc, người sau nhận thông báo lỗi và phải tải lại.

---

### CN-KC-04 · Xử lý khoản chi chưa đồng bộ

| | |
|---|---|
| **Màn hình** | Chi tiết nhóm → tab **Khoản chi** → chạm dòng chưa đồng bộ |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-10 |

**Mô tả**
Theo dõi những khoản chi đã lưu trên máy nhưng chưa gửi được lên máy chủ, sửa hoặc xóa chúng ngay cả khi ngoại tuyến, và xử lý khoản chi bị máy chủ từ chối.

**Cách sử dụng**
1. Ở tab **Khoản chi**, dòng chưa đồng bộ có chip trạng thái: **Chờ đồng bộ**, **Đang gửi…**, hoặc **Chưa lưu được lên máy chủ** (viền đỏ, số tiền bị gạch ngang).
2. Chạm vào dòng đó để mở bảng thao tác.
3. Với khoản chi **đang chờ**: bấm **Sửa** để mở lại form, hoặc **Xóa** để bỏ hẳn.
4. Với khoản chi **bị từ chối**: đọc lý do và gợi ý, rồi chọn **Gửi lại**, **Sửa và gửi lại**, hoặc **Bỏ**.

**Lưu ý**
- **Sửa và xóa khoản chi chưa đồng bộ dùng được khi ngoại tuyến** — vì nó chỉ nằm trên máy, chưa từng lên máy chủ.
- Trong lúc đang gửi, hai nút **Sửa** và **Xóa** tạm khóa. Nếu khoản chi vừa kịp gửi lên thì báo *"Khoản chi vừa được gửi lên máy chủ. Cần có mạng để sửa."* và từ đó phải sửa theo [CN-KC-03](#cn-kc-03--sửa-khoản-chi-đã-đồng-bộ).
- Xóa là **mất vĩnh viễn**: *"Khoản chi này chưa từng được lưu lên máy chủ. Bỏ đi sẽ mất vĩnh viễn."*
- Lý do bị từ chối quyết định những nút bạn được dùng: *"Bạn không còn là thành viên nhóm này"* và *"Nhóm không còn tồn tại"* chỉ cho **Bỏ**; *"Nhóm đã được lưu trữ trong lúc bạn ngoại tuyến"* cho **Gửi lại** sau khi chủ nhóm bỏ lưu trữ; *"Người trả tiền đã rời nhóm"* và *"Có người chịu đã rời nhóm hoặc phần chia không còn hợp lệ"* cho **Sửa và gửi lại**.
- Khoản chi bị từ chối **không** được tính vào số dư, tổng chi tiêu và số khoản chi của nhóm — để số liệu không sai lệch.
- Khi sửa khoản chi trong hàng đợi, form điền lại **đầy đủ** cả phần trăm và số suất gốc (khác với hạn chế ở [CN-KC-03](#cn-kc-03--sửa-khoản-chi-đã-đồng-bộ)).
- Khoản chi trong hàng đợi **chỉ bạn thấy** và **sống qua đăng xuất/đăng nhập**: đăng nhập tài khoản khác sẽ không thấy (nhưng không bị xóa), đăng nhập lại đúng tài khoản thì vẫn còn và tự gửi tiếp.
- Hệ thống dùng khóa chống trùng nên dù mở/tắt ứng dụng giữa lúc đang gửi, khoản chi cũng **chỉ được ghi một lần** trên máy chủ.

---

## Thanh toán

### CN-TT-01 · Xem số dư nhóm

| | |
|---|---|
| **Màn hình** | Chi tiết nhóm → tab **Số dư** |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-10 |

**Mô tả**
Xem số dư công nợ của từng thành viên trong nhóm: ai đang nợ nhóm, ai đang được nhận, và bao nhiêu.

**Cách sử dụng**
1. Vào chi tiết nhóm, chọn tab **Số dư**.
2. Danh sách thành viên hiện kèm số dư, sắp theo thứ tự giảm dần. Số **dương** (xanh) nghĩa là nhóm đang nợ người đó; số **âm** (đỏ) nghĩa là người đó đang nợ nhóm.
3. Bấm **Kế hoạch thanh toán** để xem gợi ý chuyển khoản ([CN-TT-02](#cn-tt-02--gợi-ý-thanh-toán-và-ghi-nhận-đã-trả)).

**Lưu ý**
- **Xem được khi ngoại tuyến**: số dư được tính ngay trên máy từ khoản chi và thanh toán đã đồng bộ.
- Nhóm không còn công nợ: *"Nhóm đã cân bằng"*.
- Nút **Kế hoạch thanh toán** chỉ hiện khi bạn là thành viên của nhóm.
- Nếu có thanh toán chờ bạn xác nhận, phía trên hiện băng *"Có N thanh toán chờ bạn xác nhận"*.
- Khi tab đang mở, ứng dụng tự đồng bộ lại mỗi 30 giây.

---

### CN-TT-02 · Gợi ý thanh toán và ghi nhận đã trả

| | |
|---|---|
| **Màn hình** | Chi tiết nhóm → tab **Số dư** → **Kế hoạch thanh toán** |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-10 |

**Mô tả**
Xem gợi ý chuyển khoản sao cho nhóm cân bằng với **ít lần chuyển nhất**, và ghi nhận việc đã trả tiền theo quy trình hai bước: bên trả báo đã chuyển, bên nhận xác nhận đã nhận.

**Cách sử dụng**
1. Ở tab **Số dư**, bấm **Kế hoạch thanh toán**.
2. Phần **Gợi ý của hệ thống** hiện từng cặp *người trả → người nhận* kèm **Số tiền đề xuất**, và tổng số giao dịch cần thiết.
3. Nếu bạn là bên phải trả, bấm **Tôi đã chuyển** sau khi đã chuyển tiền thật. Khoản đó chuyển sang chờ bên nhận xác nhận.
4. Phần **Yêu cầu từ thành viên** là các yêu cầu đang chờ **bạn** trả: bấm **Trả** để báo đã chuyển, hoặc **Từ chối**.
5. Phần **Đang chờ xác nhận** là các khoản đã báo chuyển: nếu bạn là bên nhận, bấm **Xác nhận đã nhận** hoặc **Từ chối**; nếu bạn là bên trả, bấm **Hủy**.

**Lưu ý**
- **Cần có mạng** cho mọi thao tác ở màn này. Ngoại tuyến thì các nút bị khóa kèm dòng *"Cần có mạng để thực hiện"* (máy mất mạng) hoặc *"Không kết nối được máy chủ. Vui lòng thử lại sau."* (máy chủ không phản hồi). Thanh toán **không** có hàng đợi ngoại tuyến như khoản chi.
- Gợi ý lấy từ máy chủ nên **không xem được khi ngoại tuyến**, dù số dư ở [CN-TT-01](#cn-tt-01--xem-số-dư-nhóm) vẫn xem được.
- Gợi ý dùng thuật toán **xấp xỉ** — ứng dụng ghi rõ: *"Hệ thống gợi ý cách chuyển ít lần nhất bằng thuật toán xấp xỉ, nên có thể không phải phương án có ít giao dịch nhất tuyệt đối."*
- Hệ thống **chỉ ghi nhận thủ công**, không tự đối soát ngân hàng, không tạo mã QR chuyển khoản. Tiền thật phải chuyển bên ngoài ứng dụng.
- Nút **Tôi đã chuyển** chỉ hiện trên gợi ý mà **bạn** là bên phải trả.
- **Chưa có màn lịch sử thanh toán**: chỉ thấy các khoản đang chờ. Thanh toán đã hoàn tất, bị từ chối hoặc đã hủy chỉ xem lại được qua tab **Nhật ký** ([CN-NH-02](#cn-nh-02--nhật-ký-hoạt-động-nhóm)).
- Ca "yêu cầu đã được bên trả báo chuyển mà bên nhận muốn hủy" hiện **chưa có nút** trên ứng dụng.

---

### CN-TT-03 · Tạo yêu cầu thanh toán

| | |
|---|---|
| **Màn hình** | Kế hoạch thanh toán → **Tạo yêu cầu thanh toán** |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-10 |

**Mô tả**
Nhắc một thành viên đang nợ nhóm trả tiền cho bạn, với số tiền bạn tự đề xuất.

**Cách sử dụng**
1. Ở màn **Kế hoạch thanh toán**, bấm **Tạo yêu cầu thanh toán** ở dưới cùng.
2. Ở mục **NGƯỜI TRẢ**, chọn một thành viên trong danh sách (chỉ hiện người **đang nợ nhóm**, kèm số tiền họ đang nợ).
3. Nhập **SỐ TIỀN ĐỀ XUẤT**. Chip bên dưới cho biết mức **Tối đa** được phép.
4. Bấm **Gửi yêu cầu**. Yêu cầu chuyển sang danh sách chờ người đó trả.

**Lưu ý**
- **Cần có mạng.**
- Mức **tối đa** là giá trị nhỏ hơn giữa *số tiền người đó đang nợ nhóm* và *số tiền bạn đang được nhận*. Vượt mức thì báo *"Vượt mức tối đa …"*.
- Chỉ chọn được người **đang nợ nhóm** và không phải chính bạn. Nếu bạn không có khoản nào được nhận thì báo *"Bạn không có khoản nào được nhận trong nhóm này"*; nếu không ai đang nợ nhóm thì báo *"Không có thành viên nào đang nợ nhóm"*.
- Giữa hai người chỉ có **một** yêu cầu đang chờ: tạo thêm sẽ báo *"Giữa hai người đã có yêu cầu đang chờ."*
- Ô số tiền không chặn cứng ký tự lạ như ở form khoản chi, nhập sai sẽ báo *"Số tiền không hợp lệ"*.

---

## Quản trị

### CN-QT-01 · Cấu hình kênh chia sẻ

| | |
|---|---|
| **Màn hình** | Hồ sơ cá nhân → mục **Quản trị** |
| **Trạng thái** | Hoạt động một phần |
| **Phát hành** | 2026-09 |

**Mô tả**
Quản trị viên xem, thêm, sửa, bật/tắt các kênh hiện ra trong bảng chia sẻ liên kết kết bạn ([CN-BB-01](#cn-bb-01--chia-sẻ-liên-kết-kết-bạn)) — không cần phát hành lại ứng dụng khi thêm kênh mới.

**Cách sử dụng**
1. Đăng nhập bằng tài khoản nằm trong danh sách quản trị viên.
2. Mở tab **Profile**, mục **Quản trị** chỉ hiện với tài khoản này.
3. Trong danh sách **Kênh chia sẻ liên kết kết bạn**, gạt công tắc để bật/tắt một kênh.
4. Bấm vào một kênh để sửa, hoặc bấm nút **+** để thêm kênh mới: đặt mã kênh, tên hiển thị, kiểu mở kênh và mẫu URL (nếu cần), rồi bấm **Lưu**.

**Lưu ý**
- Danh sách quản trị viên hiện cấu hình bằng email ở phía máy chủ, chưa có màn hình để tự thêm/bớt quản trị viên khác.
- Mã kênh không sửa được sau khi tạo; không có thao tác xóa kênh, chỉ tắt.
- Đang có báo cáo trạng thái bật/tắt đôi khi không phản ánh đúng ngay trên một số máy — đang tìm nguyên nhân.
- Hai mục **Cấu hình hệ thống** và **Đẩy thông báo** trên cùng màn hình mới chỉ có giao diện, ghi rõ "Đang trong quá trình phát triển".

---

## Hệ thống

### CN-HT-01 · Chế độ bảo trì

| | |
|---|---|
| **Màn hình** | Toàn ứng dụng |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-09 |

**Mô tả**
Khi bật chế độ bảo trì, ứng dụng chặn toàn bộ thao tác và hiện màn hình thông báo, buộc người dùng thoát ứng dụng.

**Cách sử dụng**
Không có thao tác cho người dùng — màn hình bảo trì tự hiện khi mở ứng dụng nếu chế độ này đang bật, kèm nút **Thoát ứng dụng**.

**Lưu ý**
- Đây là cờ cấu hình lúc build ứng dụng, không bật/tắt được lúc đang chạy — bật/tắt cần build và phát hành lại ứng dụng.
- Nội dung thông báo hiển thị tùy chỉnh được khi build.

---

### CN-HT-02 · Dùng ứng dụng khi ngoại tuyến

| | |
|---|---|
| **Màn hình** | Toàn ứng dụng |
| **Trạng thái** | Hoạt động |
| **Phát hành** | 2026-10 |

**Mô tả**
Ứng dụng lưu dữ liệu nhóm trên máy nên vẫn xem và ghi khoản chi được khi mất mạng, rồi tự đồng bộ khi mạng trở lại. Ứng dụng phân biệt rõ **máy mất mạng** và **máy chủ không phản hồi** để không báo sai cho người dùng.

**Cách sử dụng**
Không cần thao tác gì. Khi máy mất mạng, phía trên cùng ứng dụng hiện thanh **Ngoại tuyến** — hoặc **Ngoại tuyến · dữ liệu cập nhật lúc …** nếu đã từng đồng bộ. Mạng trở lại thì ứng dụng tự gửi hàng đợi rồi tải dữ liệu mới, không cần bấm gì.

**Lưu ý**
- **Xem được khi ngoại tuyến:** danh sách nhóm, chi tiết nhóm và thành viên, toàn bộ khoản chi và thanh toán đã đồng bộ, số dư và tổng chi tiêu (tính tại máy), tìm và lọc khoản chi, và 20 sự kiện nhật ký gần nhất của mỗi nhóm.
- **Ghi được khi ngoại tuyến:** chỉ **tạo khoản chi** ([CN-KC-01](#cn-kc-01--tạo-khoản-chi-và-chia-tiền)), cùng với sửa/xóa những khoản chi còn trong hàng đợi ([CN-KC-04](#cn-kc-04--xử-lý-khoản-chi-chưa-đồng-bộ)).
- **Cần có mạng:** tạo nhóm, rời nhóm, thêm thành viên, chuyển quyền trưởng nhóm, cấu hình nhóm, link/mã QR mời, sửa khoản chi đã đồng bộ, mọi thao tác thanh toán, danh sách bạn bè, và ảnh hóa đơn.
- Mỗi nhóm cần **tải về máy ít nhất một lần** khi có mạng; chưa tải thì ngoại tuyến không xem được gì của nhóm đó.
- Khi số liệu chưa chắc đã khớp máy chủ, ứng dụng ghi nhãn **Số liệu tạm tính, chưa đồng bộ**.
- Thanh **Ngoại tuyến** chỉ hiện khi **máy** mất mạng. Nếu máy có mạng mà máy chủ không phản hồi thì không có thanh này — bạn vẫn dùng dữ liệu đã lưu bình thường, và ứng dụng tự thử lại máy chủ mỗi 20 giây.
- Ứng dụng tự đồng bộ khi: có mạng trở lại, mở lại ứng dụng từ chế độ chờ, và sau khi đăng nhập. **Chưa đồng bộ được khi ứng dụng đã tắt hẳn.**
- Hàng đợi khoản chi **không bị xóa khi đăng xuất** và chỉ hiện với đúng chủ của nó.
- Dữ liệu lưu trên máy **không tự hết hạn**; nó chỉ bị xóa khi bạn rời nhóm, bị xóa khỏi nhóm, hoặc nhóm bị xóa.
- **Chưa làm:** xử lý xung đột khi cùng một khoản chi bị sửa ở hai nơi, và màn hình tổng hợp trạng thái đồng bộ — xem [Sắp ra mắt](#sắp-ra-mắt).

---

## Sắp ra mắt

Các phần dưới đây đã có trên màn hình nhưng **chưa hoạt động**, hoặc đang được xây dựng:

| Phần | Hiện trạng |
|---|---|
| Trang chủ — thẻ **Tổng số dư của bạn** | Số liệu minh họa cố định, chưa nối dữ liệu thật. Chip **Đã đồng bộ** cũng là nhãn tĩnh |
| Trang chủ — tên và ảnh đại diện ở đầu màn | Cố định sẵn, chưa lấy từ tài khoản đang đăng nhập |
| Trang chủ — hai tab **Trang chủ** / **Nhóm của tôi** ở đầu màn | Chỉ là giao diện, chuyển tab không đổi nội dung |
| Trang chủ — nút **Thanh toán**, biểu tượng chuông thông báo | Bấm không có tác dụng |
| Tab **Activity** (thanh điều hướng dưới cùng) | Màn giữ chỗ: "Hoạt động — Đang phát triển" |
| Tab **Thống kê** trong nhóm | Màn giữ chỗ: "Sắp ra mắt" |
| Nút **Giải quyết nợ**, **Nhắc nợ** trong nhóm | Hiện thông báo "Tính năng đang được phát triển" |
| Màn chi tiết một khoản chi, xóa khoản chi đã đồng bộ | Chưa có giao diện |
| Danh mục khoản chi (gán và lọc theo danh mục) | Máy chủ đã hỗ trợ lọc, ứng dụng chưa có danh sách danh mục |
| Lịch sử thanh toán đã hoàn tất / bị từ chối | Chưa có giao diện; tạm xem qua tab **Nhật ký** |
| Ghi nhận thanh toán bằng mã QR hoặc đối soát chuyển khoản | Chưa bắt đầu |
| Trường **Loại nhóm** khi tạo nhóm | Có trên giao diện nhưng chưa lưu được (máy chủ chưa nhận) |
| Đổi tên, đổi ảnh, lưu trữ, xóa nhóm | Chưa có giao diện |
| Gửi/nhận/chấp nhận lời mời kết bạn trong ứng dụng | Máy chủ đã sẵn sàng, chưa có giao diện (danh sách bạn bè đã xem được, xem [CN-BB-02](#cn-bb-02--xem-danh-sách-bạn-bè)) |
| Mở liên kết kết bạn để xem trước và thêm bạn (người nhận liên kết) | Chưa bắt đầu |
| Mở liên kết sâu hoặc quét mã QR nhóm để xem trước và tham gia (phía người được mời) | Máy chủ đã sẵn sàng, chưa có giao diện |
| Danh sách yêu cầu vào nhóm chờ trưởng nhóm duyệt/từ chối | Máy chủ đã sẵn sàng, chưa có giao diện |
| Xử lý xung đột khi sửa cùng một khoản chi ở hai nơi, màn tổng hợp trạng thái đồng bộ | Đang phát triển (tiếp nối [CN-HT-02](#cn-ht-02--dùng-ứng-dụng-khi-ngoại-tuyến)) |
| Đồng bộ khi ứng dụng đã tắt hẳn | Chưa bắt đầu |
| Thông báo | Chưa bắt đầu |

---

## Hướng dẫn cập nhật tài liệu

Làm xong một chức năng thì cập nhật tài liệu này **trong cùng lần commit**:

1. Thêm một dòng vào bảng [Danh sách chức năng](#danh-sách-chức-năng).
2. Thêm một mục chi tiết vào đúng nhóm, theo mẫu dưới đây.
3. Nếu chức năng đó đang nằm trong [Sắp ra mắt](#sắp-ra-mắt) thì xóa dòng tương ứng.
4. Sửa ngày **Cập nhật lần cuối** ở đầu tài liệu.

**Quy ước mã chức năng:** `CN-<nhóm>-<số thứ tự>`. Mã đã cấp thì không đổi và không dùng lại, kể cả khi chức năng bị gỡ, vì module tài liệu trong ứng dụng sẽ dùng mã này để liên kết.

| Mã nhóm | Nhóm |
|---|---|
| `TK` | Tài khoản |
| `HS` | Hồ sơ |
| `XT` | Xác thực |
| `GD` | Giao diện |
| `NH` | Nhóm |
| `KC` | Khoản chi |
| `TT` | Thanh toán |
| `BB` | Bạn bè |
| `TB` | Thông báo |
| `BC` | Thống kê, báo cáo |
| `QT` | Quản trị |
| `HT` | Hệ thống |

**Mẫu một chức năng** — giữ đúng thứ tự và tên các mục để module tài liệu đọc tự động được:

```markdown
### CN-XX-00 · Tên chức năng

| | |
|---|---|
| **Màn hình** | Tên màn hình → phần cụ thể |
| **Trạng thái** | Hoạt động / Hoạt động một phần |
| **Phát hành** | YYYY-MM |

**Mô tả**
Chức năng giúp người dùng làm được gì, trong 1–3 câu.

**Cách sử dụng**
1. Bước thứ nhất, ghi đúng tên nút như trên màn hình.
2. Bước tiếp theo.

**Lưu ý**
- Giới hạn, quy tắc, hoặc điều người dùng dễ hiểu nhầm.
```
