/// Chính sách thử lại cho toàn app, gắn ở `ProviderScope` trong `main.dart`.
///
/// Riverpod 3 mặc định tự thử lại provider lỗi tới 10 lần (giãn cách 0,2 → 6,4 giây) và suốt lúc đó
/// giữ trạng thái `AsyncLoading` — `.when` hiện vòng quay, mất mạng thì người dùng chờ vô tận mà không
/// biết vì sao. App đã tự lo ngoại tuyến (kho cục bộ, đồng bộ lại khi có mạng) nên tắt hẳn: lỗi hiện
/// ngay, màn nào cần thì tự tải lại khi có mạng.
Duration? noAutoRetry(int retryCount, Object error) => null;
