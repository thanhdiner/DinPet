# DinPet Flutter

Ứng dụng Flutter cho khách hàng DinPet trên Android và Web. Repo này chứa client, dữ liệu demo và test Flutter. Backend Java được triển khai riêng.

## Chạy demo

```sh
flutter pub get
flutter run -d chrome
```

Chọn **Tài khoản thử** trên màn hình đăng nhập. Demo tự tạo mật khẩu tạm cho mỗi lần khởi động. Có thể đặt `DINPET_DEMO_PASSWORD` qua `--dart-define` nếu cần dữ liệu demo cố định. Giá trị truyền vào bản dựng Flutter có thể đọc được từ ứng dụng. Chỉ dùng dữ liệu giả.

## Java live

Truyền địa chỉ backend qua `DINPET_JAVA_BASE_URL` và bật `DINPET_JAVA_LIVE=true` bằng `--dart-define`. Máy chủ phải cho phép origin của ứng dụng. Nếu chỉ cấu hình địa chỉ, ứng dụng vẫn dùng demo cho phần lớn nghiệp vụ.

## Kiểm thử

```sh
flutter analyze
flutter test
```

Test mặc định không cần tài khoản Java. Chỉ bật bộ E2E khi đã chuẩn bị backend và cơ sở dữ liệu loopback dùng riêng cho test. Bộ này tạo và cập nhật dữ liệu. Cấp `DINPET_FIXTURE_PASSWORD` qua biến môi trường của tiến trình chạy test. Đặt `DINPET_FIXTURE_OUTBOX` qua Dart define trỏ đến thư mục thư thử nếu cần kiểm tra liên kết xác thực.

```sh
flutter test --dart-define=DINPET_RUN_JAVA_E2E=true test/java_loopback_e2e_test.dart
```

Xem thêm [hợp đồng Flutter](FLUTTER_CONTRACT.md) và [ma trận chức năng](FEATURE_MATRIX.md).
