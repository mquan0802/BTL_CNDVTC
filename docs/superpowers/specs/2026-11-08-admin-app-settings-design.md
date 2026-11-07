# Cài đặt ứng dụng cho admin (tên, logo, màu chủ đạo) — Thiết kế

**Ngày:** 2026-11-08 · **Làn:** Backend + Mobile · **Nguồn:** yêu cầu người dùng ngày 2026-11-08; mở rộng màn quản trị Mục 7.10 của đặc tả `2026-09-01-quan-ly-chi-tieu-nhom-design.md`.

**Phụ thuộc đã có sẵn:** module `admin` (`AdminGuard`, mẫu `admin/share-channels`), `POST /upload/image` (Cloudinary), `fetchWithCache` + `LocalStore` (G3-6), `refetchOnReconnect`, `image_picker` (màn Hồ sơ).

## 1. Phạm vi

Admin cấu hình được ba thứ, áp dụng cho mọi người dùng:

- **Tên ứng dụng**: hiện ở đầu màn đăng nhập.
- **Logo**: ảnh upload lên Cloudinary, hiện ở đầu màn đăng nhập.
- **Màu chủ đạo**: chọn một trong 8 màu có sẵn; toàn app đổi theme ngay khi lưu.

Đồng thời đổi màu mặc định từ xanh lá đậm sang tông nhẹ hơn, và gỡ các chỗ gõ cứng màu thương hiệu để chúng đi theo theme.

**Ngoài phạm vi:** tên và logo ở thanh tiêu đề Trang chủ, ở `MaterialApp.title`; icon và tên dưới biểu tượng ngoài màn hình chính (Android không đổi được lúc chạy); nhập mã màu tự do.

## 2. Các quyết định đã chốt

| # | Quyết định | Lý do |
|---|---|---|
| 1 | Lưu ở **bảng một dòng `app_settings` có cột riêng** cho từng giá trị | Có kiểu rõ ràng, DTO kiểm được; ba giá trị không đáng dùng key-value. Thêm cài đặt thì thêm cột. |
| 2 | Màu chỉ chọn từ **bảng 8 màu**, không nhập hex | Không chọn ra được màu chói, khó đọc; không cần thư viện chọn màu. |
| 3 | Bảng màu nằm ở `contracts/app-colors.json`; backend và mobile đều giữ một bản trong code, test mỗi phía so với file này | Theo mẫu `money-fixtures.json`: hai phía không lệch nhau được mà không ai biết. |
| 4 | `GET /app-settings` **công khai** (không JWT) | Màn đăng nhập phải đọc được khi chưa có phiên. Dữ liệu không nhạy cảm. |
| 5 | Mobile đọc bản cache **trong `main()` trước `runApp`** để làm giá trị đầu | Tránh mỗi lần mở app nháy màu mặc định rồi mới chuyển sang màu admin đã chọn. |
| 6 | Chỉ màu **thương hiệu** chuyển sang theme; màu **ngữ nghĩa** giữ nguyên | Số dương đổi theo theme (vd. hồng) sẽ khó phân biệt với số âm màu đỏ. |
| 7 | Khối nổi bật đang dùng gradient xanh đậm bão hòa đổi sang `primaryContainer` / `onPrimaryContainer` | Đây là thay đổi chính làm giao diện dịu mắt hơn. Theme vốn dùng `DynamicSchemeVariant.tonalSpot` (mặc định của `ColorScheme.fromSeed`, Flutter SDK `material/color_scheme.dart`: "Builds pastel palettes with a low chroma"), nên phần đi qua theme đã dịu sẵn. |
| 8 | Lưu cài đặt **bắt buộc có mạng** | Giống màn cấu hình ngân hàng; cài đặt là dữ liệu chung, server là nguồn sự thật. |

## 3. Bảng màu

`contracts/app-colors.json` — mảng theo thứ tự hiển thị, phần tử đầu là mặc định:

| Mã | Tên hiển thị |
|---|---|
| `#4CAF50` | Xanh lá (mặc định) |
| `#26A69A` | Xanh ngọc |
| `#42A5F5` | Xanh dương |
| `#5C6BC0` | Chàm |
| `#AB47BC` | Tím |
| `#EC407A` | Hồng |
| `#FFA726` | Cam |
| `#8D6E63` | Nâu |

Định dạng mỗi phần tử: `{ "hex": "#4CAF50", "label": "Xanh lá" }`. Mã luôn viết hoa, dạng `#RRGGBB`.

## 4. Backend

### 4.1 Dữ liệu

Migration `1757700052000-CreateAppSettings.ts` tạo bảng và chèn sẵn dòng mặc định:

| Cột | Kiểu | Ràng buộc |
|---|---|---|
| `id` | `smallint` | PK, `CHECK (id = 1)`: bảng chỉ có một dòng |
| `app_name` | `varchar(50)` | not null, mặc định `'Quản lý chi tiêu nhóm'` |
| `logo_url` | `text` | nullable |
| `primary_color` | `varchar(7)` | not null, mặc định `'#4CAF50'` |
| `updated_at` | `timestamptz` | not null, mặc định `now()` |

Cập nhật `docs/superpowers/specs/schema.md` thêm bảng này.

### 4.2 API

Đặt trong module `admin` có sẵn: `AppSettingsEntity`, `AppSettingsService` (`get()`, `update(dto)`), hai controller theo mẫu `share-channels`.

| Phương thức | Đường dẫn | Bảo vệ | Body | Trả về |
|---|---|---|---|---|
| `GET` | `/app-settings` | công khai | — | `AppSettingsResponseDto` |
| `PATCH` | `/admin/app-settings` | `JwtAuthGuard + AdminGuard` | `UpdateAppSettingsDto` (mọi trường tùy chọn) | `AppSettingsResponseDto` |

`AppSettingsResponseDto`: `{ appName: string, logoUrl: string | null, primaryColor: string, updatedAt: string }`.

`UpdateAppSettingsDto`:

- `appName`: chuỗi, cắt khoảng trắng hai đầu, 1–50 ký tự.
- `logoUrl`: URL `https` hợp lệ hoặc `null` (gỡ logo).
- `primaryColor`: phải thuộc `APP_PRIMARY_COLORS` (hằng trong code, khớp `contracts/app-colors.json`); sai thì 400.

`update` luôn đặt lại `updated_at = now()`.

### 4.3 Test

- Unit `app-settings.service.spec.ts`: `get` trả dòng mặc định; `update` chỉ đổi trường được gửi.
- Unit: `APP_PRIMARY_COLORS` khớp `contracts/app-colors.json`.
- Unit `UpdateAppSettingsDto` (class-validator): màu ngoài bảng, tên rỗng/quá dài/`null`, logo không phải https đều bị từ chối.
- Tích hợp (Neon, mức service như các test tích hợp khác của repo): migration chèn đúng một dòng; `CHECK id = 1` chặn dòng thứ hai; `update` rồi `get` thấy giá trị mới. Test trả lại cài đặt cũ khi xong vì DB dùng chung. Chặn 403 cho người không phải admin đã có ở `admin.guard.spec.ts`.

## 5. Mobile

### 5.1 Dữ liệu và theme

- `features/app_settings/`:
  - `domain/app_settings.dart`: model `AppSettings` (`appName`, `logoUrl`, `primaryColor`), `AppSettings.defaults`, `fromJson`/`toJson`, hằng `appPrimaryColors` (danh sách `(Color, String label)`). `fromJson` gặp màu không có trong bảng thì dùng màu mặc định.
  - `data/app_settings_service.dart`: `get()` gọi `GET /app-settings`, `update(Map)` gọi `PATCH /admin/app-settings`.
  - `appSettingsProvider`: tải từ máy chủ rồi lưu vào box riêng `Boxes.appSettings`, kèm `refetchOnReconnect`. Mọi lỗi đều lùi về bản lưu trên máy, chưa có thì `AppSettings.defaults`; không làm hỏng app.
  - `currentAppSettingsProvider`: giá trị đang áp dụng (bản mới nhất, trong lúc tải lần đầu thì giá trị ban đầu).
- `main()`: đọc bản lưu từ `Boxes.appSettings` trước `runApp`, override giá trị ban đầu (`initialAppSettingsProvider`). `appSettingsProvider` khi đang tải trả giá trị ban đầu này.
- `AppTheme.light(seed)` / `AppTheme.dark(seed)` nhận màu seed. `GroupExpenseApp` (cả nhánh màn bảo trì) đọc `appSettingsProvider` để dựng theme.
- Không dùng `fetchWithCache`/`apiCache` vì box đó bị xóa khi đổi tài khoản; cài đặt là dữ liệu chung nên box `app_settings` nằm trong `Boxes.all` nhưng ngoài `Boxes.cache` — đăng xuất lúc offline thì màn đăng nhập vẫn đúng logo và màu.

### 5.2 Gỡ màu gõ cứng

**Chuyển sang theme (màu thương hiệu):**

| Vị trí | Hiện tại | Đổi thành |
|---|---|---|
| `home_screen.dart` ~78–81, vòng avatar | gradient `E8F5E9→C8E6C9`, viền `4CAF50` | nền `primaryContainer`, viền `primary` |
| `home_screen.dart` ~345, nút "Thêm chi tiêu" | gradient `2E7D32→43A047`, chữ `onPrimary` | nền `primaryContainer`, chữ `onPrimaryContainer` |
| `home_screen.dart` ~417, bóng nút nổi bật | `2E7D32` alpha 0.3 | `primary` alpha 0.2 |
| `home_screen.dart` ~489, "Xem tất cả" | `2E7D32` | `primary` |
| `my_groups_screen.dart` ~59, FAB tạo nhóm | `backgroundColor: _green`, `foregroundColor: white` | bỏ hai override, dùng mặc định M3 (`primaryContainer`) |
| `my_groups_screen.dart` ~91, nút `FilledButton` | `backgroundColor: _green` | bỏ override, dùng `primary` của theme |
| `profile_screen.dart` ~148–154, huy hiệu tiền tệ | nền `D1FAE5`, chữ `059669` | nền `primaryContainer`, chữ `onPrimaryContainer` |

**Giữ nguyên (màu ngữ nghĩa hoặc trang trí):** số tiền dương/âm và nền icon tương ứng (`home_screen.dart` ~213–257, `_green`/`_red` ở `my_groups_screen.dart` ~330), huy hiệu "Đã đồng bộ", bảng màu avatar (`_avatarPalette`, `_avatarColors`), icon tích xanh ở `add_member_sheet.dart`, màu logo Google, shimmer.

### 5.3 Màn admin

- `admin_screen.dart`: thêm mục **"Cài đặt ứng dụng"** ở đầu danh sách, hiện tên app và chấm màu hiện tại; bấm mở `AppSettingsFormScreen`.
- `AppSettingsFormScreen`:
  - Ô nhập tên (bắt buộc, tối đa 50 ký tự).
  - Logo: ảnh xem trước (hoặc icon dự phòng), nút "Chọn ảnh" (`image_picker` → `POST /upload/image` → lấy URL), nút "Gỡ logo".
  - Lưới 8 ô màu tròn, ô đang chọn có dấu tích; có `Semantics` label là tên màu.
  - Nút "Lưu": chỉ gửi trường đã đổi; thành công thì `ref.invalidate(appSettingsProvider)` rồi đóng màn với `true`. Offline thì vô hiệu nút và hiện ghi chú như màn cấu hình ngân hàng. Lỗi thì SnackBar `userMessage(e)`.

### 5.4 Màn đăng nhập

Thêm phía trên khung đăng nhập: logo 72×72 (`Image.network`, `errorBuilder` và trường hợp `logoUrl == null` đều hiện icon dự phòng) và tên app, đọc từ `appSettingsProvider`.

### 5.5 Test (chạy `flutter test -j 1`)

- `AppSettings.fromJson`: đọc đủ trường; màu ngoài bảng thì về mặc định; `logoUrl` null.
- `appPrimaryColors` khớp `contracts/app-colors.json`.
- Widget: màn đăng nhập hiện tên app lấy từ provider được override.

## 6. Tài liệu cần sửa

- `contracts/README.md`: thêm dòng `app-colors.json` vào bảng tệp.
- `docs/superpowers/specs/schema.md`: thêm bảng `app_settings`.
