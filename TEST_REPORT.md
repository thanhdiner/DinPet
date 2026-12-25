# Báo cáo kiểm thử DinPet Flutter (Checkpoint mới nhất)

- **Thời gian**: 2026-12-09
- **Kiểm tra tĩnh**: `flutter analyze lib/features` -> **0 lỗi**, **0 cảnh báo**.
- **Unit & Widget tests (`flutter test`)**: **17 passed, 9 skipped** (9 test trong `test/java_loopback_e2e_test.dart` bỏ qua mặc định khi không bật `DINPET_RUN_JAVA_E2E=true`).
- **Web server đang chạy**: `http://127.0.0.1:7357/` (chế độ **Mock**).

## 1. File đã sửa trong lượt này

- [orders_screen.dart](file:///f:/Flutter/dinpet/lib/features/orders/orders_screen.dart):
  - Sửa mapping `loadJavaOrderDetails`: đọc `detail['order']` (`fulfillmentLabel`, `fulfillmentStatus`, `paymentStatus`, `paymentMethod`, `fulfillmentType`, `address`, `notes`, `carrier`, `trackingNumber`) và `detail['items']` (danh sách sản phẩm) thay vì chỉ đọc cấp ngoài cùng.
  - Bổ sung callback `onOrderChanged` để tự nạp lại **Đơn của tôi** sau khi `cancelJavaOrder` thành công.

## 2. Kết quả kiểm thử hồi quy UI trên Chrome (`127.0.0.1:7357`, chế độ Mock)

| Luồng | Trạng thái | Chi tiết quan sát |
| --- | --- | --- |
| Hai biến thể & Giỏ hàng (`Hạt cho mèo`) | **PASS** | `Gói 500g` (`89.000 ₫` × 1) + `Gói 1.5kg` (`184.000 ₫` × 2) = `457.000 ₫`; thanh toán SePay QR mock -> mã `MOCK-456XRNBWA4L4S8VO`, trạng thái `paid`. |
| Quên mật khẩu -> Giao diện Token | **PASS** | Nhập `demo@dinpet.vn`, gửi yêu cầu -> chuyển sang form `Đặt lại mật khẩu bằng token` (`Mã token từ email`, `Mật khẩu mới`). |
| Đăng nhập khách & Tra cứu đơn | **PASS** | Đăng nhập bằng tài khoản thử và tra cứu đơn của phiên kiểm thử. |
| Nhân viên `Super Admin` & Xuất CSV | **PASS** | Hiển thị đủ 8 tab RBAC, xuất CSV `appointments` tạo `96 bytes`, đăng xuất sạch. |
| Console errors | **PASS** | **0 lỗi console**. |

## 3. Blocker & Phần chưa kiểm thử thực tế ở lượt này

1. **Tomcat loopback `127.0.0.1:18088` hiện đang OFFLINE**: Do máy chủ Java test chưa chạy sau khi khởi động lại, chưa kiểm thử được trên trình duyệt với backend Java thật các mục:
   - `Chi tiết đơn` (xác minh hiển thị JSON `detail['order']` + `detail['items']` từ Java thật sau sửa lỗi).
   - `cancelJavaOrder` trên đơn trạng thái `pending` mới.
   - `recordJavaSpaSandboxRefund` trên khoản có `refundDue > 0`.
   - `uploadJavaAvatar` / `submitJavaReview` chọn ảnh từ hộp thoại file OS, và `deactivateJavaCustomer` / `redeemAuthLink` trên DB test.
2. **Android emulator**: `flutter emulators` báo không có AVD nào được cài sẵn (không tự cài thêm theo quy tắc `AGENTS.md`).
