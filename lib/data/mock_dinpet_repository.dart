import 'dart:math';

import 'package:flutter/foundation.dart' show protected;

import '../domain/models.dart';
import '../domain/repositories.dart';
import 'demo_catalog.dart';

class MockDinPetRepository implements StoreRepository {
  MockDinPetRepository({DateTime Function()? now})
    : demoNow = now ?? vietnamWallClock;

  static DateTime vietnamWallClock() {
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    return DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
    );
  }

  @protected
  final DateTime Function() demoNow;

  final _catalog = DemoCatalog();
  @protected
  Map<String, Product> get demoProducts => _catalog.products;
  List<ProductCategory> get _categories => _catalog.categories;
  Map<String, Map<String, DemoVariant>> get _variantsByProduct =>
      _catalog.variants;
  @protected
  List<CareService> get demoServices => _catalog.services;

  final _random = Random.secure();
  int _sequence = 0;

  @protected
  final demoBookings = <String, Booking>{};
  @protected
  final demoBookingServices = <String, List<CareService>>{};
  @protected
  final demoExpires = <String, DateTime>{};
  @protected
  final demoAppointments = <String, Appointment>{};
  @protected
  final demoOrders = <String, Order>{};
  @protected
  final demoOrderHolds = <String, DateTime>{};
  @protected
  final demoLedger = <StockEntry>[];
  @protected
  final demoCoupons = <String, Coupon>{
    'DINPET10': const Coupon('DINPET10', percent: 10),
  };
  @protected
  final demoRecords = {
    for (final kind in RecordKind.values) kind: <String, BusinessRecord>{},
  };
  @protected
  ShopSettings demoSettings = ShopSettings();

  @protected
  String demoId(String prefix) => '$prefix-${++_sequence}';
  @protected
  String demoSecret(String prefix) {
    const digits = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    return '$prefix-${List.generate(16, (_) => digits[_random.nextInt(digits.length)]).join()}';
  }

  @protected
  Never demoInvalid(String message) => throw AppException(message);

  @override
  Future<List<Product>> products({
    String query = '',
    String? categoryId,
  }) async {
    demoExpireOrders();
    final filter = query.trim().toLowerCase();
    return List.unmodifiable(
      demoProducts.values.where(
        (product) =>
            product.enabled &&
            !product.archived &&
            (categoryId == null || product.categoryId == categoryId) &&
            '${product.name} ${product.sku}'.toLowerCase().contains(filter),
      ),
    );
  }

  @override
  Future<List<ProductCategory>> categories() async => List.unmodifiable([
    ..._categories,
    ...demoRecords[RecordKind.productGroups]!.values.map(
      (r) => ProductCategory(r.id, r.name),
    ),
  ]);

  @override
  Future<Product?> product(String id) async {
    demoExpireOrders();
    final product = demoProducts[id];
    return product != null && product.enabled && !product.archived
        ? product
        : null;
  }

  @override
  Future<List<CareService>> services() async => List.unmodifiable(demoServices);

  @override
  Future<int> previewCoupon(String code, int subtotal) async =>
      _discount(code, subtotal);

  @override
  Future<List<Product>> variants(String id) async {
    final parent = await product(id);
    final variants = _variantsByProduct[id];
    if (parent == null || variants == null) return const [];
    return List.unmodifiable(variants.keys.map((id) => _variant(parent, id)));
  }

  Product _variant(Product parent, String id) {
    final data = _variantsByProduct[parent.id]?[id];
    if (data == null) demoInvalid('Biến thể sản phẩm không còn khả dụng.');
    return Product(
      id: parent.id,
      variantId: id,
      variantLabel: data.label,
      name: '${parent.name} · ${data.label}',
      categoryId: parent.categoryId,
      price: data.price,
      stock: min(parent.stock, data.stock),
      parentStock: parent.stock,
      sku: '${parent.sku}-${data.suffix}',
      description: parent.description,
      imageUrl: parent.imageUrl,
      cost: parent.cost,
    );
  }

  List<CartLine> _onlineLines(List<CartLine> cart) {
    if (cart.isEmpty) demoInvalid('Hãy chọn ít nhất một sản phẩm.');
    final lines = <String, CartLine>{};
    final totals = <String, int>{};
    for (final line in cart) {
      final parent = demoItem(line.productId);
      final variantId = line.variantId;
      final selection = variantId == null
          ? parent
          : _variant(parent, variantId);
      final quantity = (lines[line.key]?.quantity ?? 0) + line.quantity;
      final shared = (totals[parent.id] ?? 0) + line.quantity;
      if (line.quantity < 1 ||
          !parent.enabled ||
          parent.archived ||
          quantity > selection.stock ||
          shared > parent.stock) {
        demoInvalid(
          'Sản phẩm ${selection.name} không đủ tồn hoặc đã ngừng bán.',
        );
      }
      lines[line.key] = CartLine(selection, quantity);
      totals[parent.id] = shared;
    }
    return lines.values.toList();
  }

  int _discount(String? code, int subtotal) {
    if (subtotal < 0) demoInvalid('Giá trị đơn hàng không hợp lệ.');
    final key = code?.trim().toUpperCase();
    if (key == null || key.isEmpty) return 0;
    return (demoCoupons[key] ?? demoInvalid('Không tìm thấy mã giảm giá.'))
        .discount(subtotal);
  }

  @override
  Future<Order> checkout(
    CheckoutDetails details,
    List<CartLine> cart,
    String? customerId,
  ) async {
    demoExpireOrders();
    if (details.name.trim().isEmpty ||
        !validPhone(details.phone) ||
        (details.fulfillment == Fulfillment.delivery &&
            details.address.trim().isEmpty)) {
      demoInvalid('Kiểm tra họ tên, số điện thoại và địa chỉ giao hàng.');
    }
    if (!(details.paymentMethod == PaymentMethod.sepay ||
        details.paymentMethod == PaymentMethod.cash &&
            details.fulfillment == Fulfillment.pickup)) {
      demoInvalid('Chọn SePay hoặc trả tiền khi nhận tại cửa hàng.');
    }
    final lines = _onlineLines(cart);
    final subtotal = lines.fold(0, (sum, line) => sum + line.total);
    final code = demoSecret('MOCK');
    final order = Order(
      code: code,
      details: details,
      lines: lines,
      createdAt: demoNow(),
      customerId: customerId,
      discount: _discount(details.couponCode, subtotal),
      status: details.fulfillment == Fulfillment.pickup
          ? OrderStatus.readyPickup
          : OrderStatus.pending,
      shipping: details.fulfillment == Fulfillment.delivery ? 20000 : 0,
    );
    demoMove(lines, -1, code);
    demoOrderHolds[code] = demoNow().add(
      Duration(
        minutes: details.paymentMethod == PaymentMethod.sepay ? 20 : 120,
      ),
    );
    return demoOrders[code] = order;
  }

  @override
  Future<List<Order>> orders(String customerId) async {
    demoExpireOrders();
    return List.unmodifiable(
      demoOrders.values
          .where((order) => order.customerId == customerId)
          .toList()
          .reversed,
    );
  }

  @override
  Future<OrderTracking?> lookupOrder(String code, String phone) async {
    demoExpireOrders();
    final order = demoOrders[code.trim().toUpperCase()];
    if (order == null ||
        normalizePhone(order.details.phone) != normalizePhone(phone)) {
      return null;
    }
    return OrderTracking(
      code: order.code,
      paymentStatus: order.payment.name,
      fulfillmentStatus: order.status.name,
      fulfillmentLabel: const {
        OrderStatus.pending: 'Đơn mới',
        OrderStatus.confirmed: 'Đã xác nhận',
        OrderStatus.packing: 'Đang đóng gói',
        OrderStatus.readyPickup: 'Sẵn sàng nhận tại tiệm',
        OrderStatus.shipping: 'Đang giao',
        OrderStatus.completed: 'Đã hoàn tất',
        OrderStatus.cancelled: 'Đã hủy',
      }[order.status]!,
      paymentMethod: order.details.paymentMethod.name,
      fulfillmentType: order.details.fulfillment.name,
      createdAt: order.createdAt.toIso8601String(),
      carrier: order.carrier,
      trackingNumber: order.trackingNumber,
      customerName: order.details.name,
      phone: order.details.phone,
      total: order.total,
    );
  }

  @protected
  void demoExpireOrders() {
    final now = demoNow();
    final elapsed = demoOrderHolds.entries
        .where((entry) => !entry.value.isAfter(now))
        .toList();
    for (final entry in elapsed) {
      final order = demoOrders[entry.key]!;
      demoMove(order.lines, 1, 'Hết hạn giữ hàng ${order.code}');
      demoOrders[order.code] = order.copyWith(
        status: OrderStatus.cancelled,
        payment: PaymentStatus.cancelled,
      );
      demoOrderHolds.remove(order.code);
    }
  }

  @protected
  List<CareService> demoSelected(Set<String> ids) {
    final selected = demoServices
        .where((service) => ids.contains(service.id))
        .toList();
    if (ids.isEmpty || selected.length != ids.length) {
      demoInvalid('Chọn dịch vụ hợp lệ.');
    }
    return selected;
  }

  @protected
  DateTime demoEnd(DateTime start, List<CareService> services) => start.add(
    Duration(
      minutes: services.fold(
        0,
        (sum, service) => sum + service.durationMinutes,
      ),
    ),
  );

  @protected
  bool demoOverlaps(DateTime a, DateTime aEnd, DateTime b, DateTime bEnd) =>
      a.isBefore(bEnd) && b.isBefore(aEnd);

  @protected
  Booking demoBookingState(Booking booking) {
    final expires = demoExpires[booking.code];
    if (booking.status != BookingStatus.held ||
        expires == null ||
        expires.isAfter(demoNow())) {
      return booking;
    }
    return demoBookings[booking.code] = Booking(
      booking.code,
      booking.request,
      BookingStatus.expired,
      customerId: booking.customerId,
      serviceName: booking.serviceName,
    );
  }

  BookingSlot _slot(DateTime start, DateTime end) {
    final booked = demoAppointments.values
        .where(
          (a) =>
              a.status == AppointmentStatus.booked &&
              demoOverlaps(start, end, a.request.time, a.end),
        )
        .length;
    final matching = demoBookings.values
        .toList()
        .map(demoBookingState)
        .where(
          (booking) =>
              (booking.status == BookingStatus.held ||
                  booking.status == BookingStatus.waitlist) &&
              demoOverlaps(
                start,
                end,
                booking.request.time,
                demoEnd(
                  booking.request.time,
                  demoBookingServices[booking.code]!,
                ),
              ),
        );
    final held = matching
        .where((booking) => booking.status == BookingStatus.held)
        .length;
    final pending = matching.length;
    final remaining = max(0, demoSettings.chairs - booked - held);
    final state = remaining > 0
        ? SlotState.open
        : pending < demoSettings.chairs * 2
        ? SlotState.waitlist
        : SlotState.full;
    return BookingSlot(start, remaining, pending, state);
  }

  List<BookingSlot> _slots(DateTime date, Set<String> ids) {
    final services = demoSelected(ids);
    if (demoSettings.closedDates.contains(dateKey(date))) return [];
    final close = DateTime(
      date.year,
      date.month,
      date.day,
      demoSettings.closeHour,
    );
    final slots = <BookingSlot>[];
    for (
      var start = DateTime(
        date.year,
        date.month,
        date.day,
        demoSettings.openHour,
      );
      start.isBefore(close);
      start = start.add(const Duration(minutes: 30))
    ) {
      final end = demoEnd(start, services);
      if (start.isAfter(demoNow()) && !end.isAfter(close)) {
        slots.add(_slot(start, end));
      }
    }
    return List.unmodifiable(slots);
  }

  @override
  Future<List<BookingSlot>> slots(
    DateTime date,
    Set<String> serviceIds,
  ) async => _slots(date, serviceIds);

  @protected
  void demoValidateBooking(BookingRequest request) {
    if (request.name.trim().isEmpty ||
        !validPhone(request.phone) ||
        request.petName.trim().isEmpty ||
        request.species.trim().isEmpty ||
        !request.time.isAfter(demoNow())) {
      demoInvalid('Kiểm tra thông tin khách, thú cưng và giờ hẹn.');
    }
  }

  @override
  Future<Booking> book(BookingRequest request, String? customerId) async {
    demoValidateBooking(request);
    final matches = _slots(
      request.time,
      request.serviceIds,
    ).where((slot) => slot.time == request.time);
    if (matches.isEmpty || matches.first.state == SlotState.full) {
      demoInvalid('Giờ này không còn nhận đặt.');
    }
    final code = demoSecret('LICH');
    final status = matches.first.state == SlotState.open
        ? BookingStatus.held
        : BookingStatus.waitlist;
    if (status == BookingStatus.held) {
      demoExpires[code] = demoNow().add(const Duration(minutes: 30));
    }
    demoBookingServices[code] = demoSelected(request.serviceIds);
    return demoBookings[code] = Booking(
      code,
      request,
      status,
      customerId: customerId,
      serviceName: demoBookingServices[code]!.map((s) => s.name).join(' · '),
      holdExpiresAt: demoExpires[code],
    );
  }

  @override
  Future<Booking?> lookupBooking(String code) async {
    final booking = demoBookings[code.trim().toUpperCase()];
    return booking == null ? null : demoBookingState(booking);
  }

  @override
  Future<List<Booking>> bookings(String customerId) async => List.unmodifiable(
    demoBookings.values
        .toList()
        .reversed
        .where((booking) => booking.customerId == customerId)
        .map(demoBookingState),
  );

  @protected
  Product demoItem(String id) =>
      demoProducts[id] ?? demoInvalid('Không tìm thấy sản phẩm.');

  @protected
  void demoChangeStock(String id, int delta, String reason) {
    final item = demoItem(id);
    demoProducts[id] = item.copyWith(stock: item.stock + delta);
    if (delta != 0) demoLedger.add(StockEntry(id, delta, reason, demoNow()));
  }

  @protected
  void demoMove(List<CartLine> lines, int direction, String reason) {
    for (final line in lines) {
      final delta = direction * line.quantity;
      demoChangeStock(line.productId, delta, reason);
      final variantId = line.variantId;
      if (variantId != null) {
        final variants = _variantsByProduct[line.productId]!;
        final variant = variants[variantId]!;
        variants[variantId] = (
          label: variant.label,
          suffix: variant.suffix,
          price: variant.price,
          stock: variant.stock + delta,
        );
      }
    }
  }

  @override
  void simulateOnlinePayment(String code) {
    demoExpireOrders();
    if (demoOrders[code]?.details.paymentMethod != PaymentMethod.sepay ||
        demoOrderHolds.remove(code) == null) {
      demoInvalid('Đơn không còn giữ hàng hoặc không dùng SePay.');
    }
    demoOrders[code] = demoOrders[code]!.copyWith(payment: PaymentStatus.paid);
  }

  @override
  Future<void> sendContact(ContactMessage message) async {
    message.validate();
    final id = demoId('LH');
    demoRecords[RecordKind.contacts]![id] = BusinessRecord(
      id,
      message.name.trim(),
      status: 'NEW',
      fields: {
        'phone': normalizePhone(message.phone),
        'email': message.email.trim(),
        'topic': message.topic.trim(),
        'message': message.body.trim(),
      },
    );
  }
}
