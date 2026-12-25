# UI Handoff – DinPet Flutter

Tài liệu bàn giao giao diện (`lib/features/` và `assets/`) để Codex nối vào `DinPetApp(screens: {...})` trong `lib/main.dart` theo `FLUTTER_CONTRACT.md` và `FEATURE_MATRIX.md`.

## 1. Màn hình & Route trong `lib/features/dinpet_features.dart`

```dart
import 'package:dinpet/features/dinpet_features.dart';
```

| Route (`AppRoutes`) | Đường dẫn | Widget | Trạng thái tích hợp |
| --- | --- | --- | --- |
| `AppRoutes.home` | `/` | `HomeScreen` | Đã nối `AppController` (live + mock) |
| `AppRoutes.products` | `/san-pham` | `ProductsScreen` | Đã nối `AppController` (live + mock) |
| `AppRoutes.productPattern` | `/san-pham/:id` | `ProductDetailScreen` | Đã nối `loadVariants`, `loadJavaProductDetails`, `submitJavaReview` (kèm ảnh multipart test) |
| `AppRoutes.cart` | `/gio-hang` | `CartScreen` | Đã nối `CartLine.key`, `line.unitPrice`, `previewCoupon`, `checkout(sandbox: ...)` + `confirmJavaSandboxOrder` khi `sepaySandboxEnabled` |
| `AppRoutes.orders` | `/don-hang` | `OrdersScreen` | Đã nối `loadOrders`, `lookupOrder`; ẩn SePay mock khi `liveMode` |
| `AppRoutes.booking` | `/dat-lich` | `BookingScreen` | Đã nối `loadSlots(serviceIds: ...)`, `book`, `lookupBooking`, `Booking.holdExpiresAt`, SSE `watchJavaBooking(JavaBookingStream.availability)` và **SePay Spa Sandbox** (`loadJavaSpaBill`, `startJavaSpaSandbox`, `confirmJavaSpaSandbox`) |
| `AppRoutes.account` | `/tai-khoan` | `AccountScreen` | Đã nối `signIn`, `signOut`, `register`, `changePassword`, `requestAuthLink` |
| `AppRoutes.staffLogin` | `/nhan-vien` | `StaffWorkspaceScreen` | Đã nối `signIn(..., staff: true)`, `access`, `loadStaffData`, `submitJavaStaffAction`, `countJavaStock` (live) & `OperationsRepository` (mock) |

Màn hình mở rộng điều hướng từ `AccountScreen` (có thể gắn thêm route `AppRoutes.chat`, `AppRoutes.contact`, `AppRoutes.accountProfile` nếu muốn):
- `ChatScreen` (`lib/features/chat/chat_screen.dart`): Nối `loadJavaChat` / `sendJavaChat` / `changeJavaChatMode(ChatMode.staff)` khi `liveMode`, và `customerChat` / `sendChat` khi mock.
- `CustomerProfileScreen` (`lib/features/account/customer_profile_screen.dart`): Nối `saveJavaCustomerProfile`, `uploadJavaAvatar`, `removeJavaAvatar`, `loadJavaPreferences`, `saveJavaPreferences`, `loadJavaNotifications`, `markJavaNotificationsRead`, `signOutOtherJavaDevices`.
- `ContactScreen` (`lib/features/contact/contact_screen.dart`): Nối `sendContact(ContactMessage)`.
- `PetProfilesScreen` (`lib/features/pets/pet_profiles_screen.dart`): Demo UI riêng qua `DinPetFeatureBridge` (Java chưa có endpoint thú cưng phía khách).

## 2. Assets & Dependency

- Assets (45 tệp ảnh trong `assets/images/dinpet/`): đã khai báo trong `pubspec.yaml`.
- Không thêm package ngoài.
- **Chưa hỗ trợ chọn ảnh từ thư viện thiết bị**: Upload avatar (`CustomerProfileScreen`) và ảnh review (`ProductDetailScreen`) hiện dùng bytes PNG mẫu hợp lệ để test multipart do chưa có `image_picker` trong `pubspec.yaml`.

## 3. Phần còn đánh dấu chưa hỗ trợ / phụ thuộc package ngoài

- **Hồ sơ thú cưng phía khách**: Java không có servlet khách (`/tai-khoan/thu-cung`), nên `PetProfilesScreen` dùng mock riêng ở `DinPetFeatureBridge`.
- **Chọn ảnh & lưu tệp xuất báo cáo**: Upload avatar (`CustomerProfileScreen`) và ảnh đánh giá (`ProductDetailScreen`) đã nối `image_picker: ^1.2.4` + `JavaImage.fromPicker(XFile)`. Xuất báo cáo `showStaffExportDialog` hiển thị dung lượng + xem trước bytes tải về (chưa có `file_saver` để lưu trực tiếp ra ổ đĩa trên mobile).
- **Thanh toán ngân hàng thật / SMTP thật**: Chỉ dùng `confirmJavaSandboxOrder` / `confirmJavaSpaSandbox` / `recordJavaSpaSandboxRefund` trên backend loopback test (`sepaySandboxEnabled`).
- **Đã nối đầy đủ trong đợt này**:
  - `OrdersScreen`: `loadJavaOrderDetails`, `cancelJavaOrder`.
  - `CustomerProfileScreen` & `account_extended_sheets.dart`: `deactivateJavaCustomer`, `redeemAuthLink`.
  - `StaffWorkspaceScreen` & `staff_extra_tabs.dart`: **Chat nhân viên** (`loadJavaStaffChats`, `loadJavaStaffChat`, `replyJavaStaffChat`, `endJavaStaffChat`), **Quản trị tài liệu RAG** (`loadJavaRagDocuments`, `loadJavaAiConfiguration`, `saveJavaRagDocument`, `deleteJavaRagDocument`), **Xuất báo cáo CSV/PDF/XLSX** (`exportJavaStaff`), và **Hoàn tiền Spa Sandbox** (`recordJavaSpaSandboxRefund`).
