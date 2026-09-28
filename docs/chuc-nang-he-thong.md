# Tài liệu chức năng hệ thống

**Ứng dụng:** Quản lý chi tiêu, chia tiền và theo dõi công nợ nhóm
**Cập nhật lần cuối:** 2026-09-26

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
| [CN-GD-01](#cn-gd-01--chế-độ-sáng--tối) | Chế độ sáng / tối | Giao diện | Hoạt động |
| [CN-BB-01](#cn-bb-01--chia-sẻ-liên-kết-kết-bạn) | Chia sẻ liên kết kết bạn | Bạn bè | Hoạt động một phần |
| [CN-QT-01](#cn-qt-01--cấu-hình-kênh-chia-sẻ) | Cấu hình kênh chia sẻ | Quản trị | Hoạt động một phần |
| [CN-HT-01](#cn-ht-01--chế-độ-bảo-trì) | Chế độ bảo trì | Hệ thống | Hoạt động |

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
- Danh sách bạn bè đầy đủ, gửi/nhận/chấp nhận lời mời kết bạn trực tiếp trong ứng dụng chưa có giao diện — xem [Sắp ra mắt](#sắp-ra-mắt).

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

## Sắp ra mắt

Các phần dưới đây đã có trên màn hình nhưng **chưa hoạt động**, hoặc đang được xây dựng:

| Phần | Hiện trạng |
|---|---|
| Trang chủ | Số dư và danh sách nhóm đang là dữ liệu minh họa. Các nút **Thêm chi tiêu**, **Tạo nhóm**, **Thanh toán** chưa hoạt động |
| Tab Nhóm | Đang phát triển. Phía máy chủ đã hỗ trợ tạo nhóm, thêm/xóa thành viên, lưu trữ nhóm |
| Tab Hoạt động | Đang phát triển |
| Ghi khoản chi và chia tiền | Đang phát triển |
| Số dư và gợi ý thanh toán | Đang phát triển |
| Danh sách bạn bè, gửi/nhận/chấp nhận lời mời kết bạn trong ứng dụng | Máy chủ đã sẵn sàng, chưa có giao diện |
| Mở liên kết kết bạn để xem trước và thêm bạn (người nhận liên kết) | Chưa bắt đầu |
| Mời vào nhóm bằng deep link (trưởng nhóm duyệt) và mã QR (vào thẳng, có hạn, thu hồi được) | Máy chủ đã sẵn sàng, chưa có giao diện |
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
