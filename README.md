# Ứng dụng quản lý chi tiêu, chia tiền và theo dõi công nợ nhóm

Đồ án môn Lập trình di động — Học viện Ngân hàng.

Ứng dụng đã chạy được các luồng chính: đăng nhập, kết bạn, nhóm (mời, duyệt, xóa thành viên), khoản chi với 4 kiểu chia và chi tiêu định kỳ, số dư và kế hoạch thanh toán, VietQR kèm tự động ghi nhận chuyển khoản, nhắc nợ, thông báo đẩy, chế độ ngoại tuyến có xử lý xung đột và các màn quản trị. Tiến độ chi tiết ở mục [Tiến độ dự án](#tiến-độ-dự-án).

---

## Thành phần

| Thư mục | Nội dung | Công nghệ |
|---|---|---|
| [backend/](backend/) | API máy chủ | NestJS 11 · TypeORM · PostgreSQL |
| [mobile/](mobile/) | Ứng dụng di động | Flutter 3.47 · Riverpod · go_router · Dio |
| [backend/docker-compose.yml](backend/docker-compose.yml) | PostgreSQL 17 và Redis 7 cho môi trường phát triển | Docker |

### Tài liệu

| Tài liệu | Nội dung |
|---|---|
| [docs/thiet-ke-tong-the.md](docs/thiet-ke-tong-the.md) | **Thiết kế tổng thể** — gom mọi bản thiết kế đã chốt thành một file, chia theo phân hệ |
| [docs/superpowers/specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md](docs/superpowers/specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md) | Đặc tả thiết kế hệ thống gốc (vấn đề, phạm vi, lõi tính toán, quy tắc nghiệp vụ QT-xx) |
| [docs/superpowers/specs/](docs/superpowers/specs/) | Từng bản thiết kế chi tiết theo tính năng, lược đồ CSDL ([schema.md](docs/superpowers/specs/schema.md)) |
| [docs/chuc-nang-he-thong.md](docs/chuc-nang-he-thong.md) | Chức năng người dùng đã dùng được, cách dùng, lưu ý |
| [docs/kiem-thu-giao-dien.md](docs/kiem-thu-giao-dien.md) | Kịch bản kiểm thử bằng tay trên ứng dụng |
| [docs/luong-dong-bo-ngoai-tuyen.md](docs/luong-dong-bo-ngoai-tuyen.md) | Luồng đồng bộ ngoại tuyến |
| [route-authorization-matrix.md](route-authorization-matrix.md), [security-review.md](security-review.md) | Ma trận phân quyền API, báo cáo rà soát bảo mật |

---

## Chạy dự án lần đầu

### 1. Chuẩn bị biến môi trường

```bash
cd backend
cp .env.example .env      # Windows PowerShell: Copy-Item .env.example .env
```

Sửa giá trị trong `.env` nếu cần. Docker Compose và NestJS đọc chung file này — cặp biến `POSTGRES_*` dùng để dựng container, cặp `DB_*` dùng để NestJS kết nối, đổi thì phải sửa cả hai cho khớp.

### 2. Khởi động cơ sở dữ liệu

```bash
docker compose up -d
```

Lệnh này dựng PostgreSQL và Redis theo cổng đã khai trong `.env` (mặc định 5432 và 6379). Kiểm tra bằng `docker compose ps`.

> Nếu máy đã cài sẵn PostgreSQL và cổng 5432 bị chiếm, chỉ cần sửa `POSTGRES_PORT` và `DB_PORT` trong `.env` cho khớp — không cần đụng tới `docker-compose.yml`.

### 3. Chạy backend

```bash
npm install
npm run start:dev
```

- API: `http://localhost:3000/api/v1`
- Tài liệu Swagger: `http://localhost:3000/api/v1/docs`
- Kiểm tra sức khỏe: `http://localhost:3000/api/v1/health`

Nếu thiếu biến môi trường, ứng dụng sẽ **không khởi động** và in ra đúng biến nào đang thiếu. Đây là cố ý, để lỗi cấu hình lộ ra ngay chứ không ẩn nấp tới lúc chạy thật.

Tạo tài khoản thử nghiệm (đăng nhập bằng email/mật khẩu, không cần Google) bằng `npm run seed:user`.

> **Log tập trung (tùy chọn).** Điền `BETTER_STACK_SOURCE_TOKEN` và `BETTER_STACK_INGESTING_HOST` thì log từ mức cảnh báo trở lên được gửi lên Better Stack — chỉ khi `NODE_ENV=production`. Bỏ trống thì chỉ ghi ra console như thường.

### 3a. Bật eKYC và tài khoản demo

Điền thêm vào `backend/.env` rồi khởi động lại backend:

| Biến | Giá trị | Để làm gì |
|------|---------|-----------|
| `IDENTITY_MASTER_KEY` | chuỗi ngẫu nhiên ≥ 32 ký tự (lệnh sinh có trong `.env.example`) | Mã hoá số CCCD và ảnh chân dung; bắt buộc |
| `EKYC_PROVIDER` | `local` | Quét thật: đọc QR trên CCCD gắn chip, so khuôn mặt, chống ảnh giả. Để `mock` thì ảnh nào cũng đạt |
| `EKYC_FACE_MATCH_THRESHOLD` | `0.5` | Điểm khớp tối thiểu khi dùng `local` |
| `ADMIN_EMAILS` | `quan0805@gmail.com` | Tài khoản admin, dùng được nút "Gửi yêu cầu xem hồ sơ thử" (EK-03) |
| `PARTNER_DEMO_API_KEY` | chuỗi ngẫu nhiên ≥ 32 ký tự | Tuỳ chọn: cho đối tác gọi `/partner/*`; để trống vẫn demo được từ màn Quản trị |

Mô hình nhận diện nằm sẵn trong gói npm, không cần tải thêm; lần xác minh đầu sau khi khởi động mất vài giây.

`npm run seed:user` tạo các tài khoản sau (mật khẩu xem trong [user.seed.ts](backend/src/database/seeds/user.seed.ts)):

| Email | Vai trò |
|-------|---------|
| `quan0805@gmail.com` | Admin |
| `quan08@gmail.com` | Người dùng demo |
| `user1@example.com` … `user5@example.com` | Người dùng thường, để thử nhóm và eKYC |

Lưu ý khi demo eKYC: mỗi tài khoản chỉ được xác minh 5 lần trong 24 giờ và mỗi CCCD chỉ gắn được một tài khoản. Bảng lịch sử xác minh chỉ cho ghi thêm, không xoá được lượt; hết lượt thì đổi sang tài khoản khác.

### 4. Chạy ứng dụng di động

```bash
cd mobile
flutter pub get
flutter run
```

**Địa chỉ API mặc định là `http://10.0.2.2:3000/api/v1`** (cách máy ảo Android trỏ về `localhost` của máy tính). Với các nền tảng khác:

```bash
# Chạy trên Chrome hoặc iOS simulator
flutter run --dart-define=API_BASE_URL=http://localhost:3000/api/v1

# Chạy trên điện thoại thật cùng mạng Wi-Fi
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000/api/v1
```

> Muốn build APK hoặc chạy máy ảo Android, cần cài Android Studio kèm Android SDK rồi chạy `flutter doctor`. Tự động ghi nhận chuyển khoản (đọc thông báo ngân hàng) chỉ chạy trên Android.

---

## Cấu trúc mã nguồn

### Backend

```
backend/src/
├── config/          # Biến môi trường có kiểu + kiểm tra lúc khởi động (Joi)
├── database/        # Kết nối PostgreSQL, data-source cho CLI, 49 migration, seed
├── common/          # Ngoại lệ nghiệp vụ, filter lỗi, logger (kèm Better Stack), guard,
│                    # interceptor, middleware mã truy vết, tiền tệ BigInt, phân trang
├── shared/          # Module dùng chung: Cloudinary, logger (Winston + Better Stack), tiện ích Swagger
├── health/          # Endpoint kiểm tra sức khỏe
├── modules/         # 17 module nghiệp vụ:
│   ├── auth         #   đăng nhập Google/email, JWT, làm mới phiên, giới hạn 10 lần/phút
│   ├── users        #   hồ sơ, tài khoản nhận tiền, danh sách ngân hàng, "Bạn cần trả"
│   ├── friendships  #   kết bạn, lời mời
│   ├── groups       #   nhóm, thành viên, link/QR mời, duyệt yêu cầu vào nhóm, nhãn nhóm
│   ├── expenses     #   khoản chi, 4 kiểu chia, khóa lạc quan, Idempotency-Key
│   ├── balances     #   số dư, gợi ý thanh toán ít lần chuyển nhất
│   ├── settlements  #   thanh toán hai bước
│   ├── payments     #   VietQR, cổng lắng nghe thông báo ngân hàng, cấu hình ngân hàng
│   ├── recurring    #   chi tiêu định kỳ, nhắc nợ theo lịch và nhắc nợ cá nhân
│   ├── notifications#   cổng thông báo: hộp thư, đẩy FCM, cài đặt, thông báo hệ thống
│   ├── sync         #   kéo thay đổi cho chế độ ngoại tuyến
│   ├── ledger       #   nhật ký nhóm
│   ├── statistics   #   thống kê
│   ├── admin        #   cài đặt ứng dụng, kênh chia sẻ
│   ├── feedback     #   phản hồi người dùng
│   ├── app-links    #   trang trung gian mở app từ link https
│   └── upload       #   tải ảnh lên Cloudinary
├── app.module.ts
└── main.ts          # Khởi động, CORS, ValidationPipe, Swagger
```

### Mobile

```
mobile/lib/
├── core/       # cấu hình, Dio + interceptor phiên, go_router, theme, logger,
│               # offline/ (kho Hive, hàng đợi ghi, đồng bộ, xung đột), privacy/ (ẩn số tiền), widgets dùng chung
├── features/   # admin, app_settings, auth, balances, bank_listener, expenses, feedback, friends,
│               # groups, home, notifications, profile, recurring, search, share_channels, sync
└── main.dart
```

---

## Tiến độ dự án

*Cập nhật 2026-11-16.* Đối chiếu mã nguồn với 18 phân hệ trong [docs/tasks/phan-viec-day-du.csv](docs/tasks/phan-viec-day-du.csv). Mô tả từng chức năng đã dùng được nằm ở [docs/chuc-nang-he-thong.md](docs/chuc-nang-he-thong.md); kịch bản kiểm thử giao diện ở [docs/kiem-thu-giao-dien.md](docs/kiem-thu-giao-dien.md).

> Cột *Trạng thái* trong sheet phân việc đang lệch với mã nguồn (vd. 12.8–12.11, 14.11–14.14 ghi *Chưa bắt đầu* dù đã chạy được; 06.13 ghi *Hoàn thành* dù đã tạm ngưng). Bảng dưới đây lấy theo mã nguồn.

**Ký hiệu:** ✅ xong · 🟡 xong một phần · ⬜ chưa làm

| Phân hệ | Backend | Mobile | Còn thiếu |
|---|---|---|---|
| 01. Xác thực | ✅ | ✅ | Nút đăng xuất mọi thiết bị (API đã có); quên/đổi mật khẩu |
| 02. Hồ sơ & tài khoản nhận tiền | ✅ | ✅ | Ngôn ngữ, trợ giúp, điều khoản mới có giao diện |
| 03. Nhóm, thành viên, nhật ký | ✅ | 🟡 | Giao diện đổi tên/ảnh, lưu trữ nhóm, xem nhật ký cũ hơn; lưu *loại nhóm* |
| 04. Quản trị | 🟡 | 🟡 | API danh sách người dùng (API khóa/mở khóa đã có); giao diện quản lý người dùng và quản trị kênh thông báo |
| 05. Khoản chi & 4 kiểu chia | ✅ | 🟡 | Danh mục; sửa phần chữ của khoản đã khóa trên giao diện |
| 06. Số dư & thanh toán | ✅ | 🟡 | Màn lịch sử thanh toán |
| 07. Kết bạn & mời nhóm | ✅ | 🟡 | Quét QR ngay trong ứng dụng (camera điện thoại đã quét được) |
| 08. Tổng nợ song phương | ⬜ | ⬜ | Toàn bộ |
| 09. Nhãn nhóm | ✅ | ⬜ | Toàn bộ giao diện |
| 10. Tìm kiếm & lọc | ✅ | ✅ | Lọc theo danh mục |
| 11. Thống kê | ✅ | ⬜ | Tab Thống kê và biểu đồ |
| 12. Cổng lắng nghe ngân hàng & VietQR | ✅ | ✅ | Hiển thị phần thiếu/thừa khi số thực nhận lệch |
| 13. Ngoại tuyến | ✅ | ✅ | Đồng bộ khi ứng dụng đã tắt hẳn |
| 14. Thông báo đẩy | ✅ | ✅ | — |
| 15. Xuất CSV/PDF & lưu trữ | 🟡 | ⬜ | Xuất bảng kê; lưu trữ nhóm trong cài đặt nhóm (API đã có) |
| 16. Hiệu năng & bảo mật | 🟡 | — | Kiểm thử tải, báo cáo P95. Đã có giới hạn đăng nhập, log tập trung, [ma trận phân quyền](route-authorization-matrix.md) và [báo cáo bảo mật](security-review.md) |
| 17. Kiểm thử tích hợp | 🟡 | 🟡 | Hồi quy toàn bộ, CI xanh trước khi đóng cổng |
| 18. Báo cáo, slide, demo | — | — | Chưa bắt đầu |

**Mới từ 2026-11-10:** Trang chủ số liệu thật kèm màn **Bạn cần trả**; thanh tab tiếng Việt (Trang chủ · Nhóm · Bạn bè · Hồ sơ); nhận/chấp nhận lời mời kết bạn; duyệt yêu cầu vào nhóm, xem và xóa thành viên; **nhắc nợ cá nhân** cho mọi thành viên (thay nút nhắc nợ của chủ nhóm); bảng chi tiết khoản chi và xem hóa đơn phóng to; Kế hoạch thanh toán chỉ hiện khoản có mình; giao diện *Theo hệ thống*; ẩn/hiện số tiền; thông báo hệ thống có nháp và hẹn giờ; tài khoản nhận tiền chỉ chọn ngân hàng đã cấu hình đọc thông báo; giới hạn 10 lần đăng nhập/phút; log tập trung Better Stack.

### Hạ tầng

- 17 module backend trong `backend/src/modules/`, 49 migration.
- CI GitHub Actions: backend lint → test → build, mobile analyze → test. Triển khai Render và build Android chỉ chạy khi biến `ENABLE_DEPLOY=true`.
- Log: JSON ở production, dễ đọc ở dev; tùy chọn đẩy log từ mức cảnh báo lên Better Stack.

---

## Quy ước bắt buộc

Những quy ước dưới đây bảo vệ tính đúng đắn của phần tài chính. Vi phạm chúng sẽ gây lỗi khó tìm về sau.

1. **Tiền là số nguyên VND, lưu bằng `decimal`, truyền bằng chuỗi.** Cột trong cơ sở dữ liệu là `decimal(20, 0)` kèm `CHECK (amount >= 0)`. Driver PostgreSQL trả kiểu này về JavaScript dưới dạng **chuỗi** để không mất chính xác, và ta giữ nguyên chuỗi suốt chặng còn lại: API trả chuỗi, model Dart giữ chuỗi. **Việc chuyển đổi và mọi phép tính chỉ xảy ra ở tầng service**, dùng `BigInt` (Dart cũng là `BigInt`). Tuyệt đối không dùng `number`, `float` hay `double` cho số tiền — kể cả khi giá trị đang nhỏ.

   ```sql
   amount DECIMAL(20, 0) NOT NULL CHECK (amount >= 0)
   ```

   ```ts
   // Repository trả về chuỗi; service tự lo việc convert
   const total = BigInt(expense.amount) + BigInt(other.amount);
   return { amount: total.toString() };
   ```

   Cạm bẫy duy nhất phải nhớ: `decimal(20, 0)` **làm tròn âm thầm** — ghi `1.5` xuống thì PostgreSQL lưu thành `2` mà không báo lỗi. Vì vậy DTO phải từ chối mọi số tiền có dấu thập phân trước khi xuống tới cơ sở dữ liệu. Chi tiết ở Mục 6.6 của bản đặc tả.
2. **Schema chỉ đổi bằng migration.** `DB_SYNCHRONIZE` luôn để `false` khi làm việc chung. Chỉ một người phụ trách merge migration.
3. **Ném `BusinessException` kèm mã lỗi**, không ném `HttpException` trần:
   ```ts
   throw new BusinessException('EXPENSE_LOCKED', 'Khoản chi đã bị khóa');
   ```
   Phía Flutter phân nhánh theo `errorCode`, không so sánh nội dung `message`.
4. **Module không truy vấn thẳng vào bảng của module khác.** Giao tiếp qua service được export.
5. **Đọc cấu hình qua `ConfigService`**, không đọc thẳng `process.env` ngoài thư mục `config/`.
6. **Dùng `AppLogger`, không dùng `print` hay `console.log`.**
7. **Mọi DTO đều có decorator kiểm tra của `class-validator`.** `ValidationPipe` đã bật `whitelist` và `forbidNonWhitelisted`, nên trường không khai báo sẽ bị loại bỏ hoặc báo lỗi.

---

## Lệnh hay dùng

### Backend

```bash
npm run start:dev        # Chạy chế độ theo dõi thay đổi
npm run build            # Biên dịch
npm run test             # Chạy kiểm thử đơn vị
npm run test:integration # Kiểm thử tích hợp với cơ sở dữ liệu thật
npm run seed:user        # Tạo tài khoản mẫu
npm run lint             # Kiểm tra và sửa lỗi định dạng

npm run migration:create -- src/database/migrations/TenMigration
npm run migration:generate -- src/database/migrations/TenMigration
npm run migration:run
npm run migration:revert
```

### Mobile

```bash
flutter run              # Chạy ứng dụng
flutter test -j 1        # Chạy kiểm thử (tuần tự; chạy song song có thể bị treo)
flutter analyze          # Phân tích tĩnh
flutter build apk        # Đóng gói APK (cần Android SDK)
```

---

## Việc tiếp theo

Thứ tự theo mức ảnh hưởng tới người dùng; mục nào backend đã có API thì chỉ còn làm giao diện.

1. **Tab Thống kê** — backend đã đủ API.
2. **Lưu trữ / đổi tên nhóm** — backend đã có API.
3. **Lịch sử thanh toán.**
4. **Nhãn nhóm.**
5. Quét QR trong ứng dụng, nút đăng xuất mọi thiết bị.
6. Tổng nợ song phương, xuất CSV/PDF — còn thiếu cả backend.
7. Phân hệ 18: kịch bản demo, seed dữ liệu demo, báo cáo, slide.
