import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../data/java_public_api.dart';
import '../data/java_dinpet_api.dart';
import '../data/mock_auth.dart';
import '../data/mock_chat.dart';
import '../data/mock_dinpet_repository.dart';
import '../domain/access.dart';
import '../domain/chat.dart';
import '../domain/models.dart';
import '../domain/repositories.dart';

class AppController extends ChangeNotifier {
  AppController({
    required AuthRepository auth,
    required StoreRepository store,
    this._java,
    ChatRepository? chat,
  }) : _demoAuth = auth,
       _demoStore = store,
       _demoChat = chat ?? MockChatRepository() {
    _live?.onUnauthorized = _handleJavaUnauthorized;
  }

  AppController.live(JavaDinPetApi java)
    : _java = java,
      _demoAuth = null,
      _demoStore = null,
      _demoChat = null {
    java.onUnauthorized = _handleJavaUnauthorized;
  }

  factory AppController.mock({JavaPublicApi? java}) {
    if (java is JavaDinPetApi) return AppController.live(java);
    final auth = MockAuthRepository();
    final repository = MockDinPetRepository();
    return AppController(auth: auth, store: repository, java: java);
  }

  final AuthRepository? _demoAuth;
  AuthRepository get _auth => _demoAuth!;
  final StoreRepository? _demoStore;
  StoreRepository get _store => _demoStore!;
  final JavaPublicApi? _java;
  JavaDinPetApi? get _live => _java is JavaDinPetApi ? _java : null;
  bool get liveMode => _live != null;
  AppException? javaSessionError;
  bool _disposed = false;
  Future<void>? _sessionRestoreInFlight;
  final ChatRepository? _demoChat;
  ChatRepository get _chat => _demoChat!;
  String? _chatToken;
  String? _customerId, _employeeId;
  Account? _active(String? id) {
    final account = id == null ? null : _auth.current(id);
    return account?.active == true && account?.approved == true
        ? account
        : null;
  }

  Account? get customer =>
      liveMode ? _live?.currentSession?.customer : _active(_customerId);
  Account? get employee =>
      liveMode ? _live?.currentSession?.staff : _active(_employeeId);
  Access get access => Access(
    employee,
    liveMode ? _live?.currentSession?.group : _auth.group(employee?.groupId),
  );
  bool authBusy = false;
  bool checkoutBusy = false;
  bool _sessionReady = false;
  bool get sessionReady => !liveMode || _sessionReady;
  int _activeOrderCount = 0;
  int get activeOrderCount => _activeOrderCount;
  int _unreadNotificationCount = 0;
  int get unreadNotificationCount => _unreadNotificationCount;
  bool get hasJavaApi => _java != null;
  Uri? get javaBaseUrl => _java?.baseUrl;

  static bool isTrackableOrderStatus(OrderStatus status) =>
      status != OrderStatus.completed && status != OrderStatus.cancelled;

  void _syncActiveOrderCount(List<Order> orders) {
    final next = orders.where((o) => isTrackableOrderStatus(o.status)).length;
    if (next != _activeOrderCount) {
      _activeOrderCount = next;
      if (!_disposed) notifyListeners();
    }
  }

  void setUnreadNotificationCount(int count) {
    final next = count < 0 ? 0 : count;
    if (next != _unreadNotificationCount) {
      _unreadNotificationCount = next;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> refreshUnreadNotifications() async {
    final current = customer;
    if (current == null) {
      setUnreadNotificationCount(0);
      return;
    }
    if (_live == null) return;
    try {
      final data = await _live!.customerNotifications();
      if (customer?.id != current.id) return;
      final raw = data['unreadCount'];
      final count = raw is int
          ? raw
          : int.tryParse(raw?.toString() ?? '') ??
              ((data['items'] as List?)
                      ?.where((e) => e is Map && e['read'] != true)
                      .length ??
                  0);
      setUnreadNotificationCount(count);
    } catch (_) {
      // Giữ nguyên số hiện tại khi lỗi mạng nền; trang Thông báo sẽ hiện lỗi thật.
    }
  }

  Future<void> refreshActiveOrderCount() async {
    final current = customer;
    if (current == null) {
      if (_activeOrderCount != 0) {
        _activeOrderCount = 0;
        if (!_disposed) notifyListeners();
      }
      return;
    }
    try {
      final orders = _live != null
          ? await _live!.orders()
          : await _store.orders(current.id);
      if (customer?.id == current.id) {
        _syncActiveOrderCount(orders);
      }
    } catch (_) {
      // Giữ nguyên số hiện tại khi lỗi mạng nền; màn Đơn hàng vẫn hiện lỗi thật.
    }
  }

  void _handleJavaUnauthorized() {
    if (_disposed || !liveMode) return;
    restoreJavaSession();
  }

  Future<void> restoreJavaSession() {
    final existing = _sessionRestoreInFlight;
    if (existing != null) return existing;
    final task = () async {
      try {
        await _live?.session();
        javaSessionError = null;
        if (customer == null) {
          _activeOrderCount = 0;
          _unreadNotificationCount = 0;
        }
      } on AppException catch (error) {
        javaSessionError = error;
      } finally {
        _sessionReady = true;
        _sessionRestoreInFlight = null;
      }
      if (!_disposed) notifyListeners();
      if (customer != null && !_disposed) {
        await Future.wait([
          refreshActiveOrderCount(),
          refreshUnreadNotifications(),
        ]);
      }
    }();
    _sessionRestoreInFlight = task;
    return task;
  }

  JavaDinPetApi get _requireLive =>
      _live ?? (throw const AppException('Tính năng này cần phiên Java.'));

  void _requireMock() {
    if (liveMode) {
      throw const AppException('Thao tác này chưa được nối với Java.');
    }
  }

  Future<JavaObject?> loadJavaProductDetails(String id) =>
      _requireLive.productDetails(id);
  Future<List<Product>> loadJavaVariants(String id) =>
      _requireLive.variants(id);
  Future<List<Product>> loadVariants(String id) =>
      _live?.variants(id) ?? _store.variants(id);

  Future<void> addVariantToCart(
    String productId,
    String variantId, {
    int quantity = 1,
  }) async {
    for (final variant in await loadVariants(productId)) {
      if (variant.variantId == variantId) {
        addToCart(variant, quantity: quantity);
        return;
      }
    }
    throw const AppException('Biến thể sản phẩm không còn khả dụng.');
  }

  Future<JavaObject?> loadJavaOrderDetails(String code) =>
      _requireLive.orderDetail(code);
  Future<JavaObject?> loadMyJavaReview(String id) => _requireLive.myReview(id);
  Future<JavaObject> loadJavaReviewEligibility(String productId) =>
      _requireLive.reviewEligibility(productId);
  Future<JavaObject?> loadJavaBookingDetail(String id) =>
      _requireLive.bookingDetail(id);
  Future<List<BusinessRecord>> loadJavaCustomerPets() =>
      _requireLive.customerPets();
  Future<JavaObject> saveJavaCustomerPet({
    String? id,
    required String name,
    required String species,
    String breed = '',
    String weightKg = '',
    String notes = '',
  }) => _requireLive.saveCustomerPet(
    id: id,
    name: name,
    species: species,
    breed: breed,
    weightKg: weightKg,
    notes: notes,
  );
  Future<void> deleteJavaCustomerPet(String id) =>
      _requireLive.deleteCustomerPet(id);
  Future<JavaObject> loadJavaPetBookings(String id, {int page = 1}) =>
      _requireLive.petBookings(id, page: page);
  Future<List<JavaObject>> loadJavaAddresses() => _requireLive.addresses();
  Future<List<String>> loadJavaWishlist() => _requireLive.wishlist();
  Future<List<String>> addJavaWishlist(String productId) =>
      _requireLive.mutateWishlist('add', productId);
  Future<List<String>> removeJavaWishlist(String productId) =>
      _requireLive.mutateWishlist('remove', productId);
  Future<List<JavaObject>> createJavaAddress({
    required String recipientName,
    required String phone,
    required String province,
    required String ward,
    required String streetAddress,
    bool isDefault = false,
  }) => _requireLive.mutateAddress(
    action: 'create',
    recipientName: recipientName,
    phone: phone,
    province: province,
    ward: ward,
    streetAddress: streetAddress,
    isDefault: isDefault,
  );
  Future<List<JavaObject>> updateJavaAddress({
    required String id,
    required String recipientName,
    required String phone,
    required String province,
    required String ward,
    required String streetAddress,
    bool? isDefault,
  }) => _requireLive.mutateAddress(
    action: 'update',
    id: id,
    recipientName: recipientName,
    phone: phone,
    province: province,
    ward: ward,
    streetAddress: streetAddress,
    isDefault: isDefault,
  );
  Future<List<JavaObject>> setDefaultJavaAddress(String id) =>
      _requireLive.mutateAddress(action: 'setDefault', id: id);
  Future<List<JavaObject>> deleteJavaAddress(String id) =>
      _requireLive.mutateAddress(action: 'delete', id: id);
  Future<JavaObject> submitJavaReview(
    String id,
    int rating,
    String title,
    String comment, {
    List<JavaImage> images = const [],
    Set<String>? keepImageIds,
  }) => _requireLive.submitReview(
    id,
    rating,
    title,
    comment,
    images: images,
    keepImageIds: keepImageIds,
  );
  String? get javaAvatarUrl => _live?.avatarUrl;
  bool get sepaySandboxEnabled => _live?.currentSession?.sepaySandbox == true;
  bool get demoPaymentEnabled => _live?.currentSession?.demoPayment == true;
  bool get javaAiFixtureEnabled => _live?.currentSession?.aiFixture == true;
  Future<JavaObject> processJavaChatAi() => _requireLive.processChatAi();
  Future<JavaObject> processJavaLiveChatAi() =>
      _requireLive.processLiveChatAi();
  Future<List<JavaObject>> loadJavaRagDocuments() =>
      _requireLive.ragDocuments();
  Future<JavaObject> loadJavaAiConfiguration() =>
      _requireLive.aiConfiguration();
  Future<void> saveJavaRagDocument({
    String? id,
    required String title,
    String category = 'POLICY',
    String keywords = '',
    String content = '',
    bool active = true,
    JavaUpload? file,
  }) => _requireLive.saveRagDocument(
    id: id,
    title: title,
    category: category,
    keywords: keywords,
    content: content,
    active: active,
    file: file,
  );
  Future<void> deleteJavaRagDocument(String id) =>
      _requireLive.deleteRagDocument(id);
  Future<JavaSpaBill> loadJavaSpaBill({String? requestId, String? code}) =>
      _requireLive.spaBill(requestId: requestId, code: code);
  Future<JavaSpaBill> startJavaSpaSandbox({String? requestId, String? code}) =>
      _requireLive.startSpaSandbox(requestId: requestId, code: code);
  Future<JavaSpaBill> confirmJavaSpaSandbox(
    String reference, {
    String? requestId,
    String? code,
  }) => _requireLive.confirmSpaSandbox(
    reference,
    requestId: requestId,
    code: code,
  );
  Future<void> recordJavaSpaSandboxRefund(
    String reference,
    String refundReference,
  ) => _requireLive.recordSpaSandboxRefund(reference, refundReference);
  Future<JavaObject> loadJavaFinance({DateTime? from, DateTime? to}) =>
      _requireLive.staffFinance(from: from, to: to);
  Future<List<JavaObject>> loadJavaStaffContacts({
    String status = '',
    String query = '',
  }) => _requireLive.staffContacts(status: status, query: query);
  Future<String> uploadJavaAvatar(JavaImage image) =>
      _withAuth(() => _requireLive.uploadAvatar(image));
  Future<void> removeJavaAvatar() =>
      _withAuth(() => _requireLive.removeAvatar());
  String get javaCustomerAddress =>
      _live?.currentSession?.customerAddress ?? '';
  String get javaCustomerBirthDate =>
      _live?.currentSession?.customerBirthDate ?? '';
  String get javaCustomerGender => _live?.currentSession?.customerGender ?? '';
  Future<Account> saveJavaCustomerProfile(
    String name,
    String phone,
    String address, {
    String? birthDate,
    String? gender,
  }) => _withAuth(
    () => _requireLive.saveCustomerProfile(
      name,
      phone,
      address,
      birthDate: birthDate,
      gender: gender,
    ),
  );
  Future<JavaObject> loadJavaPreferences() =>
      _requireLive.customerPreferences();
  Future<JavaObject> saveJavaPreferences({
    required bool bookingEmail,
    required bool orderEmail,
    required String theme,
    bool? notifyPromotions,
  }) => _requireLive.saveCustomerPreferences(
    bookingEmail: bookingEmail,
    orderEmail: orderEmail,
    theme: theme,
    notifyPromotions: notifyPromotions,
  );
  Future<JavaObject> loadJavaNotifications() =>
      _requireLive.customerNotifications();
  Future<int> markJavaNotificationsRead({String? id}) async {
    final count = await _requireLive.markNotificationsRead(id: id);
    setUnreadNotificationCount(count);
    return count;
  }
  Future<void> signOutOtherJavaDevices() =>
      _withAuth(() => _requireLive.signOutOtherDevices());
  Future<void> deactivateJavaCustomer(String password) => _withAuth(() async {
    await _requireLive.deactivateCustomer(password);
    _cart.clear();
  });
  Future<Uri> uploadJavaProductImage(
    String id,
    JavaImage image, {
    String? variantId,
    bool primary = false,
  }) => _requireLive.uploadProductImage(
    id,
    image,
    variantId: variantId,
    primary: primary,
  );
  String javaReviewImageUrl(String id) => _requireLive.reviewImageUrl(id);
  String javaChatImageUrl(String id) => _requireLive.chatImageUrl(id);
  Future<Uint8List> loadJavaChatImage(String id) => _requireLive.chatImage(id);
  Future<Uint8List> loadJavaReviewImage(String id) =>
      _requireLive.reviewImage(id);
  Future<JavaObject> loadJavaChat({int afterId = 0}) =>
      _requireLive.chatState(afterId: afterId);
  Future<JavaObject> sendJavaChat(
    String message, {
    String? replyToId,
    List<JavaImage> images = const [],
  }) => _requireLive.sendChatMessage(
    message,
    replyToId: replyToId,
    images: images,
  );
  Future<JavaObject> changeJavaChatMode(ChatMode mode) =>
      _requireLive.changePublicChatMode(mode);
  Future<JavaObject> loadJavaStaffChats() => _requireLive.staffChatSessions();
  Future<JavaObject> loadJavaStaffChat(String id, {int afterId = 0}) =>
      _requireLive.staffChatMessages(id, afterId: afterId);
  Future<JavaObject> sendJavaChatTyping({String? staffThreadId}) =>
      _requireLive.chatTyping(staffThreadId: staffThreadId);
  Future<JavaObject> toggleJavaChatReaction(
    String messageId,
    String emoji, {
    String? staffThreadId,
  }) =>
      _requireLive.chatReaction(messageId, emoji, staffThreadId: staffThreadId);
  Future<JavaObject> endJavaStaffChat(String id, {required bool close}) =>
      _requireLive.endStaffChat(id, close: close);
  Future<JavaObject> replyJavaStaffChat(
    String id,
    String message, {
    String? replyToId,
    List<JavaImage> images = const [],
  }) => _requireLive.replyStaffChat(
    id,
    message,
    replyToId: replyToId,
    images: images,
  );
  Stream<String> watchJavaBooking(JavaBookingStream channel, {String? code}) =>
      _requireLive.bookingEvents(channel, code: code);
  Future<JavaObject> confirmJavaSandboxOrder(String code) =>
      _requireLive.confirmSandboxOrder(code);
  Future<JavaObject> confirmJavaDemoPayment(String code) async {
    final res = await _requireLive.confirmDemoPayment(code);
    await refreshActiveOrderCount();
    return res;
  }

  Future<JavaObject> failJavaDemoPayment(String code) =>
      _requireLive.failDemoPayment(code);
  Future<Object?> loadStaffData(JavaStaffData resource, {int page = 1}) =>
      _requireLive.staffData(resource, page: page);
  Future<bool> loadJavaBookingPaid({String? code, String? requestId}) =>
      _requireLive.bookingPaid(code: code, requestId: requestId);
  Future<Uint8List> exportJavaStaff(
    JavaStaffExport report,
    JavaExportFormat format, {
    Map<String, String> filters = const {},
    Set<String>? selectedIds,
  }) => _requireLive.exportStaff(
    report,
    format,
    filters: filters,
    selectedIds: selectedIds,
  );
  Future<Uri> submitJavaStaffAction(
    JavaStaffAction action,
    Map<String, dynamic> fields,
  ) => _requireLive.submitStaffAction(action, fields);
  Future<bool> countJavaStock(
    String id, {
    required int expected,
    required int count,
    required String reason,
  }) => _requireLive.countStock(
    id,
    expected: expected,
    count: count,
    reason: reason,
  );
  Future<void> cancelJavaOrder(String code) async {
    await _requireLive.cancelOrder(code);
    await refreshActiveOrderCount();
  }

  Future<Booking> cancelJavaBooking(String id) =>
      _requireLive.cancelBooking(id);
  Future<void> registerJavaStaff({
    required String name,
    required String username,
    required String email,
    required String password,
  }) => _withAuth(
    () => _requireLive.registerStaff(name, username, email, password),
  );

  final _cart = <String, CartLine>{};
  List<CartLine> get cart => List.unmodifiable(_cart.values);
  int get cartCount => cart.fold(0, (sum, line) => sum + line.quantity);
  int get cartTotal => cart.fold(0, (sum, line) => sum + line.total);

  Account _requireCustomer() =>
      customer ??
      (throw const AppException('Bạn cần đăng nhập tài khoản khách hàng.'));
  Account _requireEmployee() =>
      employee ??
      (throw const AppException('Bạn cần đăng nhập tài khoản nhân viên.'));

  Future<T> _withAuth<T>(Future<T> Function() operation) async {
    if (authBusy) throw const AppException('Đang xử lý tài khoản.');
    authBusy = true;
    notifyListeners();
    try {
      return await operation();
    } finally {
      authBusy = false;
      notifyListeners();
    }
  }

  Future<Account> signIn({
    required String email,
    required String password,
    bool staff = false,
  }) => _withAuth(() async {
    final java = _live;
    if (java != null) {
      final account = await java.signIn(email, password, staff: staff);
      if (!staff) {
        _activeOrderCount = 0;
        await refreshActiveOrderCount();
      }
      return account;
    }
    final account = await _auth.signIn(email, password, staff: staff);
    if (staff) {
      _employeeId = account.id;
    } else {
      _customerId = account.id;
      _activeOrderCount = 0;
      await refreshActiveOrderCount();
    }
    return account;
  });

  Future<Account> register({
    required String name,
    required String email,
    required String password,
    bool staff = false,
    String? username,
  }) => _withAuth(() async {
    final java = _live;
    if (java != null && !staff) {
      return java.registerCustomer(name, email, password);
    }
    _requireMock();
    final account = await _auth.register(
      name,
      email,
      password,
      staff: staff,
      username: username,
    );
    if (!staff) _customerId = account.id;
    return account;
  });

  Future<void> requestAuthLink(
    String email,
    AuthLinkPurpose purpose, {
    bool staff = false,
  }) => _withAuth(
    () =>
        _live?.requestAuthLink(email, purpose, staff: staff) ??
        _auth.requestAuthLink(email, purpose, staff: staff),
  );

  Future<void> redeemAuthLink(
    String token,
    AuthLinkPurpose purpose, {
    String? password,
    bool staff = false,
  }) => _withAuth(
    () =>
        _live?.redeemAuthLink(
          token,
          purpose,
          password: password,
          staff: staff,
        ) ??
        _auth.redeemAuthLink(token, purpose, password: password),
  );

  Future<void> signOut({bool staff = false}) => _withAuth(() async {
    final java = _live;
    final account = staff ? employee : customer;
    if (java != null) {
      await java.signOut(staff: staff);
    } else if (account != null) {
      await _auth.signOut(account);
    }
    if (staff) {
      _employeeId = null;
    } else {
      _customerId = null;
      _activeOrderCount = 0;
      _cart.clear();
      _chatToken = null;
    }
  });

  Future<Account> changePassword(
    String current,
    String password, {
    bool staff = false,
  }) => _withAuth(
    () =>
        _live?.changePassword(current, password, staff: staff) ??
        _auth.changePassword(
          staff ? _requireEmployee() : _requireCustomer(),
          current,
          password,
        ),
  );

  Future<Account> updateName(String name, {bool staff = false}) => _withAuth(
    () =>
        _live?.updateName(name, staff: staff) ??
        _auth.updateName(staff ? _requireEmployee() : _requireCustomer(), name),
  );

  T _change<T>(T Function() operation) {
    _requireMock();
    final result = operation();
    notifyListeners();
    return result;
  }

  Future<List<Product>> loadProducts({String query = '', String? categoryId}) =>
      _live?.products(query: query, categoryId: categoryId) ??
      _store.products(query: query, categoryId: categoryId);
  Future<List<ProductCategory>> loadCategories() =>
      _live?.categories() ?? _store.categories();
  Future<Product?> loadProduct(String id) =>
      _live?.product(id) ?? _store.product(id);

  void addToCart(Product product, {int quantity = 1}) {
    if (quantity < 1) throw const AppException('Số lượng phải lớn hơn 0.');
    _setCart(product, (_cart[product.cartKey]?.quantity ?? 0) + quantity);
  }

  void setCartQuantity(String lineKey, int quantity) {
    final line = _cart[lineKey];
    if (line != null) _setCart(line.product, quantity);
  }

  void removeFromCart(String lineKey) => setCartQuantity(lineKey, 0);

  void removeCartLines(Iterable<String> lineKeys) {
    if (checkoutBusy) throw const AppException('Đang xử lý đơn hàng.');
    var changed = false;
    for (final key in lineKeys) {
      if (_cart.remove(key) != null) changed = true;
    }
    if (changed) notifyListeners();
  }

  void _setCart(Product product, int quantity) {
    if (checkoutBusy) throw const AppException('Đang xử lý đơn hàng.');
    if (quantity < 0 ||
        quantity > product.stock ||
        quantity > 0 && (!product.enabled || product.archived)) {
      throw const AppException('Số lượng hoặc tồn kho không hợp lệ.');
    }
    if (quantity == 0) {
      _cart.remove(product.cartKey);
    } else {
      final sharedStock = product.variantId == null
          ? product.stock
          : product.parentStock;
      final otherQuantity = _cart.values
          .where(
            (line) =>
                line.productId == product.id && line.key != product.cartKey,
          )
          .fold(0, (sum, line) => sum + line.quantity);
      final current = _cart[product.cartKey]?.quantity ?? 0;
      if (quantity > current &&
          sharedStock != null &&
          quantity + otherQuantity > sharedStock) {
        throw const AppException(
          'Tổng số lượng các biến thể vượt tồn sản phẩm.',
        );
      }
      _cart[product.cartKey] = CartLine(product, quantity);
    }
    notifyListeners();
  }

  Future<Order> checkout(
    CheckoutDetails details, {
    bool sandbox = false,
    Iterable<String>? lineKeys,
  }) async {
    if (checkoutBusy) throw const AppException('Đang xử lý đơn hàng.');
    if (sandbox && !liveMode) {
      throw const AppException('Mô phỏng này cần backend test.');
    }
    final keySet = lineKeys?.toSet();
    final lines = keySet == null
        ? cart
        : cart
              .where((line) => keySet.contains(line.key))
              .toList(growable: false);
    if (lines.isEmpty) {
      throw const AppException('Vui lòng chọn ít nhất 1 sản phẩm để đặt đơn.');
    }
    checkoutBusy = true;
    final checkedKeys = lines.map((line) => line.key).toList(growable: false);
    final customerId = customer?.id;
    notifyListeners();
    try {
      final order =
          await (_live?.checkout(details, lines, sandbox: sandbox) ??
              _store.checkout(details, lines, customerId));
      if (customer?.id == customerId) {
        if (keySet == null) {
          _cart.clear();
        } else {
          for (final key in checkedKeys) {
            _cart.remove(key);
          }
        }
      }
      if (customerId != null) {
        await refreshActiveOrderCount();
      }
      return order;
    } finally {
      checkoutBusy = false;
      notifyListeners();
    }
  }

  Future<List<Order>> loadOrders() async {
    final java = _live;
    final List<Order> orders;
    if (java != null) {
      if (customer == null) {
        await restoreJavaSession();
      }
      _requireCustomer();
      orders = await java.orders();
    } else {
      orders = await _store.orders(_requireCustomer().id);
    }
    _syncActiveOrderCount(orders);
    return orders;
  }

  void simulateOnlinePayment(String code) =>
      _change(() => _store.simulateOnlinePayment(code));
  Future<OrderTracking?> lookupOrder({
    required String code,
    required String phone,
  }) async {
    if (code.trim().isEmpty || !validPhone(phone)) {
      throw const AppException('Nhập mã đơn và số điện thoại hợp lệ.');
    }
    if (_java != null &&
        (liveMode || !code.trim().toUpperCase().startsWith('MOCK-'))) {
      return _java.lookupOrder(code, phone);
    }
    return _store.lookupOrder(code, phone);
  }

  Future<List<CareService>> loadServices() =>
      _live?.services() ?? _store.services();
  Future<List<BookingSlot>> loadSlots({
    required DateTime date,
    String? serviceId,
    Set<String>? serviceIds,
  }) {
    final ids = serviceIds ?? {?serviceId};
    return _live?.slots(date, ids) ?? _store.slots(date, ids);
  }

  Future<List<BookingSlot>> loadJavaSlots({
    required DateTime date,
    required Set<String> serviceIds,
  }) async =>
      (_java ?? (throw const AppException('Chưa cấu hình máy chủ Java.')))
          .slots(date, serviceIds);
  Future<Booking> book(BookingRequest request) async {
    final booking =
        await (_live?.book(request) ?? _store.book(request, customer?.id));
    notifyListeners();
    return booking;
  }

  Future<List<Booking>> loadBookings() async =>
      _live?.bookings() ?? _store.bookings(_requireCustomer().id);
  Future<Booking?> lookupBooking(String code) =>
      _live?.lookupBooking(code) ?? _store.lookupBooking(code);
  Future<int> previewCoupon(String code) =>
      _live?.previewCoupon(code, cartTotal) ??
      _store.previewCoupon(code, cartTotal);
  Future<String> sendContact(ContactMessage message) async {
    final java = _live;
    if (java != null) return java.sendContact(message);
    await _store.sendContact(message);
    notifyListeners();
    return 'Đã lưu lời nhắn trong dữ liệu thử.';
  }

  ChatThread? get customerChat {
    final token = _chatToken;
    return token == null ? null : _chat.readCustomerThread(token);
  }

  ChatThread _newOrExistingChat(ChatThread Function(String token) operation) {
    _requireMock();
    final existing = customerChat;
    if (existing == null || existing.mode == ChatMode.closed) {
      _chatToken = _chat.startCustomerThread();
    }
    return _change(() => operation(_chatToken!));
  }

  ChatThread sendChat(String body, {String? replyTo}) => _newOrExistingChat(
    (token) => _chat.sendCustomerMessage(token, body, replyTo: replyTo),
  );

  ChatThread changeChatMode(ChatMode mode) =>
      _newOrExistingChat((token) => _chat.changeCustomerMode(token, mode));

  @override
  void dispose() {
    _disposed = true;
    _live?.onUnauthorized = null;
    _java?.close();
    super.dispose();
  }
}

class DinPetScope extends InheritedNotifier<AppController> {
  const DinPetScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);
  static AppController watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DinPetScope>()!.notifier!;
  static AppController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DinPetScope>()!.notifier!;
}
