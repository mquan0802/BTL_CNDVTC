# Ứng dụng quản lý chi tiêu, chia tiền và theo dõi công nợ nhóm

Đồ án môn Lập trình di động — Học viện Ngân hàng.

Ứng dụng đã chạy được các luồng chính: đăng nhập, nhóm, khoản chi với 4 kiểu chia, số dư và kế hoạch thanh toán, VietQR kèm tự động ghi nhận chuyển khoản, thông báo đẩy, chế độ ngoại tuyến và các màn quản trị. Tiến độ chi tiết ở mục [Tiến độ dự án](#tiến-độ-dự-án).

---

## Thành phần

| Thư mục | Nội dung | Công nghệ |
|---|---|---|
| [backend/](backend/) | API máy chủ | NestJS 11 · TypeORM · PostgreSQL |
| [mobile/](mobile/) | Ứng dụng di động | Flutter 3.47 · Riverpod · go_router · Dio |
| [backend/docker-compose.yml](backend/docker-compose.yml) | PostgreSQL 17 và Redis 7 cho môi trường phát triển | Docker |

Bản đặc tả thiết kế đầy đủ nằm ở [docs/superpowers/specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md](docs/superpowers/specs/2026-09-01-quan-ly-chi-tieu-nhom-design.md).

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

## Bộ khung có sẵn những gì

### Backend

```
backend/src/
├── config/
│   ├── configuration.ts        # Gom biến môi trường thành cấu hình có kiểu
│   └── env.validation.ts       # Kiểm tra biến môi trường lúc khởi động (Joi)
├── database/
│   ├── database.module.ts      # Kết nối PostgreSQL, tự nạp entity của các module
│   ├── data-source.ts          # DataSource cho TypeORM CLI (migration)
│   └── migrations/             # Nơi chứa migration
├── common/
│   ├── exceptions/
│   │   └── business.exception.ts   # Ngoại lệ nghiệp vụ kèm mã lỗi ổn định
│   ├── filters/
│   │   └── all-exceptions.filter.ts # Chuẩn hóa mọi phản hồi lỗi
│   ├── interceptors/
│   │   └── logging.interceptor.ts   # Ghi log request kèm thời gian xử lý
│   ├── logger/
│   │   └── app-logger.service.ts    # Logger JSON ở production, dễ đọc ở dev
│   └── middleware/
│       └── request-id.middleware.ts # Gắn mã truy vết cho mỗi request
├── health/                     # Endpoint kiểm tra sức khỏe
├── app.module.ts               # Nơi đăng ký các module nghiệp vụ
└── main.ts                     # Khởi động, CORS, ValidationPipe, Swagger
```

### Mobile

```
mobile/lib/
├── core/
│   ├── config/app_config.dart          # Địa chỉ API và các cờ cấu hình
│   ├── logging/app_logger.dart         # Logger có phân mức, tự tắt ở bản phát hành
│   ├── network/
│   │   ├── dio_client.dart             # Dio dùng chung kèm interceptor
│   │   └── api_exception.dart          # Ngoại lệ thống nhất cho lỗi API
│   ├── router/app_router.dart          # Định tuyến go_router
│   └── theme/app_theme.dart            # Chủ đề sáng và tối
├── features/                           # Mỗi người một thư mục tính năng tại đây
└── main.dart
```

---

## Tiến độ dự án

*Cập nhật 2026-11-10.* Đối chiếu mã nguồn với 18 phân hệ trong [docs/tasks/phan-viec-day-du.csv](docs/tasks/phan-viec-day-du.csv). Mô tả từng chức năng đã dùng được nằm ở [docs/chuc-nang-he-thong.md](docs/chuc-nang-he-thong.md); kịch bản kiểm thử giao diện ở [docs/kiem-thu-giao-dien.md](docs/kiem-thu-giao-dien.md).

> Cột *Trạng thái* trong sheet phân việc đang lệch với mã nguồn (vd. 11, 12.8–12.11, 14.11–14.14 ghi *Chưa bắt đầu* dù đã chạy được). Bảng dưới đây lấy theo mã nguồn.

**Ký hiệu:** ✅ xong · 🟡 xong một phần · ⬜ chưa làm

| Phân hệ | Backend | Mobile | Còn thiếu |
|---|---|---|---|
| 01. Xác thực | ✅ | ✅ | Nút đăng xuất mọi thiết bị (API đã có); quên/đổi mật khẩu |
| 02. Hồ sơ & tài khoản nhận tiền | ✅ | ✅ | Ngôn ngữ, tiền tệ, trợ giúp, điều khoản mới có giao diện |
| 03. Nhóm, thành viên, nhật ký | ✅ | 🟡 | Giao diện đổi tên/ảnh, lưu trữ nhóm, xóa thành viên, xem nhật ký cũ hơn; lưu *loại nhóm* |
| 04. Quản trị | 🟡 | 🟡 | API danh sách/khóa người dùng; giao diện quản trị kênh thông báo |
| 05. Khoản chi & 4 kiểu chia | 🟡 | 🟡 | Màn chi tiết, xóa, danh mục; **chi tiêu định kỳ** (backend có bản đầu, đang thiết kế lại — [spec](docs/superpowers/specs/2026-11-10-chi-tieu-dinh-ky-hien-trang.md)) |
| 06. Số dư & thanh toán | ✅ | 🟡 | Lịch sử thanh toán; nhắc nợ cá nhân (yêu cầu thanh toán tay đang tạm ngưng) |
| 07. Kết bạn & mời nhóm | ✅ | 🟡 | Gửi/nhận lời mời, mở deep link, quét QR, duyệt yêu cầu vào nhóm |
| 08. Tổng nợ song phương | ⬜ | ⬜ | Toàn bộ |
| 09. Nhãn nhóm | ✅ | ⬜ | Toàn bộ giao diện |
| 10. Tìm kiếm & lọc | ✅ | ✅ | Lọc theo danh mục |
| 11. Thống kê | ✅ | ⬜ | Tab Thống kê và biểu đồ |
| 12. Cổng lắng nghe ngân hàng & VietQR | ✅ | ✅ | Hiển thị phần thiếu/thừa khi số thực nhận lệch |
| 13. Ngoại tuyến | 🟡 | 🟡 | Màn hàng đợi tổng hợp, xử lý xung đột (đang làm) |
| 14. Thông báo đẩy | ✅ | ✅ | Phát loại *nhắc nợ* và *nhắc chi tiêu định kỳ* |
| 15. Xuất CSV/PDF & lưu trữ | 🟡 | ⬜ | Xuất bảng kê; lưu trữ nhóm trong cài đặt nhóm (API đã có) |
| 16. Hiệu năng & bảo mật | 🟡 | — | Kiểm thử tải, báo cáo P95; đã có [ma trận phân quyền](route-authorization-matrix.md) và [báo cáo bảo mật](security-review.md) |
| 17. Kiểm thử tích hợp | 🟡 | 🟡 | Hồi quy toàn bộ, CI xanh trước khi đóng cổng |
| 18. Báo cáo, slide, demo | — | — | Chưa bắt đầu |

Màn **Trang chủ** vẫn hiện số liệu minh họa (tổng số dư, tên, ảnh đại diện) và tab **Activity** là màn giữ chỗ.

### Hạ tầng

- 16 module backend trong `backend/src/modules/`, 45 migration.
- CI GitHub Actions: backend lint → test → build, mobile analyze → test. Triển khai Render và build Android chỉ chạy khi biến `ENABLE_DEPLOY=true`.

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

1. **Trang chủ dùng số liệu thật** (tổng số dư, tên, ảnh đại diện) — màn đầu tiên giảng viên nhìn thấy.
2. **Khép vòng kết bạn và vào nhóm**: mở deep link, quét QR, màn nhận lời mời, duyệt yêu cầu vào nhóm.
3. **Tab Thống kê** — backend đã đủ API.
4. **Màn chi tiết và xóa khoản chi.**
5. **Lưu trữ / đổi tên nhóm, xóa thành viên.**
6. **Nhãn nhóm.**
7. **Nhắc nợ** thay cho yêu cầu thanh toán tay đã tạm ngưng.
8. Chi tiêu định kỳ, tổng nợ song phương, xuất CSV/PDF — còn thiếu cả backend.
9. Phân hệ 18: kịch bản demo, seed dữ liệu demo, báo cáo, slide.
