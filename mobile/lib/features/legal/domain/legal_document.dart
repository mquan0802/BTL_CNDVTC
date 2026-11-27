class LegalSection {
  const LegalSection({required this.title, required this.paragraphs});

  final String title;
  final List<String> paragraphs;
}

class LegalDocument {
  const LegalDocument({required this.title, required this.sections});

  final String title;
  final List<LegalSection> sections;
}

const legalAppNameToken = '{{appName}}';

const legalDocuments = <LegalDocument>[
  LegalDocument(
    title: 'Điều khoản dịch vụ',
    sections: [
      LegalSection(
        title: '1. Phạm vi và chấp nhận điều khoản',
        paragraphs: [
          'Điều khoản này áp dụng khi bạn truy cập hoặc sử dụng $legalAppNameToken để ghi nhận khoản chi, chia tiền, theo dõi công nợ nhóm và các tính năng liên quan.',
          'Khi tạo tài khoản hoặc tiếp tục sử dụng ứng dụng, bạn xác nhận đã đọc và đồng ý với Điều khoản dịch vụ cùng Chính sách bảo mật. Nếu không đồng ý, vui lòng ngừng sử dụng ứng dụng.',
        ],
      ),
      LegalSection(
        title: '2. Tài khoản và bảo mật',
        paragraphs: [
          'Bạn cần cung cấp thông tin chính xác, chỉ sử dụng tài khoản của mình và giữ an toàn cho thiết bị cũng như thông tin đăng nhập. Bạn chịu trách nhiệm về hoạt động phát sinh từ phiên đăng nhập của mình.',
          'Ứng dụng hỗ trợ đăng nhập Google và, tùy cấu hình, tài khoản email/mật khẩu dùng cho môi trường thử nghiệm. Không chia sẻ mật khẩu, mã xác thực hoặc quyền truy cập tài khoản cho người khác.',
          'Nếu nghi ngờ tài khoản hoặc thiết bị bị truy cập trái phép, hãy đăng xuất, thu hồi thiết bị lắng nghe ngân hàng nếu có và gửi phản hồi cho nhóm phát triển.',
        ],
      ),
      LegalSection(
        title: '3. Nhóm, khoản chi và dữ liệu do người dùng tạo',
        paragraphs: [
          'Bạn có thể tạo nhóm, mời thành viên, ghi khoản chi và chọn cách chia tiền được ứng dụng hỗ trợ. Thông tin đã chia sẻ trong nhóm có thể được các thành viên có quyền truy cập nhóm xem.',
          'Bạn có trách nhiệm bảo đảm nội dung nhập lên là hợp pháp, chính xác và không xâm phạm quyền của người khác. Chỉ đưa thông tin cần thiết cho mục đích quản lý chi tiêu.',
          'Khi sử dụng ngoại tuyến, một số thay đổi được lưu trên thiết bị và gửi lên máy chủ khi có kết nối. Số liệu đang chờ đồng bộ có thể chưa phải số liệu cuối cùng; hãy kiểm tra trạng thái đồng bộ và xử lý xung đột trước khi dựa vào số liệu đó.',
        ],
      ),
      LegalSection(
        title: '4. Số dư, thanh toán và VietQR',
        paragraphs: [
          'Số dư, kế hoạch thanh toán và mã VietQR là công cụ hỗ trợ ghi nhận, tính toán hoặc đối chiếu giữa các thành viên. Kết quả phụ thuộc vào dữ liệu do người dùng cung cấp và có thể cần được các bên xác nhận.',
          'Ứng dụng không phải ngân hàng, không giữ tiền và không tự thực hiện lệnh chuyển tiền thay bạn. Việc chuyển tiền diễn ra qua ngân hàng hoặc dịch vụ thanh toán do bạn lựa chọn; hãy tự kiểm tra người nhận, số tiền và nội dung trước khi xác nhận.',
          'Tự động ghi nhận thanh toán dựa trên nội dung thông báo ngân hàng phù hợp với mã tham chiếu của ứng dụng. Tính năng này có thể không nhận diện được mọi giao dịch hoặc có thể cần đối chiếu thủ công; thông báo ghi nhận không thay thế xác nhận từ ngân hàng.',
        ],
      ),
      LegalSection(
        title: '5. Quyền truy cập thông báo ngân hàng',
        paragraphs: [
          'Tính năng tự động ghi nhận thanh toán là tùy chọn và chỉ hoạt động trên Android sau khi bạn chủ động cấp quyền. Ứng dụng lọc thông báo từ các ứng dụng ngân hàng được hỗ trợ và chỉ gửi thông báo có mã tham chiếu giao dịch của ứng dụng; thông báo không phù hợp bị bỏ ngay trên thiết bị.',
          'Nội dung thông báo phù hợp được gửi đến máy chủ để đối chiếu. Nội dung thô đã xử lý được xóa sau 48 giờ; nội dung thô chưa xử lý có thể được giữ để khắc phục lỗi và được xóa chậm nhất sau 30 ngày kể từ khi nhận. Bạn có thể tắt tính năng hoặc thu hồi thiết bị đã đăng ký.',
        ],
      ),
      LegalSection(
        title: '6. Sử dụng hợp lệ',
        paragraphs: [
          'Bạn không được sử dụng ứng dụng để gian lận, giả mạo giao dịch hoặc thông báo, truy cập trái phép dữ liệu hay tài khoản của người khác, gây gián đoạn hệ thống, hoặc vi phạm pháp luật và quyền của bên thứ ba.',
          'Chúng tôi có thể hạn chế hoặc tạm ngừng quyền truy cập khi cần bảo vệ người dùng, điều tra hành vi lạm dụng, bảo trì hệ thống hoặc tuân thủ yêu cầu hợp pháp.',
        ],
      ),
      LegalSection(
        title: '7. Tính sẵn sàng và giới hạn của dịch vụ',
        paragraphs: [
          'Ứng dụng được cung cấp theo hiện trạng và có thể cần bảo trì, cập nhật hoặc tạm ngừng do sự cố mạng, hạ tầng hay dịch vụ bên thứ ba. Chúng tôi cố gắng khôi phục dịch vụ nhưng không bảo đảm ứng dụng luôn hoạt động liên tục hoặc không có lỗi.',
          'Trong phạm vi pháp luật cho phép, bạn cần kiểm tra các giao dịch và dữ liệu quan trọng với thành viên liên quan hoặc ngân hàng. Không dùng ứng dụng làm căn cứ duy nhất cho quyết định tài chính hay lưu trữ chứng từ bắt buộc.',
        ],
      ),
      LegalSection(
        title: '8. Cập nhật điều khoản và liên hệ',
        paragraphs: [
          'Điều khoản có thể được cập nhật khi chức năng, cách vận hành hoặc yêu cầu pháp luật thay đổi. Bản mới sẽ được đăng trong ứng dụng; ngày cập nhật hiển thị ở đầu tài liệu. Việc tiếp tục sử dụng sau khi cập nhật có hiệu lực thể hiện việc bạn chấp nhận bản mới.',
          'Để hỏi về điều khoản hoặc gửi yêu cầu hỗ trợ, hãy dùng mục “Gửi phản hồi & đánh giá” trong phần Hồ sơ của ứng dụng.',
        ],
      ),
    ],
  ),
  LegalDocument(
    title: 'Chính sách bảo mật',
    sections: [
      LegalSection(
        title: '1. Dữ liệu được xử lý',
        paragraphs: [
          'Thông tin tài khoản và hồ sơ: tên hiển thị, địa chỉ email, ảnh đại diện và mã tài khoản do hệ thống tạo. Khi đăng nhập Google, ứng dụng nhận thông tin cần thiết từ Google để xác thực tài khoản.',
          'Dữ liệu bạn tạo hoặc cung cấp: nhóm, thành viên, khoản chi, cách chia, số dư, yêu cầu thanh toán, lịch sử liên quan, nội dung phản hồi và ảnh hóa đơn nếu bạn tải lên.',
          'Thông tin nhận tiền: mã ngân hàng, số tài khoản và tên chủ tài khoản khi bạn chủ động thiết lập để tạo mã VietQR hoặc hiển thị thông tin thanh toán.',
          'Dữ liệu thiết bị và dịch vụ: token thông báo đẩy, thông tin thiết bị đã đăng ký cho tính năng lắng nghe ngân hàng, dữ liệu đồng bộ ngoại tuyến và nhật ký kỹ thuật cần thiết để vận hành, chẩn đoán lỗi và bảo vệ dịch vụ.',
        ],
      ),
      LegalSection(
        title: '2. Mục đích sử dụng',
        paragraphs: [
          'Chúng tôi xử lý dữ liệu để đăng nhập và duy trì phiên, hiển thị hồ sơ, vận hành nhóm và khoản chi, tính số dư, hỗ trợ thanh toán/VietQR, đồng bộ dữ liệu, gửi thông báo và nhắc nợ, xử lý phản hồi, bảo vệ hệ thống và khắc phục sự cố.',
          'Dữ liệu không được dùng cho mục đích không liên quan nếu chưa có căn cứ phù hợp hoặc thông báo cần thiết.',
        ],
      ),
      LegalSection(
        title: '3. Tính năng tự động ghi nhận thanh toán',
        paragraphs: [
          'Nếu bạn bật tính năng trên Android, hệ điều hành cấp quyền đọc thông báo. Bộ lọc trên thiết bị chỉ giữ thông báo từ ứng dụng ngân hàng được hỗ trợ có chứa mã tham chiếu thanh toán của hệ thống; thông báo còn lại bị bỏ trên thiết bị và không được gửi lên máy chủ.',
          'Thông báo được giữ lại có thể chứa tên ứng dụng ngân hàng, nội dung thông báo và thời điểm giao dịch. Máy chủ dùng dữ liệu này để tìm giao dịch tương ứng và cập nhật trạng thái. Quản trị viên được phân quyền có thể xem nội dung cần thiết của sự kiện chưa xử lý để sửa quy tắc nhận diện.',
          'Nội dung thông báo thô đã xử lý được xóa sau 48 giờ. Nội dung thô được xóa chậm nhất sau 30 ngày kể từ khi nhận, kể cả khi chưa xử lý. Một số thông tin giao dịch đã chuẩn hóa có thể tiếp tục được lưu để duy trì lịch sử và đối soát.',
          'Bạn có thể tắt quyền trong cài đặt Android hoặc gỡ thiết bị khỏi tính năng trong ứng dụng. Việc tắt quyền không tự xóa các dữ liệu giao dịch đã gửi lên máy chủ.',
        ],
      ),
      LegalSection(
        title: '4. Lưu trữ trên thiết bị và thời hạn lưu',
        paragraphs: [
          'Ứng dụng lưu token đăng nhập trong vùng lưu trữ bảo mật của hệ điều hành; một số dữ liệu hồ sơ, hình ảnh, cài đặt và bản sao phục vụ ngoại tuyến được lưu cục bộ để ứng dụng hoạt động nhanh hơn hoặc khi mất mạng.',
          'Khi đăng xuất hoặc đổi tài khoản, bản sao dữ liệu máy chủ trong cache được xóa. Các thao tác chưa gửi trong hàng đợi ngoại tuyến có thể vẫn được giữ trên thiết bị để tránh mất dữ liệu và chỉ được gửi theo tài khoản sở hữu chúng khi kết nối lại. Vì vậy, đăng xuất không đồng nghĩa với việc xóa mọi dữ liệu cục bộ.',
          'Dữ liệu trên máy chủ được lưu trong thời gian cần thiết để cung cấp tính năng, duy trì lịch sử nhóm/giao dịch, bảo vệ dịch vụ và đáp ứng nghĩa vụ liên quan. Thời hạn cụ thể có thể khác nhau theo loại dữ liệu; nội dung thông báo ngân hàng thô áp dụng thời hạn riêng nêu ở trên.',
        ],
      ),
      LegalSection(
        title: '5. Chia sẻ và nhà cung cấp dịch vụ',
        paragraphs: [
          'Thành viên trong cùng nhóm có thể xem dữ liệu nhóm và khoản chi theo quyền truy cập của họ. Chúng tôi không công khai dữ liệu nhóm cho người không có quyền truy cập.',
          'Một số dữ liệu cần được chuyển đến nhà cung cấp để vận hành tính năng: Google dùng cho đăng nhập; Firebase dùng cho dịch vụ xác thực liên quan và thông báo đẩy; Cloudinary lưu ảnh hồ sơ/ảnh hóa đơn; nhà cung cấp máy chủ, cơ sở dữ liệu và ghi log được cấu hình có thể xử lý dữ liệu kỹ thuật.',
          'Các nhà cung cấp nhận dữ liệu cần thiết cho chức năng tương ứng và xử lý theo điều khoản, chính sách của họ. Chúng tôi không bán dữ liệu cá nhân của bạn.',
        ],
      ),
      LegalSection(
        title: '6. Bảo vệ dữ liệu',
        paragraphs: [
          'Ứng dụng và máy chủ áp dụng các biện pháp kỹ thuật phù hợp như xác thực phiên, giới hạn quyền truy cập, bảo vệ thông tin đăng nhập và lọc dữ liệu thông báo ngân hàng. Không có phương thức truyền hoặc lưu trữ nào an toàn tuyệt đối; hãy bảo vệ thiết bị và không chia sẻ thông tin đăng nhập.',
          'Nhật ký chẩn đoán có thể chứa thông tin kỹ thuật về lỗi và thiết bị. Khi bật dịch vụ ghi log từ xa cho bản phát hành, nhật ký cảnh báo/lỗi được gửi đến nhà cung cấp ghi log để điều tra sự cố.',
        ],
      ),
      LegalSection(
        title: '7. Quyền và lựa chọn của bạn',
        paragraphs: [
          'Bạn có thể chỉnh sửa một số thông tin hồ sơ, cập nhật hoặc gỡ tài khoản nhận tiền, tùy chỉnh thông báo và bật/tắt quyền lắng nghe ngân hàng trong ứng dụng hoặc cài đặt thiết bị.',
          'Ứng dụng hiện chưa có thao tác tự xóa tài khoản. Bạn có thể gửi yêu cầu xóa hoặc câu hỏi về dữ liệu cá nhân qua mục “Gửi phản hồi & đánh giá” trong phần Hồ sơ. Một số dữ liệu có thể cần được giữ lại để duy trì lịch sử giao dịch, bảo vệ quyền lợi liên quan hoặc thực hiện nghĩa vụ hợp pháp.',
        ],
      ),
      LegalSection(
        title: '8. Trẻ em, thay đổi và liên hệ',
        paragraphs: [
          'Ứng dụng hướng đến người dùng có khả năng tự quản lý tài khoản và giao dịch của mình; vui lòng không tạo tài khoản hoặc cung cấp dữ liệu của người khác khi chưa có quyền phù hợp.',
          'Chính sách có thể được cập nhật để phản ánh thay đổi trong ứng dụng hoặc cách xử lý dữ liệu. Bản hiện hành và ngày cập nhật được hiển thị tại đầu tài liệu.',
          'Ứng dụng do nhóm phát triển dự án quản lý; hiện chưa khai báo thông tin pháp nhân, địa chỉ hoặc email hỗ trợ riêng. Nếu có câu hỏi hoặc yêu cầu liên quan đến quyền riêng tư, hãy gửi phản hồi trong ứng dụng tại Hồ sơ → Gửi phản hồi & đánh giá.',
        ],
      ),
    ],
  ),
];

String legalTextForApp(String text, String appName) =>
    text.replaceAll(legalAppNameToken, appName);
