# Group Expense Mobile

Ứng dụng Flutter quản lý chi tiêu và công nợ nhóm.

## Chạy dự án

```powershell
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:4010
```

Khi chạy Android Emulator với backend thật, dùng `API_BASE_URL=http://10.0.2.2:3000/api/v1`. Khi chạy trên thiết bị thật, thay bằng địa chỉ IP LAN của máy chạy backend.

## Kiến trúc khung mobile


Tầng gọi API dùng **Dio viết tay**, không sinh client từ Swagger. Các module kiểm soát trực tiếp interceptor, retry, envelope lỗi và token trong cùng một client dùng chung. DTO/model của từng tính năng vẫn phải bám theo hợp đồng Swagger.

## Kiểm tra chất lượng

```powershell
dart analyze
flutter test
```
## group_expense

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to help you get started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/).

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
