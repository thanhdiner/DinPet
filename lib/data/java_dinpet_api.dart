import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart' show XFile;

import '../domain/access.dart';
import '../domain/chat.dart';
import '../domain/models.dart';
import 'java_credentials.dart';
import 'java_public_api.dart';

part 'java_customer_flows.dart';
part 'java_fixture_flows.dart';

typedef JavaObject = Map<String, dynamic>;

class JavaUpload {
  const JavaUpload(this.bytes, this.filename);
  final Uint8List bytes;
  final String filename;
}

class JavaImage extends JavaUpload {
  const JavaImage(super.bytes, super.filename);

  static const maxBytes = 2 * 1024 * 1024;
  static const maxReviewImages = 5;
  static const _pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];

  static Future<JavaImage> fromPicker(XFile file) async {
    if (await file.length() > maxBytes) {
      throw const AppException('Ảnh phải nhỏ hơn hoặc bằng 2 MB.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > maxBytes) {
      throw const AppException('Ảnh phải nhỏ hơn hoặc bằng 2 MB.');
    }
    final isJpeg =
        bytes.length >= 3 &&
        bytes[0] == 255 &&
        bytes[1] == 216 &&
        bytes[2] == 255;
    final isPng =
        bytes.length >= _pngSignature.length &&
        _pngSignature.indexed.every((entry) => bytes[entry.$1] == entry.$2);
    if (!isJpeg && !isPng) {
      throw const AppException('Hãy chọn ảnh JPG hoặc PNG hợp lệ.');
    }
    return JavaImage(bytes, file.name);
  }
}

enum JavaBookingStream { availability, history, guestTracking }

enum JavaStaffExport {
  products('products'),
  inventory('products/inventory'),
  purchases('purchases'),
  suppliers('purchases/suppliers'),
  sales('sales'),
  appointments('appointments'),
  prepayments('appointments/prepayments'),
  services('services'),
  customers('customers'),
  pets('pets'),
  finance('finance');

  const JavaStaffExport(this.path);
  final String path;
}

enum JavaExportFormat {
  csv('text/csv'),
  pdf('application/pdf'),
  xlsx('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');

  const JavaExportFormat(this.mime);
  final String mime;
}

enum JavaStaffData {
  appointments('appointments'),
  bookingRequests('booking-requests'),
  careWorkers('care-workers'),
  careTeam('care-team'),
  customers('customers'),
  pets('pets'),
  services('services'),
  products('products'),
  inventory('inventory'),
  purchases('purchases'),
  suppliers('suppliers'),
  sales('sales'),
  onlineOrders('online-orders'),
  finance('finance'),
  coupons('coupons'),
  staffAccounts('staff-accounts'),
  customerAccounts('customer-accounts'),
  groups('groups'),
  shopSettings('settings'),
  dashboard('dashboard'),
  notifications('notifications'),
  prepayments('prepayments'),
  reviews('reviews');

  const JavaStaffData(this.path);
  final String path;
}

enum JavaStaffAction {
  bookingRequest('booking-requests'),
  appointment('appointments'),
  reconcilePrepayment('appointments/prepayments'),
  shopSettings('settings'),
  customer('customers'),
  deleteCustomer('customers/delete'),
  createPet('pets/new'),
  updatePet('pets/edit'),
  deletePet('pets/delete'),
  createService('services/new'),
  updateService('services/edit'),
  deleteService('services/delete'),
  createProduct('products/new'),
  updateProduct('products/edit'),
  bulkProducts('products/bulk'),
  archiveProduct('products/archive'),
  openingCost('products/cost'),
  productGroup('products/groups'),
  productVariant('products/variants'),
  productMedia('products/media'),
  supplier('purchases/suppliers'),
  receipt('purchases'),
  confirmReceipt('purchases/confirm'),
  counterSale('sales/new'),
  cancelCounterSale('sales/cancel'),
  returnCounterSale('sales/return'),
  onlineOrder('online-orders'),
  coupon('coupons'),
  review('reviews'),
  contact('contacts'),
  staffAccount('accounts'),
  role('roles'),
  customerAccount('customer-accounts');

  const JavaStaffAction(this.path);
  final String path;
}

class JavaSession {
  const JavaSession(
    this.customer,
    this.staff,
    this.group,
    this.customerCsrf,
    this.staffCsrf,
    this.customerAddress,
    this.avatarVersion,
    this.sepaySandbox,
    this.aiFixture, {
    this.customerBirthDate = '',
    this.customerGender = '',
    this.demoPayment = false,
  });
  final Account? customer, staff;
  final StaffGroup? group;
  final String customerCsrf, staffCsrf;
  final String customerAddress;
  final int avatarVersion;
  final bool sepaySandbox;
  final bool aiFixture;
  final String customerBirthDate;
  final String customerGender;
  final bool demoPayment;
}

class JavaDinPetApi extends JavaPublicApi {
  factory JavaDinPetApi(Uri baseUrl, {http.Client? client}) =>
      JavaDinPetApi._(baseUrl, client ?? createJavaClient(), client == null);
  JavaDinPetApi._(super.baseUrl, this._transport, this._ownsTransport)
    : super(client: _transport);

  final http.Client _transport;
  final bool _ownsTransport;
  JavaSession? _session;
  JavaSession? get currentSession => _session;
  void Function()? onUnauthorized;
  final _random = Random.secure();

  Uri _uri(String path, [Map<String, dynamic>? query]) => baseUrl.replace(
    path: '${baseUrl.path.replaceFirst(RegExp(r'/+$'), '')}/$path',
    queryParameters: query,
  );

  Future<http.Response> _send(
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? fields,
    bool missing = false,
    bool json = true,
  }) async {
    final request = http.Request(
      fields == null ? 'GET' : 'POST',
      _uri(path, query),
    );
    if (json) request.headers['Accept'] = 'application/json';
    if (fields != null) {
      request.headers['Content-Type'] = 'application/x-www-form-urlencoded';
      request.body = Uri(queryParameters: fields).query;
    }
    return _sendRequest(request, missing: missing);
  }

  Future<http.Response> _sendRequest(
    http.BaseRequest request, {
    bool missing = false,
  }) async {
    try {
      final response = await _transport
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 15));
      final status = response.statusCode;
      if (status == 404 && missing) return response;
      if (status >= 200 && status < 300) return response;
      if (status == 401 && !_isAuthMutationPath(request.url.path)) {
        onUnauthorized?.call();
      }
      final body = _decode(response, optional: true);
      if (body is JavaObject) {
        final message = body['error'] ?? body['message'];
        if (message is String && message.isNotEmpty) {
          throw AppException(message);
        }
      }
      throw AppException(switch (status) {
        400 => 'Dữ liệu gửi tới DinPet không hợp lệ.',
        401 => 'Thông tin đăng nhập không đúng hoặc phiên đã hết hạn.',
        403 => 'Bạn không có quyền thực hiện hoặc phiên biểu mẫu đã hết hạn.',
        409 => 'Dữ liệu đã thay đổi. Vui lòng kiểm tra và thử lại.',
        429 => 'Bạn đã thử quá nhiều lần. Vui lòng đợi rồi thử lại.',
        _ => 'Máy chủ DinPet chưa xử lý được yêu cầu (HTTP $status).',
      });
    } on TimeoutException {
      throw const AppException('Kết nối DinPet quá thời gian chờ.');
    } on http.ClientException {
      throw const AppException(
        'Không kết nối được DinPet. Kiểm tra máy chủ và origin của ứng dụng.',
      );
    }
  }

  bool _isAuthMutationPath(String path) =>
      path.endsWith('/api/flutter/session') ||
      path.endsWith('/tai-khoan/dang-nhap') ||
      path.endsWith('/tai-khoan/dang-ky') ||
      path.endsWith('/admin/login');

  Future<http.Response> _multipart(
    String path,
    Map<String, String> fields,
    List<JavaUpload> files,
    String fileField, {
    Map<String, List<String>> repeated = const {},
  }) {
    final request = http.MultipartRequest('POST', _uri(path))
      ..fields.addAll(fields);
    for (final item in repeated.entries) {
      request.files.addAll(
        item.value.map(
          (value) => http.MultipartFile.fromString(item.key, value),
        ),
      );
    }
    for (final file in files) {
      request.files.add(
        http.MultipartFile.fromBytes(
          fileField,
          file.bytes,
          filename: file.filename,
        ),
      );
    }
    return _sendRequest(request);
  }

  Object? _decode(http.Response response, {bool optional = false}) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      if (optional) return null;
      throw const AppException('DinPet trả về dữ liệu không đúng định dạng.');
    }
  }

  Future<Object?> _read(
    String resource, {
    Map<String, dynamic>? query,
    bool missing = false,
  }) async {
    final response = await _send(
      'api/flutter/$resource',
      query: query,
      missing: missing,
    );
    return response.statusCode == 404 && missing ? null : _decode(response);
  }

  JavaObject _object(Object? value) {
    if (value is JavaObject) return value;
    throw const AppException('Dữ liệu DinPet không đúng định dạng.');
  }

  List<JavaObject> _list(Object? value) {
    if (value is List) return value.map(_object).toList(growable: false);
    throw const AppException('Danh sách DinPet không đúng định dạng.');
  }

  String _text(JavaObject data, String key) => data[key]?.toString() ?? '';
  int _money(JavaObject data, String key) => (data[key] as num?)?.round() ?? 0;
  int _count(JavaObject data, String key) => (data[key] as num?)?.toInt() ?? 0;
  DateTime? _date(JavaObject data, String key) =>
      DateTime.tryParse(_text(data, key));

  String? _image(Object? value) {
    if (value is! String || value.isEmpty) return null;
    final uri = baseUrl.resolve(value);
    return uri.origin == baseUrl.origin ? uri.toString() : null;
  }

  Future<JavaSession> session() async {
    final data = _object(await _read('session'));
    Account? account(Object? raw, {bool staff = false}) {
      if (raw == null) return null;
      final item = _object(raw);
      return Account(
        id: _text(item, 'id'),
        name: _text(item, 'name'),
        email: _text(item, 'email'),
        phone: _text(item, 'phone'),
        username: staff ? _text(item, 'username') : null,
        verified: item['verified'] == true,
        mustChangePassword: item['mustChangePassword'] == true,
        role: staff
            ? switch (item['role']) {
                'ADMIN' => AccountRole.admin,
                'SUPERADMIN' => AccountRole.superAdmin,
                _ => AccountRole.staff,
              }
            : AccountRole.customer,
      );
    }

    final staff = account(data['staff'], staff: true);
    final rawAccess = data['staffAccess'];
    final access = rawAccess == null ? null : _object(rawAccess);
    final group = access == null
        ? null
        : StaffGroup(
            id: 'java-staff',
            name: 'Quyền phiên Java',
            permissions: (access['permissions'] as List).cast<String>().toSet(),
            scope: access['appointmentScope'] == 'ASSIGNED'
                ? AppointmentScope.assigned
                : AppointmentScope.all,
          );
    return _session = JavaSession(
      account(data['customer']),
      staff,
      group,
      _text(data, 'customerCsrf'),
      _text(data, 'staffCsrf'),
      data['customer'] == null
          ? ''
          : _text(_object(data['customer']), 'address'),
      data['customer'] == null
          ? 0
          : _count(_object(data['customer']), 'avatarVersion'),
      data['sepaySandbox'] == true,
      data['aiFixture'] == true,
      customerBirthDate: data['customer'] == null
          ? ''
          : _text(_object(data['customer']), 'birthDate'),
      customerGender: data['customer'] == null
          ? ''
          : _text(_object(data['customer']), 'gender'),
      demoPayment: data['demoPayment'] == true,
    );
  }

  Future<void> _form(
    String path,
    Map<String, dynamic> fields, {
    bool staff = false,
  }) async {
    // The cookie can change in another tab while the UI snapshot stays cached.
    final session = await this.session();
    await _send(
      path,
      fields: {
        ...fields,
        'csrfToken': staff ? session.staffCsrf : session.customerCsrf,
      },
      json: false,
    );
  }

  Future<Account> signIn(
    String identifier,
    String password, {
    required bool staff,
  }) async {
    final previous = await session();
    if ((staff ? previous.staff : previous.customer) != null) {
      await signOut(staff: staff);
    }
    await _form(staff ? 'admin/login' : 'tai-khoan/dang-nhap', {
      staff ? 'username' : 'email': identifier.trim(),
      'password': password,
    }, staff: staff);
    final current = await session();
    return (staff ? current.staff : current.customer) ??
        (throw const AppException('DinPet chưa xác nhận đăng nhập.'));
  }

  Future<void> signOut({required bool staff}) async {
    await _form(
      staff ? 'admin/logout' : 'tai-khoan/dang-xuat',
      {},
      staff: staff,
    );
    await session();
  }

  Future<Account> registerCustomer(
    String name,
    String email,
    String password,
  ) async {
    await _form('tai-khoan/dang-ky', {
      'name': name,
      'email': email,
      'newPassword': password,
      'confirmPassword': password,
    });
    final account = (await session()).customer;
    if (account?.email.toLowerCase() != email.trim().toLowerCase()) {
      throw const AppException('DinPet chưa xác nhận tài khoản mới.');
    }
    return account!;
  }

  Future<void> registerStaff(
    String name,
    String username,
    String email,
    String password,
  ) => _form('admin/register', {
    'name': name,
    'username': username,
    'email': email,
    'newPassword': password,
    'confirmPassword': password,
  }, staff: true);

  Future<void> requestAuthLink(
    String email,
    AuthLinkPurpose purpose, {
    required bool staff,
  }) => _form(
    staff
        ? (purpose == AuthLinkPurpose.resetPassword
              ? 'admin/forgot-password'
              : 'admin/resend-verification')
        : (purpose == AuthLinkPurpose.resetPassword
              ? 'tai-khoan/quen-mat-khau'
              : 'tai-khoan/xac-minh-email'),
    {
      'email': email,
      if (!staff && purpose == AuthLinkPurpose.verifyEmail) 'action': 'send',
    },
    staff: staff,
  );

  Future<void> redeemAuthLink(
    String token,
    AuthLinkPurpose purpose, {
    String? password,
    required bool staff,
  }) async {
    await _form(
      staff
          ? (purpose == AuthLinkPurpose.resetPassword
                ? 'admin/reset-password'
                : 'admin/verify-email')
          : (purpose == AuthLinkPurpose.resetPassword
                ? 'tai-khoan/dat-lai-mat-khau'
                : 'tai-khoan/xac-minh-email'),
      {
        'token': token,
        if (!staff && purpose == AuthLinkPurpose.verifyEmail)
          'action': 'confirm',
        'newPassword': ?password,
        'confirmPassword': ?password,
      },
      staff: staff,
    );
    await session();
  }

  Future<Account> changePassword(
    String current,
    String password, {
    required bool staff,
  }) async {
    await _form(staff ? 'admin/account/password' : 'tai-khoan/doi-mat-khau', {
      staff ? 'currentPassword' : 'password': current,
      'newPassword': password,
      'confirmPassword': password,
    }, staff: staff);
    final result = await session();
    return (staff ? result.staff : result.customer) ??
        (throw const AppException('Phiên DinPet đã hết hạn.'));
  }

  Future<Account> updateName(String name, {required bool staff}) async {
    final before = await session();
    await _form(staff ? 'admin/account/profile' : 'tai-khoan/ho-so', {
      'name': name,
      if (!staff) 'phone': before.customer?.phone ?? '',
      if (!staff) 'address': before.customerAddress,
    }, staff: staff);
    final result = await session();
    final account = staff ? result.staff : result.customer;
    if (account?.name != name.trim()) {
      throw const AppException('DinPet chưa lưu hồ sơ.');
    }
    return account!;
  }

  Product _product(JavaObject item) => Product(
    id: _text(item, 'id'),
    sku: _text(item, 'sku'),
    name: _text(item, 'name'),
    categoryId: _text(item, 'categoryId'),
    price: _money(item, 'price'),
    stock: _count(item, 'stock'),
    description: _text(item, 'description'),
    imageUrl: _image(item['image']),
    enabled: item['active'] != false,
    archived: item['archived'] == true,
  );

  Future<List<Product>> products({
    String query = '',
    String? categoryId,
  }) async => _list(
    await _read('products', query: {'q': query, 'categoryId': ?categoryId}),
  ).map(_product).toList(growable: false);

  Future<List<ProductCategory>> categories() async =>
      _list(await _read('categories'))
          .map(
            (item) => ProductCategory(_text(item, 'id'), _text(item, 'name')),
          )
          .toList(growable: false);

  Future<JavaObject?> productDetails(String id) async {
    final data = await _read('product', query: {'id': id}, missing: true);
    return data == null ? null : _object(data);
  }

  Future<Product?> product(String id) async {
    final item = await productDetails(id);
    return item == null ? null : _product(item);
  }

  Future<List<Product>> variants(String id) async {
    final details = await productDetails(id);
    if (details == null) return [];
    final product = _product(details);
    return _list(details['variants'])
        .map(
          (variant) => Product(
            id: product.id,
            variantId: _text(variant, 'id'),
            variantLabel: _text(variant, 'label'),
            sku: _text(variant, 'sku'),
            name: '${product.name} · ${_text(variant, 'label')}',
            categoryId: product.categoryId,
            price: _money(variant, 'price'),
            stock: _count(variant, 'stock'),
            parentStock: product.stock,
            description: product.description,
            imageUrl: product.imageUrl,
          ),
        )
        .toList(growable: false);
  }

  Future<List<CareService>> services() async =>
      _list(await _read('services'))
          .map(
            (item) => CareService(
              id: _text(item, 'id'),
              name: _text(item, 'name'),
              price: _money(item, 'price'),
              durationMinutes: _count(item, 'durationMinutes'),
              imageUrl: _image(item['image']),
            ),
          )
          .toList(growable: false);

  Future<int> previewCoupon(String code, int subtotal) async {
    final body = _object(
      _decode(
        await _send(
          'thanh-toan/sepay/kiem-tra-ma',
          fields: {'couponCode': code, 'subtotal': '$subtotal'},
        ),
      ),
    );
    if (body['valid'] != true) throw AppException(_text(body, 'message'));
    return _money(body, 'discountAmount');
  }

  Future<Order> checkout(
    CheckoutDetails details,
    List<CartLine> cart, {
    bool sandbox = false,
  }) async {
    final isDelivery = details.fulfillment == Fulfillment.delivery;
    final hasAddressId =
        details.addressId != null && details.addressId!.trim().isNotEmpty;
    if (isDelivery) {
      if (!hasAddressId) {
        throw const AppException('Vui lòng chọn địa chỉ giao hàng từ sổ.');
      }
      final zone = (details.shippingZone ?? 'INNER').toUpperCase();
      if (zone != 'INNER' && zone != 'OUTER') {
        throw const AppException('Khu vực giao hàng không hợp lệ.');
      }
      if (cart.isEmpty) {
        throw const AppException('Giỏ hàng đang trống.');
      }
    } else {
      if (!sandbox && details.paymentMethod != PaymentMethod.cash) {
        throw const AppException(
          'Đơn nhận tại tiệm chỉ hỗ trợ thanh toán tại tiệm.',
        );
      }
      if (cart.isEmpty ||
          details.name.trim().isEmpty ||
          !validPhone(details.phone)) {
        throw const AppException(
          'Kiểm tra giỏ hàng, họ tên và số điện thoại.',
        );
      }
    }
    final session = await this.session();
    if (sandbox &&
        (!session.sepaySandbox ||
            session.customer == null ||
            details.paymentMethod != PaymentMethod.sepay)) {
      throw const AppException(
        'Chế độ SePay mô phỏng cần phiên khách trên backend test.',
      );
    }
    if (isDelivery && session.customer == null) {
      throw const AppException('Vui lòng đăng nhập để giao hàng từ sổ địa chỉ.');
    }
    final fields = <String, dynamic>{
      'csrfToken': session.customerCsrf,
      'fulfillmentType': isDelivery ? 'DELIVERY' : 'PICKUP',
      'paymentMethod': (isDelivery || sandbox) ? 'SEPAY' : 'PAY_AT_STORE',
      'notes': details.notes,
      'couponCode': details.couponCode ?? '',
      'item': cart
          .map(
            (line) =>
                '${line.productId}:${line.variantId ?? '0'}:${line.quantity}',
          )
          .toList(),
      if (isDelivery) ...{
        'addressId': details.addressId!.trim(),
        'shippingZone': (details.shippingZone ?? 'INNER').toUpperCase(),
      } else ...{
        'customerName': details.name.trim(),
        'customerPhone': normalizePhone(details.phone),
      },
    };
    final response = await _send('api/flutter/checkout', fields: fields);
    final data = _object(_decode(response));
    final resolvedDetails = CheckoutDetails(
      name: _text(data, 'customerName').isNotEmpty
          ? _text(data, 'customerName')
          : details.name,
      phone: _text(data, 'customerPhone').isNotEmpty
          ? _text(data, 'customerPhone')
          : details.phone,
      address: _text(data, 'deliveryAddress').isNotEmpty
          ? _text(data, 'deliveryAddress')
          : details.address,
      notes: details.notes,
      fulfillment: details.fulfillment,
      paymentMethod: isDelivery ? PaymentMethod.sepay : details.paymentMethod,
      couponCode: details.couponCode,
      addressId: isDelivery ? details.addressId : null,
      shippingZone: isDelivery ? details.shippingZone : null,
    );
    return Order(
      code: _text(data, 'orderCode'),
      details: resolvedDetails,
      lines: _orderLines(data['items']),
      createdAt: DateTime.now(),
      customerId: _session?.customer?.id,
      status: isDelivery
          ? OrderStatus.pending
          : OrderStatus.readyPickup,
      discount: _money(data, 'discountAmount'),
      shipping: _money(data, 'shippingFee'),
      serverTotal: _money(data, 'total'),
      payment: PaymentStatus.pending,
    );
  }

  List<CartLine> _orderLines(Object? data) => _list(data)
      .map((item) {
        final variant = item['variantId'];
        return CartLine(
          Product(
            id: _text(item, 'productId'),
            variantId: variant == null ? null : '$variant',
            name: _text(item, 'productName'),
            sku: _text(item, 'sku'),
            categoryId: '',
            price: _money(item, 'unitPrice'),
            stock: 0,
            imageUrl: _image(item['image']),
          ),
          _count(item, 'quantity'),
        );
      })
      .toList(growable: false);

  Order _order(JavaObject item, {List<CartLine> lines = const []}) => Order(
    code: _text(item, 'orderCode'),
    details: CheckoutDetails(
      name: _text(item, 'customerName'),
      phone: _text(item, 'customerPhone'),
      address: _text(item, 'deliveryAddress'),
      fulfillment: item['fulfillmentType'] == 'PICKUP'
          ? Fulfillment.pickup
          : Fulfillment.delivery,
      paymentMethod: item['paymentMethod'] == 'PAY_AT_STORE'
          ? PaymentMethod.cash
          : PaymentMethod.sepay,
    ),
    lines: lines.isNotEmpty
        ? lines
        : (item['items'] is List ? _orderLines(item['items']) : const []),
    createdAt: _date(item, 'createdAt') ?? DateTime.now(),
    discount: _money(item, 'discountAmount'),
    shipping: _money(item, 'shippingFee'),
    serverTotal: _money(item, 'total'),
    carrier: _text(item, 'shippingCarrier'),
    trackingNumber: _text(item, 'trackingNumber'),
    status: switch (item['fulfillmentStatus']) {
      'CONFIRMED' => OrderStatus.confirmed,
      'PACKING' => OrderStatus.packing,
      'READY_PICKUP' => OrderStatus.readyPickup,
      'SHIPPING' => OrderStatus.shipping,
      'COMPLETED' => OrderStatus.completed,
      'CANCELED' => OrderStatus.cancelled,
      _ => OrderStatus.pending,
    },
    payment: switch (item['paymentStatus']) {
      'PAID' => PaymentStatus.paid,
      'CANCELED' => PaymentStatus.cancelled,
      _ => PaymentStatus.pending,
    },
  );

  Future<List<Order>> orders() async =>
      _list(await _read('orders')).map(_order).toList(growable: false);

  Future<JavaObject?> orderDetail(String code) async {
    final result = await _read('order', query: {'code': code}, missing: true);
    return result == null ? null : _object(result);
  }

  Future<JavaObject> confirmDemoPayment(String code) async {
    final identity = await session();
    final response = await _send(
      'api/flutter/demo-pay/confirm',
      fields: {'csrfToken': identity.customerCsrf, 'code': code.trim()},
    );
    return _object(_decode(response));
  }

  Future<JavaObject> failDemoPayment(String code) async {
    final identity = await session();
    final response = await _send(
      'api/flutter/demo-pay/fail',
      fields: {'csrfToken': identity.customerCsrf, 'code': code.trim()},
    );
    return _object(_decode(response));
  }

  Future<void> cancelOrder(String code) async {
    final identity = await session();
    final response = await _send(
      'api/flutter/orders/cancel',
      fields: {
        'csrfToken': identity.customerCsrf,
        'code': code,
      },
    );
    final body = _object(_decode(response));
    final order = body['order'] is JavaObject
        ? _object(body['order'])
        : body;
    if (order['fulfillmentStatus'] != 'CANCELED' &&
        order['paymentStatus'] != 'CANCELED') {
      final detail = await orderDetail(code);
      final checked = detail?['order'];
      if (checked is! JavaObject ||
          (checked['fulfillmentStatus'] != 'CANCELED' &&
              checked['paymentStatus'] != 'CANCELED')) {
        throw const AppException('DinPet chưa xác nhận hủy đơn hàng.');
      }
    }
  }

  String _bookingCode() =>
      base64UrlEncode(List.generate(24, (_) => _random.nextInt(256)))
          .replaceAll('=', '');

  Future<Booking> book(BookingRequest request) async {
    final code = _bookingCode();
    final time = '${dateKey(request.time)}T${timeLabel(request.time)}';
    final backup = request.backupTime;
    await _form('dat-lich', {
      'bookingCode': code,
      'serviceId': request.serviceIds.toList(),
      'customerName': request.name,
      'phone': request.phone,
      'customerEmail': request.email,
      'petName': request.petName,
      'species': request.species,
      'time': time,
      if (backup != null)
        'backupTime': '${dateKey(backup)}T${timeLabel(backup)}',
      if (request.profileId != null && request.profileId!.isNotEmpty)
        'profileId': request.profileId!,
      'notes': request.notes,
    });
    final result = await lookupBooking(code, request: request);
    if (result == null) {
      throw const AppException('DinPet chưa xác nhận yêu cầu đặt lịch.');
    }
    return result;
  }

  Booking _booking(
    JavaObject status,
    String code, {
    String petName = '',
    String species = '',
    BookingRequest? request,
  }) {
    final hold = status['hold'] == null ? null : _object(status['hold']);
    final time = _date(status, 'time');
    if (time == null) {
      throw const AppException('DinPet trả về giờ hẹn không hợp lệ.');
    }
    final savedPetName = _text(status, 'petName');
    final savedSpecies = _text(status, 'species');
    final services = (status['services'] as List?)?.whereType<String>();
    final summary = BookingRequest(
      name: request?.name ?? '',
      phone: request?.phone ?? '',
      petName: savedPetName.isEmpty
          ? request?.petName ?? petName
          : savedPetName,
      species: savedSpecies.isEmpty
          ? request?.species ?? species
          : savedSpecies,
      time: time,
      serviceIds: request?.serviceIds ?? const {},
    );
    return Booking(
      code,
      summary,
      switch (status['status']) {
        'COMPLETED' => BookingStatus.completed,
        'CONFIRMED' || 'BOOKED' => BookingStatus.approved,
        'DECLINED' || 'CANCELLED' => BookingStatus.rejected,
        'EXPIRED' => BookingStatus.expired,
        _ => hold == null ? BookingStatus.waitlist : BookingStatus.held,
      },
      holdExpiresAt: hold == null ? null : _date(hold, 'expiresAt'),
      serviceName: services?.join(' · ') ?? '',
    );
  }

  Future<Booking?> lookupBooking(String code, {BookingRequest? request}) async {
    final data = await _read(
      'booking',
      query: {'code': code.trim()},
      missing: true,
    );
    return data == null
        ? null
        : _booking(_object(data), code.trim(), request: request);
  }

  Future<Booking> cancelBooking(String id) async {
    final identity = await session();
    final response = await _send(
      'api/flutter/bookings/cancel',
      fields: {
        'csrfToken': identity.customerCsrf,
        'id': id.trim(),
      },
    );
    final item = _object(_decode(response));
    return _booking(
      _object(item['status']),
      _text(item, 'id'),
      petName: _text(item, 'petName'),
      species: _text(item, 'species'),
    );
  }

  Future<List<Booking>> bookings({int page = 1}) async {
    final response = _object(await _read('bookings', query: {'page': '$page'}));
    return _list(response['items'])
        .map(
          (item) => _booking(
            _object(item['status']),
            _text(item, 'id'),
            petName: _text(item, 'petName'),
            species: _text(item, 'species'),
          ),
        )
        .toList(growable: false);
  }

  Future<bool> bookingPaid({String? code, String? requestId}) async {
    if ((code == null) == (requestId == null)) {
      throw const AppException(
        'Chọn mã tra cứu hoặc mã yêu cầu từ lịch của bạn.',
      );
    }
    final response = await _send(
      'thanh-toan/lich-hen/sepay/trang-thai',
      query: {'code': ?code, 'id': ?requestId},
    );
    return _object(_decode(response))['paid'] == true;
  }

  Future<Uint8List> exportStaff(
    JavaStaffExport report,
    JavaExportFormat format, {
    Map<String, String> filters = const {},
    Set<String>? selectedIds,
  }) async {
    final response = await _send(
      'admin/${report.path}/export',
      json: false,
      query: {
        ...filters,
        'format': format.name,
        'scope': selectedIds == null ? 'filtered' : 'selected',
        if (selectedIds != null) 'selected': selectedIds.toList(),
      },
    );
    if (response.headers['content-type']?.startsWith(format.mime) != true) {
      throw const AppException('DinPet chưa trả về tệp xuất đúng định dạng.');
    }
    return response.bodyBytes;
  }

  Future<Object?> staffData(JavaStaffData resource, {int page = 1}) async {
    final path = switch (resource) {
      JavaStaffData.dashboard => 'admin/home',
      JavaStaffData.notifications => 'admin/notifications',
      _ => 'admin/api/flutter/${resource.path}',
    };
    return _decode(
      await _send(
        path,
        query: {
          'page': '$page',
          if (resource == JavaStaffData.dashboard) 'format': 'json',
        },
      ),
    );
  }

  Future<Uri> submitStaffAction(
    JavaStaffAction action,
    Map<String, dynamic> fields,
  ) async {
    final session = await this.session();
    final response = await _send(
      'admin/${action.path}',
      fields: {
        ...fields,
        'csrfToken': session.staffCsrf,
        'format': 'flutter-json',
      },
    );
    final result = _object(_decode(response));
    final path = _text(result, 'location');
    if (path.isEmpty) throw const AppException('Java chưa xác nhận thao tác.');
    return Uri.parse(path);
  }

  Future<bool> countStock(
    String id, {
    required int expected,
    required int count,
    required String reason,
  }) async {
    final session = await this.session();
    final response = await _send(
      'admin/api/flutter/inventory/count',
      fields: {
        'csrfToken': session.staffCsrf,
        'id': id,
        'expected': '$expected',
        'count': '$count',
        'reason': reason,
      },
    );
    return _object(_decode(response))['changed'] == true;
  }

  Future<JavaObject?> myReview(String id) async {
    final data = await _read('my-review', query: {'id': id}, missing: true);
    return data == null ? null : _object(data);
  }

  Future<JavaObject> reviewEligibility(String productId) async =>
      _object(await _read('review-eligibility', query: {'id': productId}));

  Future<JavaObject?> bookingDetail(String id) async {
    final data = await _read(
      'booking-detail',
      query: {'id': id},
      missing: true,
    );
    return data == null ? null : _object(data);
  }

  Future<List<BusinessRecord>> customerPets() async {
    final data = await _read('pets');
    final items = data is List
        ? data.map(_object).toList(growable: false)
        : (data is JavaObject && data['items'] is List)
            ? _list(data['items'])
            : const <JavaObject>[];
    return items
        .map(
          (item) => BusinessRecord(
            _text(item, 'id'),
            _text(item, 'name'),
            status: 'Đang theo dõi',
            fields: {
              'species': _text(item, 'species'),
              'breed': _text(item, 'breed'),
              'weight': item['weightKg'] == null
                  ? _text(item, 'weight')
                  : '${item['weightKg']} kg',
              'weightKg': item['weightKg']?.toString() ?? '',
              'notes': _text(item, 'notes'),
            },
          ),
        )
        .toList(growable: false);
  }

  Future<JavaObject> saveCustomerPet({
    String? id,
    required String name,
    required String species,
    String breed = '',
    String weightKg = '',
    String notes = '',
  }) async {
    final identity = await session();
    final isUpdate = id != null && id.isNotEmpty;
    final cleanWeight = weightKg
        .replaceAll(RegExp(r'[^0-9.,]'), '')
        .replaceAll(',', '.')
        .trim();
    final response = await _send(
      'api/flutter/pets',
      fields: {
        'csrfToken': identity.customerCsrf,
        'action': isUpdate ? 'update' : 'create',
        if (isUpdate) 'id': id,
        'name': name.trim(),
        'species': species.trim(),
        'breed': breed.trim(),
        if (cleanWeight.isNotEmpty) 'weightKg': cleanWeight,
        'notes': notes.trim(),
      },
    );
    return _object(_decode(response));
  }

  Future<void> deleteCustomerPet(String id) async {
    final identity = await session();
    await _send(
      'api/flutter/pets',
      fields: {
        'csrfToken': identity.customerCsrf,
        'action': 'delete',
        'id': id,
      },
    );
  }

  Future<JavaObject> petBookings(String id, {int page = 1}) async => _object(
    await _read('pet-bookings', query: {'id': id, 'page': '$page'}),
  );

  Future<List<JavaObject>> addresses() async =>
      _list(await _read('addresses'));

  Future<List<String>> wishlist() async {
    final data = _object(await _read('wishlist'));
    final raw = data['productIds'];
    if (raw is! List) return const [];
    return raw.map((e) => e.toString()).toList(growable: false);
  }

  Future<List<String>> mutateWishlist(String action, String productId) async {
    final identity = await session();
    final response = await _send(
      'api/flutter/wishlist',
      fields: {
        'csrfToken': identity.customerCsrf,
        'action': action,
        'productId': productId,
      },
    );
    final data = _object(_decode(response));
    final raw = data['productIds'];
    if (raw is! List) return const [];
    return raw.map((e) => e.toString()).toList(growable: false);
  }

  Future<JavaObject?> addressById(String id) async {
    final data = await _read('addresses', query: {'id': id}, missing: true);
    return data == null ? null : _object(data);
  }

  Future<List<JavaObject>> mutateAddress({
    required String action,
    String? id,
    String? recipientName,
    String? phone,
    String? province,
    String? ward,
    String? streetAddress,
    bool? isDefault,
  }) async {
    final identity = await session();
    final fields = <String, dynamic>{
      'csrfToken': identity.customerCsrf,
      'action': action,
      if (id != null && id.isNotEmpty) 'id': id,
      if (recipientName != null) 'recipientName': recipientName.trim(),
      if (phone != null) 'phone': phone.trim(),
      if (province != null) 'province': province.trim(),
      if (ward != null) 'ward': ward.trim(),
      if (streetAddress != null) 'streetAddress': streetAddress.trim(),
      if (isDefault != null) 'isDefault': '$isDefault',
    };
    final response = await _send('api/flutter/addresses', fields: fields);
    return _list(_decode(response));
  }

  Future<JavaObject> submitReview(
    String id,
    int rating,
    String title,
    String comment, {
    List<JavaImage> images = const [],
    Set<String>? keepImageIds,
  }) async {
    final existing = await myReview(id);
    final savedIds =
        (existing?['imageIds'] as List?)?.map((id) => '$id').toSet() ??
        const <String>{};
    final keep = keepImageIds ?? savedIds;
    if (!savedIds.containsAll(keep)) {
      throw const AppException('Ảnh giữ lại phải thuộc đánh giá của bạn.');
    }
    if (keep.length + images.length > JavaImage.maxReviewImages) {
      throw const AppException('Mỗi đánh giá được đính kèm tối đa 5 ảnh.');
    }
    final fields = {
      'productId': id,
      'rating': '$rating',
      'title': title,
      'comment': comment,
    };
    if (images.isEmpty) {
      await _form('san-pham/danh-gia', {
        ...fields,
        'keepImageId': keep.toList(),
      });
    } else {
      final identity = await session();
      await _multipart(
        'san-pham/danh-gia',
        {...fields, 'csrfToken': identity.customerCsrf},
        images,
        'reviewImages',
        repeated: {'keepImageId': keep.toList()},
      );
    }
    final saved = await myReview(id);
    if (saved == null ||
        saved['rating'] != rating ||
        saved['comment'] != comment.trim() ||
        ((saved['imageIds'] as List?)?.length ?? 0) !=
            keep.length + images.length) {
      throw const AppException('DinPet chưa lưu đánh giá.');
    }
    return saved;
  }

  @override
  Future<String> sendContact(
    ContactMessage message, {
    String? csrfToken,
  }) async => super.sendContact(
    message,
    csrfToken: csrfToken ?? (await session()).customerCsrf,
  );

  @override
  void close() {
    if (_ownsTransport) _transport.close();
  }
}
