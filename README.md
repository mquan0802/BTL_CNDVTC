# Ứng dụng quản lý chi tiêu, chia tiền và theo dõi công nợ nhóm

Đồ án môn Lập trình di động — Học viện Ngân hàng.

Kho mã chứa bộ khung ứng dụng cùng các module backend và database migrations đã được thiết lập. Các module nghiệp vụ tiếp theo đang được hoàn thiện theo phân công.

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

Màn hình tạm có nút **Kiểm tra kết nối backend** — bấm vào để xác nhận toàn bộ chuỗi Flutter → Dio → NestJS → PostgreSQL đã thông.

**Địa chỉ API mặc định là `http://10.0.2.2:3000/api/v1`** (cách máy ảo Android trỏ về `localhost` của máy tính). Với các nền tảng khác:

```bash
# Chạy trên Chrome hoặc iOS simulator
flutter run --dart-define=API_BASE_URL=http://localhost:3000/api/v1

# Chạy trên điện thoại thật cùng mạng Wi-Fi
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000/api/v1
```

> ⚠️ **Android toolchain chưa được cài trên máy hiện tại.** Muốn build APK hoặc chạy máy ảo Android, cần cài Android Studio kèm Android SDK, rồi chạy `flutter doctor` để kiểm tra lại. Hiện tại chỉ chạy được trên Chrome.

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

## Trạng thái triển khai các module

### Backend (`backend/src/modules/`)
- [x] Cơ sở dữ liệu & Migrations (17 bảng: Users, Groups, Expenses, Settlements, PaymentIntents, WebhookEvents, Ledger...)
- [x] Module `auth` (Đăng nhập, Đăng ký, Refresh Token)
- [x] Module `users` (Quản lý người dùng & bạn bè)
- [x] Module `groups` (Quản lý nhóm chi tiêu & thành viên)
- [x] Module `upload` (Tải lên hình ảnh/hóa đơn)
- [ ] Module `expenses` (Khoản chi & 4 kiểu chia tiền)
- [ ] Module `settlements` & `payments` (Thanh toán công nợ VietQR Gateway & Ngoài hệ thống)
- [ ] Module `notifications` & Worker nền

### Mobile (`mobile/lib/features/`)
- [ ] Màn hình Đăng nhập / Đăng ký
- [ ] Màn hình Quản lý Nhóm
- [ ] Màn hình Quản lý Khoản chi
- [ ] Màn hình Thanh toán Công nợ (VietQR Mock Gateway & Xác nhận thủ công)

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
npm run lint             # Kiểm tra và sửa lỗi định dạng

npm run migration:create -- src/database/migrations/TenMigration
npm run migration:generate -- src/database/migrations/TenMigration
npm run migration:run
npm run migration:revert
```

### Mobile

```bash
flutter run              # Chạy ứng dụng
flutter test             # Chạy kiểm thử
flutter analyze          # Phân tích tĩnh
flutter build apk        # Đóng gói APK (cần Android SDK)
```

---

## Việc tiếp theo

| Người | Việc đầu tiên |
|---|---|
| BE-1 | Thiết kế schema, viết migration đầu tiên, dựng module `auth` |
| BE-2 | Dựng module `expenses` cùng hàm chia tiền và kiểm thử theo thuộc tính cho bất biến tổng số dư bằng 0 |
| BE-3 | Dựng khung `notifications` và Mock Payment Gateway |
| MB-1 | Dựng luồng đăng nhập và danh sách nhóm trong `lib/features/` |
| MB-2 | Dựng màn hình số dư và thống kê |
