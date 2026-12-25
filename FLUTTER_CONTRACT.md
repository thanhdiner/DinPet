# Contract tích hợp DinPet Flutter

## Chọn ảnh trên Chrome

Gọi `ImagePicker().pickImage(source: ImageSource.gallery)` trực tiếp từ thao tác người dùng. Hủy chọn trả `null`. Chuyển `XFile` qua `await JavaImage.fromPicker(file)` rồi gọi `uploadJavaAvatar(image)` hoặc `submitJavaReview(..., images: images)`. Dùng bytes để preview với `Image.memory`. Picker có thể cho chọn định dạng khác, adapter chỉ nhận JPEG/PNG tối đa 2 MiB và Java kiểm tra lại nội dung ảnh.

Review tối đa 5 ảnh tính cả ảnh cũ. Bỏ qua `keepImageIds` để giữ toàn bộ ảnh đã lưu, truyền tập ID ảnh muốn giữ để thay thế hoặc gỡ ảnh, truyền `{}` để gỡ tất cả. Lấy ID đã lưu từ `loadMyJavaReview(productId)` (`imageIds`) và hiển thị qua `loadJavaReviewImage(id)`.

## Luồng Java chờ nối giao diện

| Luồng | Cách gọi từ UI |
| --- | --- |
| Hủy đơn | Đọc `loadJavaOrderDetails(code)` theo phiên khách, gọi `cancelJavaOrder(code)`, rồi nạp lại đơn và tồn. Java quyết định trạng thái nào được hủy. |
| Đặt lại mật khẩu | Gọi `requestAuthLink(email, AuthLinkPurpose.resetPassword)`. Java chỉ phát liên kết cho email đủ điều kiện. Khi mở link và có token, gọi `redeemAuthLink(token, AuthLinkPurpose.resetPassword, password: newPassword)`. Sau khi thành công, đăng nhập lại bằng mật khẩu mới. `staff: true` dành cho luồng nhân viên. |
| Vô hiệu hóa tài khoản | `deactivateJavaCustomer(password)` yêu cầu mật khẩu hiện tại. Controller cập nhật phiên khách sau khi Java xác nhận. |
| Chat nhân viên | Dùng `loadJavaStaffChats()`, `loadJavaStaffChat(id, afterId: ...)`, `replyJavaStaffChat(id, message, replyToId: ...)`, `endJavaStaffChat(id)`. Tin nhắn đọc qua `content` và `senderType`. |
| Xuất báo cáo thu tiền | `exportJavaStaff(JavaStaffExport.finance, format, filters: {...})` với quyền `finance.export`. Dùng `period: 'custom'`, `from` và `to` dạng `YYYY-MM-DD` để khớp kỳ đang hiển thị. UI lưu bytes với phần mở rộng tương ứng CSV/PDF/XLSX. |
| Đối soát Spa mô phỏng | Khi `sepaySandboxEnabled`, dùng `loadStaffData(JavaStaffData.prepayments)` để lấy mã giao dịch cần hoàn và gọi `recordJavaSpaSandboxRefund(reference, refundReference)` theo quyền `appointments.collect`. Nạp lại danh sách sau khi ghi nhận. |

## AI/RAG và thanh toán ở môi trường test

| Luồng | Điểm nối UI |
| --- | --- |
| Trợ lý chat | Sau khi gửi tin và nếu `javaAiFixtureEnabled` đang bật, gọi `processJavaChatAi()`. Kết quả có `messages` hoặc `skipped`. Nạp tiếp hội thoại theo ID như chat thường. Java fixture truy xuất tài liệu RAG trong DB test và trả trích đoạn để kiểm thử giao diện. |
| Quản trị RAG | `loadJavaRagDocuments()`, `saveJavaRagDocument({id, title, category, keywords, content, active, file})`, `deleteJavaRagDocument(id)`. Gửi nội dung văn bản hoặc `JavaUpload(bytes, filename)`. Java hỗ trợ TXT, Markdown, CSV, JSON, PDF và DOCX. Cần quyền `customers.edit`. `loadJavaAiConfiguration()` trả cấu hình hiển thị, không trả khóa nhà cung cấp. |
| Hóa đơn Spa | `loadJavaSpaBill({requestId, code})`. Chọn đúng một mã: ID yêu cầu trong lịch sử theo phiên khách hoặc mã tra cứu vãng lai. `JavaSpaBill` có `amount`, `canStart`, `paid`, `refundDue`, `refunded` và mã/hạn của giao dịch đang chờ nếu có. Số tiền tính bằng VND. |
| SePay Spa mô phỏng | Khi `sepaySandboxEnabled`, gọi `startJavaSpaSandbox({requestId, code})` để nhận mã giao dịch và hạn, rồi `confirmJavaSpaSandbox(reference, {requestId, code})`. Chỉ hiển thị mã tham chiếu thử; API mô phỏng không trả QR, số tài khoản hoặc hướng dẫn chuyển tiền. |
| Đối soát và giao dịch ngân hàng | `recordJavaSpaSandboxRefund(reference, refundReference)` chỉ ghi nhận đối soát thử khi Java báo cần hoàn. Đơn bán lẻ dùng `checkout(details, sandbox: true)` rồi `confirmJavaSandboxOrder(code)`. Không có hoàn hoặc chuyển tiền ngân hàng. |

Hai cờ test lấy từ phiên Java trên loopback. Tránh dùng UI hoặc dữ liệu mock để biểu diễn xác nhận thanh toán Java đã thành công.

## Biến thể và giỏ hàng

Antigravity dùng `loadVariants(product.id)` ở cả chế độ demo và Java. Kết quả là các `Product` đại diện cho từng lựa chọn, có cùng ID sản phẩm gốc, `variantId` riêng, đơn giá và tồn theo biến thể. Khi khách chọn một lựa chọn, truyền trực tiếp lựa chọn đó vào `addToCart(selectedVariant, quantity: ...)`. Nếu giao diện chỉ giữ ID, gọi `await addVariantToCart(product.id, variantId, quantity: ...)` để lấy lại dữ liệu hiện tại trước khi thêm.

Giỏ hiển thị `line.product.name`, `line.unitPrice`, `line.quantity` và `line.total`. Đổi số lượng và xóa bằng `line.key` với `setCartQuantity` và `removeFromCart`. Client chỉ gửi ID sản phẩm, ID biến thể và số lượng. Java kiểm tra tồn từng biến thể và tồn chung trong cùng giao dịch, đồng thời trả `items` với `variantId`, `unitPrice` và `quantity` đã lưu. Màn xác nhận dùng `Order.lines` và `Order.total` từ phản hồi Java. Tồn storefront là lượng khả dụng sau giữ chỗ chưa hết hạn. Thao tác kiểm kê dùng tồn vật lý từ danh mục nhân viên làm `expected`.

Xem [ma trận chức năng và quyền](FEATURE_MATRIX.md) để đối chiếu Java. Codex giữ `lib/core/`, `lib/data/`, `lib/domain/`, `lib/dinpet.dart`, `lib/main.dart`, `pubspec.yaml` và test. Antigravity giữ `lib/features/` và `assets/`. Ghi widget, route, asset và dependency cần đăng ký trong `UI_HANDOFF.md`.

## Cách nối màn hình

- Import `package:dinpet/dinpet.dart`. Đăng ký `Map<String, WidgetBuilder>` vào `DinPetApp(screens: ...)` ở `lib/main.dart`.
- Gọi `DinPetScope.watch(context)` trong `build` để cập nhật trạng thái. Callback có thể dùng `DinPetScope.read(context)`. UI giữ trạng thái tải và lỗi của các hàm trả `Future`. `AppException.message` là thông báo tiếng Việt.
- Điều hướng qua `Navigator.pushNamed(context, route)`. `AppRoutes.pages` liệt kê các route và nhãn tiếng Việt. `AppRoutes.product(id)` tạo đường dẫn chi tiết, `AppRoutes.productId(context)` đọc ID, `AppRoutes.uri(context)` đọc query. Cả đường dẫn `/san-pham/:id` lẫn URL Java `/san-pham/chi-tiet?id=...` dùng `productPattern`.
- Dùng `AppTheme.spacing`, `AppTheme.radius`, `Theme.of(context).colorScheme` và `formatVnd(int?)`. Locale là `vi_VN`. ID là `String`, tiền dùng số nguyên VND, ngày giờ đặt lịch dùng giờ trên đồng hồ của cửa hàng (UTC+7). Với `BookingSlot`, dùng `time` để gửi yêu cầu và `label` hoặc formatter để hiển thị. `Booking.status` là enum, `holdExpiresAt` chỉ có khi giữ chỗ.
- Dữ liệu trả về là snapshot chỉ đọc. Widget muốn biểu diễn trạng thái mới sau thao tác mock có thể nạp lại hoặc theo dõi `AppController`. Test có thể tiêm controller qua `DinPetApp(controller: ...)`. Code khởi động dùng chung hai repository mock từ bridge Antigravity để lịch, tài khoản, tồn và đơn do khách tạo nhìn thấy ở phần nhân viên.

| Điểm vào | Builder hoặc route |
| --- | --- |
| Đã nối từ handoff | `home`, `products`, `productPattern`, `cart`, `orders`, `booking`, `account`, `staffLogin` |
| Khách mở rộng | `services`, `bookingTracking`, `orderTracking`, `contact`, `chat`, `accountLogin`, `accountRegister`, `accountVerify`, `accountForgot`, `accountReset` |
| Khách cần phiên | `orderHistory`, `accountProfile`, `accountBookings`, `accountPassword`, `accountSettings`, `accountNotifications` |
| Nhân viên và quản trị | `admin`, `bookingRequests`, `appointments`, `prepayments`, `customers`, `pets`, `adminServices`, `adminProducts`, `productGroups`, `inventory`, `purchases`, `suppliers`, `sales`, `onlineOrders`, `coupons`, `finance`, `reviews`, `adminContacts`, `adminChat`, `adminNotifications` |
| Tài khoản nhân viên | `staffLogin`, `staffRegister`, `staffVerify`, `staffForgot`, `staffReset`, `staffEmail`, `staffProfile`, `staffPassword` |
| Chỉ quản trị | `staffAccounts`, `staffRoles`, `customerAccounts`, `shopSettings` |

Route kiểm tra lại khi phiên thay đổi. Builder đăng nhập được dùng ở route bị chặn để cập nhật tại chỗ sau khi đăng nhập qua controller. `AppRoutes.employeePages(controller.access)` trả menu theo quyền. Builder nhân viên bàn giao đang giữ phiên riêng qua bridge. Khi nối các route admin riêng, chuyển form sang `controller.signIn(..., staff: true)` để dùng chung guard. Các màn chưa có builder hiển thị trạng thái chờ tích hợp.

## API của AppController

| Phần | Contract |
| --- | --- |
| Danh mục | `loadProducts({query, categoryId})`, `loadCategories()`, `loadProduct(id)`, `loadServices()` |
| Giỏ và đơn | `cart`, `cartCount`, `cartTotal`, `addToCart(product, {quantity})`, `setCartQuantity(id, quantity)`, `removeFromCart(id)`, `checkout(CheckoutDetails)`, `loadOrders()`, `lookupOrder({code, phone})`, `previewCoupon(code)` |
| Thanh toán đơn mock | `simulateOnlinePayment(order.code)` sau khi người dùng xác nhận mock. Demo hỗ trợ tiền mặt tại cửa hàng và SePay giả lập. Các lựa chọn chuyển khoản thường/COD trên UI cần đối chiếu với quy tắc đặt đơn của Java. |
| Lịch khách | `loadSlots({date, serviceId, serviceIds})`, `book(BookingRequest)`, `lookupBooking(code)`, `loadBookings()`. Khi có nhiều dịch vụ, truyền `serviceIds: Set<String>` và để nguyên `slot.time`. |
| Thanh toán Spa mock | `startPrepayment(code)`, `bookingPayment(code)`, `simulateBookingPayment(code)`. Hiển thị tham chiếu thử và trạng thái từ `Prepayment`. Không gắn QR ngân hàng thật với giao dịch mock. |
| Phiên | `customer`, `employee`, `access`, `authBusy`, `signIn({email, password, staff})`, `signOut({staff})`. Với `staff: true`, đối số `email` nhận username. Hai phiên tách riêng. |
| Tài khoản | `register({name, email, password, staff, username})`, `requestAuthLink(email, purpose, {staff})`, `redeemAuthLink(token, purpose, {password})`, `changePassword(current, password, {staff})`, `updateName(name, {staff})`. Mock email vào `MockAuthRepository.outbox`, chỉ để thử nghiệm. |
| Quản lý quyền | `accounts({staff})`, `groups`, `setAccount(id, {active, approved, groupId})`, `saveGroup(StaffGroup)`, `deleteGroup(id)`, `permissionAudit`, `provisionStaff({username, name, role, groupId})`, `resetStaffPassword(id)`. Hai hàm cấp/reset trả mật khẩu tạm lần đó. Giữ nguyên mã quyền `module.action`. |
| Spa nhân viên | `staffOverview`, `requests`, `decideBooking(code, {approve, assigneeId})`, `appointments`, `careWorkers`, `saveAppointment(request, assigneeId, {id})`, `updateAppointment(id, status)`, `collectAppointment(id, method)`, `prepayments`, `refundPrepayment(reference, refundReference)` |
| Danh mục quản lý | `managedServices`, `saveService(service)`, `deleteService(id)`; `records(kind)`, `saveRecord(kind, record)`, `deleteRecord(kind, id)` cho nhóm CRUD cơ bản; bản ghi mới dùng ID rỗng. |
| Thiết lập tiệm | `shopSettings`, `saveSettings(ShopSettings)` |
| Kho và nhập | `inventory`, `saveProduct(product)`, `ledger`, `countStock(id, stock)`, `setOpeningCost(id, cost)`, `archiveProduct(id, archived)`, `receipts`, `saveReceipt(supplierId, lines, {id})`, `confirmReceipt(id)` |
| Bán lẻ | `sales`, `sell(lines, method, {discount})`, `returnSale(id, lines, {restock})`, `cancelSale(id)`, `onlineOrders`, `actOnOrder(code, action, {carrier, trackingNumber})`, `coupons`, `saveCoupon(coupon)`, `finance(from, until)`. `until` là mốc loại trừ. |
| Liên hệ | `sendContact(ContactMessage)` trả thông báo xác nhận. Số điện thoại bắt buộc. |
| Chat | `customerChat`, `sendChat(body, {replyTo})`, `changeChatMode(mode)`, `staffChats`, `replyToChat(id, body, {replyTo})`, `moderateChat(id, mode)`. Chế độ AI trong mock lưu trạng thái. Mock chỉ có phản hồi do nhân viên nhập. |
| Xuất | `exportCsv(StaffExport, {selectedIds, from, until})` trả `Uint8List` CSV UTF-8 BOM. Dùng `from/until` bắt buộc với báo cáo thu tiền. Platform/UI xử lý tải và lưu tệp. |

Chế độ demo dùng nút Tài khoản thử. Mật khẩu tạm được tạo khi chạy, hoặc nhận qua `DINPET_DEMO_PASSWORD` dành riêng cho demo. Dữ liệu và phiên demo được đặt lại khi khởi động lại app.

## Kết nối Java cục bộ

Mặc định app chạy demo. Chỉ truyền `DINPET_JAVA_BASE_URL` để bật adapter đọc giờ trống và tra cứu đơn. Thêm `DINPET_JAVA_LIVE=true` để catalog, phiên, giỏ/đơn, liên hệ và lịch của `AppController` dùng Java. Đặt frontend và backend trên cùng hostname (khác port được). Tránh trộn `localhost` với `127.0.0.1`, vì trình duyệt quản lý cookie theo hostname.

```powershell
flutter run -d chrome --web-hostname=127.0.0.1 --web-port=7357 --dart-define=DINPET_JAVA_BASE_URL=http://127.0.0.1:18088 --dart-define=DINPET_JAVA_LIVE=true
```

Tomcat test dùng `PETCARE_FLUTTER_DEV_ORIGIN=http://127.0.0.1:7357`. Java chỉ gửi CORS cho origin loopback đúng giá trị đã cấu hình và các route được phép. BrowserClient bật gửi cookie; client native lưu `JSESSIONID` theo origin trong bộ nhớ. Cookie `HttpOnly` do Tomcat phát hành, Java luân chuyển session ID khi đăng nhập. `GET /api/flutter/session` trả hai mã CSRF và snapshot của phiên khách/nhân viên. Giữ hai phiên độc lập trong cùng cookie. Flutter đọc lại phiên sau đăng nhập, đăng xuất và đổi mật khẩu. Trước mỗi POST biểu mẫu cũ, kể cả `POST /dat-lich`, adapter lấy lại CSRF đúng vai trò theo cookie hiện tại. UI chỉ gọi `book` và `signOut(staff: true)`. Server vẫn quyết định quyền, quyền sở hữu và phạm vi lịch. Không dùng JWT hoặc đặt mật khẩu vào URL.

| Phạm vi | API Java và cách gọi từ controller |
| --- | --- |
| Danh mục/dịch vụ | `GET /api/flutter/{products,product,categories,services}`. Các hàm `loadProducts`, `loadProduct`, `loadCategories`, `loadServices` chuyển sang dữ liệu thật khi `liveMode`. Dùng `loadJavaProductDetails(id)` lấy ảnh/đánh giá, `loadJavaVariants(id)` lấy các `Product` có `variantId`. Hiển thị biến thể từ Java và truyền biến thể đã chọn vào `addToCart`. Khi chỉnh số lượng, truyền `CartLine.key` (ID hoặc ID sản phẩm và biến thể). |
| Phiên và tài khoản | Dùng `signIn`, `signOut`, `register`, `changePassword`, `updateName`, `requestAuthLink`, `redeemAuthLink`. Các thao tác gửi biểu mẫu qua route cũ, controller nạp lại snapshot Java. Đăng ký nhân viên dùng `registerJavaStaff`, email xác minh và Admin duyệt theo Java. |
| Giỏ, voucher, đơn | Giỏ ở Flutter. `previewCoupon` gọi endpoint Java hiện có. `checkout` gọi `POST /api/flutter/checkout` và tái sử dụng handler Java cũ. Mặc định là nhận và trả tại tiệm (`PICKUP`/`PAY_AT_STORE`). `loadOrders`, `loadJavaOrderDetails`, `cancelJavaOrder` và `lookupOrder` đọc hoặc cập nhật đơn thật theo phiên/quy tắc tra cứu. |
| Đặt lịch | `loadSlots` dùng `GET /dat-lich/gio-trong`, với ID dịch vụ Java trong chế độ live. `book` gửi form `POST /dat-lich` có CSRF, nhiều dịch vụ và `BookingRequest.backupTime` tùy chọn. `lookupBooking(code)` lấy `Booking.request.petName`, `Booking.request.species` và `Booking.serviceName` từ Java, kể cả sau khi mở lại bằng mã. `Booking.serviceName` ghép tên nhiều dịch vụ bằng ` · `. Mã vãng lai cho phép tra lịch tương ứng. Mã của lịch gắn tài khoản cần đúng phiên chủ sở hữu. `loadBookings` cũng trả thông tin thú cưng, hiện lấy trang đầu. DAO quản lý giữ chỗ và hết hạn. |
| Đánh giá và ảnh | `loadMyJavaReview`, `submitJavaReview(..., images: ...)` giữ ảnh đang có và gửi ảnh mới qua multipart. `JavaImage(bytes, filename)` dùng JPEG/PNG theo Java. `loadJavaReviewImage(id)` tải qua phiên hiện tại. `uploadJavaProductImage(id, image, variantId: ..., primary: ...)` dùng quyền sửa sản phẩm. `sendContact` dùng form cũ có CSRF. |
| Hồ sơ, thông báo | `saveJavaCustomerProfile`, `uploadJavaAvatar`, `removeJavaAvatar`, `javaAvatarUrl`, `loadJavaPreferences`, `saveJavaPreferences`, `loadJavaNotifications`, `markJavaNotificationsRead`, `signOutOtherJavaDevices`, `deactivateJavaCustomer(password)`. |
| Chat | `loadJavaChat`, `sendJavaChat`, `changeJavaChatMode`, `loadJavaStaffChats`, `loadJavaStaffChat`, `replyJavaStaffChat`, `sendJavaChatTyping`, `toggleJavaChatReaction`, `endJavaStaffChat`. Chat dùng cookie riêng của Java. Ảnh riêng tư lấy bằng `loadJavaChatImage(id)` để giữ xác thực. Poll theo `afterId`. App không tự gọi AI. |
| SSE | `watchJavaBooking(JavaBookingStream.availability/history/guestTracking, code: ...)`. Event đầu là `connected`, sau đó nạp lại dữ liệu khi có `availability` hoặc `booking-status`. History cần phiên khách, guest tracking dùng mã vãng lai. UI hủy subscription khi rời màn hình và chủ động nối lại khi ngắt. |
| SePay mô phỏng | Dùng backend fixture theo cấu hình bên dưới và có phiên khách. Dùng `checkout(details, sandbox: true)` với `PaymentMethod.sepay`, sau đó `confirmJavaSandboxOrder(code)`. Server chỉ xác nhận đơn của tài khoản với giá đã lưu, không gọi ngân hàng hoặc tạo QR. `sepaySandboxEnabled` để bật UI thử riêng. |
| Đọc dữ liệu nhân viên | `loadStaffData(JavaStaffData resource, {page})` gọi JSON async theo phiên, gồm lịch/yêu cầu Spa, kho, nhập hàng, bán lẻ, đơn online, khách/thú cưng, dịch vụ, review, phiếu giảm, nhóm/tài khoản, cấu hình tiệm, đối soát và dashboard/thông báo. Result theo DAO nguồn, trang thường có `items`/số trang hoặc danh sách. `staffOverview` và các getter đồng bộ vẫn dành cho demo. |
| Ghi dữ liệu nhân viên | `countJavaStock(id, expected: …, count: …, reason: …)` qua JSON có kiểm quyền `products.stock` và tồn trước kiểm kê. `submitJavaStaffAction(JavaStaffAction, fields)` dùng đúng form cũ theo từng route. Java kiểm session, CSRF và RBAC trước khi trả `location` JSON khi form thành công. Dùng `Uri.queryParameters['id']` nếu route trả ID chứng từ. Body là map chuỗi hoặc danh sách chuỗi; đồng nhất tên trường trong JSP tương ứng, như `supplier/product/quantity/unitCost` khi nhập hàng và `item/quantity/method/requestToken` khi bán tại quầy. Tải lại dữ liệu sau khi lưu. |
| Hóa đơn và thanh toán Spa | `loadJavaBookingPaid` hỗ trợ màn cũ chỉ cần cờ đã trả. Dùng `loadJavaSpaBill` và luồng mô phỏng ở đầu contract để đọc số tiền, mã giao dịch/hạn và đối soát. |
| Báo cáo và hộp thư | `loadJavaFinance({from, to})` dùng hai ngày bao gồm cả ngày đầu/cuối, mặc định hôm nay. Cần quyền `finance.view`. `retailReport` chỉ có giá vốn với quyền `finance.cost` và chỉ có lãi gộp khi đủ giá vốn. `loadJavaStaffContacts({status, query})` dùng quyền `customers.view`, trạng thái `NEW/REPLIED/CLOSED`. Xử lý qua `submitJavaStaffAction(JavaStaffAction.contact, fields)` với `id/status/staffNote` và quyền `customers.edit`. |
| Xuất dữ liệu Java | `exportJavaStaff(JavaStaffExport, JavaExportFormat, {filters, selectedIds})` trả bytes từ route Java, với phiên và quyền xuất riêng. UI chọn định dạng được hỗ trợ cho phân hệ, rồi lưu hoặc mở tệp. |

### Handoff Antigravity

- `DinPetScope.watch(context).liveMode` giúp UI chọn nhánh tích hợp. Sản phẩm chi tiết, giỏ, tra mã lịch, đánh giá chữ và workspace nhân viên đã gọi controller theo handoff hiện có. Dùng `Booking.holdExpiresAt` của Java cho đồng hồ.
- Nối các màn hồ sơ, thông báo, chat, upload và SSE với hàm ở bảng trên. Phần UI còn gọi `DinPetFeatureBridge` vẫn là demo. Bật các nút mô phỏng Spa và bán lẻ theo `sepaySandboxEnabled`, và nút chạy RAG thử theo `javaAiFixtureEnabled`.
- Nhà cung cấp mô hình AI, nhớ đăng nhập nhiều phiên, SMTP và giao dịch ngân hàng thật chưa nối Flutter. Trợ lý fixture trả trích đoạn từ dữ liệu thử trong Java. Form legacy giữ quy tắc quyền và trường biểu mẫu. Với form lỗi, Java có thể trả status HTTP kèm HTML. UI hiển thị lỗi qua `AppException`.

### Dữ liệu và kiểm thử

Hai dịch vụ thử lắng nghe trên loopback: MariaDB `13316` với datadir riêng và Tomcat `18088` với `CATALINA_BASE` riêng, triển khai từ source Java đang làm. Tạo schema từ `petcare.sql` nguyên bản, nạp SKU từ `database/retail-demo.sql`, cấp tồn thử và seed `fixture_admin` (Admin), `fixture_care` (Chăm sóc) bằng `PasswordHash.create` và mật khẩu thử lấy từ biến môi trường `DINPET_FIXTURE_PASSWORD`. Không dùng database ở cổng `3306` hoặc Tomcat `8080` để ghi test. Chỉ đặt `PETCARE_MAIL_MODE=local` cùng outbox trong thư mục test; địa chỉ tạo tự động thuộc `example.test`. Test tạo đơn, lịch, phiếu nhập, giao dịch mô phỏng và lưu tài liệu RAG trong schema riêng.

Bật `PETCARE_FLUTTER_SEPAY_SANDBOX=true` cho Spa và bán lẻ, `PETCARE_FLUTTER_AI_FIXTURE=true` cho RAG thử. Cả hai yêu cầu request loopback, `PETCARE_MAIL_MODE=local` và `PETCARE_FLUTTER_FIXTURE_DB_URL` khớp tuyệt đối `PETCARE_DB_URL`. URL JDBC phải là loopback, có tên database và cổng riêng khác `3306`. Fixture AI trả nội dung trích từ kho tài liệu Java cả khi dùng nút chat trên web cũ, không gọi nhà cung cấp mô hình.

```powershell
flutter analyze
flutter test
flutter test --dart-define=DINPET_RUN_JAVA_E2E=true test/java_loopback_e2e_test.dart
```

E2E được bỏ qua mặc định và chỉ gọi `127.0.0.1:18088` khi bật cờ. Dùng phiên `flutter run -d chrome` hiện có để xem UI và hot reload.

Ca `hai biến thể, giữ tồn và giá lưu từ server` chuẩn bị và làm mới hai SKU fixture trên sản phẩm `DP-DGT-250` qua API nhân viên tại Java loopback. Có thể chạy riêng ca này bằng `--plain-name 'hai biến thể, giữ tồn và giá lưu từ server'`. Ca token đọc outbox thử khi thêm `--dart-define=DINPET_FIXTURE_OUTBOX=<đường dẫn thư mục mail test>`. Giữ Tomcat ở chế độ mail cục bộ và dùng recipient `example.test`.

## Tách dữ liệu demo và kiểm thử quản trị

Khi có địa chỉ Java và bật live, ứng dụng khởi tạo `AppController.live` trực tiếp. Khi chạy demo hoặc chỉ có API công khai, `main` nạp `assets/demo/catalog.json` trước khi tạo kho khách hàng. Từng kho có tồn kho và biến thể riêng. Test Flutter nạp cùng fixture từ `test/flutter_test_config.dart`.

Các thao tác quản trị mô phỏng nằm ở `test/fakes/`. Test quy trình dùng `StaffStoreFake`, `StaffAuthFake` và `StaffChatFake` để dùng chung trạng thái với nghiệp vụ khách hàng. Không import test từ `lib/`. Các API Java cho nhân viên tách biệt với các fake này.
