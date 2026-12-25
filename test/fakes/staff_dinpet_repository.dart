import 'package:dinpet/dinpet.dart';
import 'package:dinpet/data/mock_dinpet_repository.dart';

import 'staff_contracts.dart';

class StaffStoreFake extends MockDinPetRepository
    implements OperationsRepository {
  StaffStoreFake({super.now, bool Function(String)? isCareWorker})
    : _isCareWorker = isCareWorker ?? ((id) => id == 'care');
  final bool Function(String) _isCareWorker;

  final _receipts = <String, Receipt>{};
  final _sales = <String, CounterSale>{};
  final _prepayments = <String, Prepayment>{};
  void _require(bool authorized) {
    if (!authorized) demoInvalid('Bạn không có quyền thực hiện thao tác này.');
  }

  @override
  StaffOverview overview(Access actor) {
    _require(actor.employee);
    final now = demoNow();
    final today = DateTime(now.year, now.month, now.day);
    final upcoming =
        demoAppointments.values
            .where(
              (a) =>
                  actor.seesAppointment(a.assigneeId) &&
                  a.status == AppointmentStatus.booked &&
                  a.request.time.isAfter(now),
            )
            .toList()
          ..sort((a, b) => a.request.time.compareTo(b.request.time));
    return StaffOverview(
      upcoming: List.unmodifiable(upcoming.take(5)),
      bookingRequests: actor.allows('appointments.create')
          ? requests(actor)
                .where(
                  (b) =>
                      b.status == BookingStatus.held ||
                      b.status == BookingStatus.waitlist,
                )
                .length
          : null,
      lowStock: actor.allows('products.view')
          ? inventory(actor)
                .where((p) => !p.archived && p.enabled && p.stock < 10)
                .length
          : null,
      customers: actor.allows('customers.view')
          ? demoRecords[RecordKind.customers]!.length
          : null,
      pets: actor.allows('pets.view')
          ? demoRecords[RecordKind.pets]!.length
          : null,
      finance: actor.allows('finance.view')
          ? finance(actor, today, DateTime(now.year, now.month, now.day + 1))
          : null,
    );
  }

  @override
  Prepayment? bookingPayment(String bookingCode) {
    final code = bookingCode.trim().toUpperCase();
    final payment = _prepayments[code];
    if (payment == null) return null;
    final booking = demoBookingState(demoBookings[code]!);
    final appointment = demoAppointments[booking.appointmentId];
    final unusable =
        booking.status == BookingStatus.expired ||
        booking.status == BookingStatus.rejected ||
        appointment?.status == AppointmentStatus.cancelled;
    if (payment.status == PrepaymentStatus.pending &&
        (unusable || !payment.expiresAt.isAfter(demoNow()))) {
      return _prepayments[code] = payment.withStatus(PrepaymentStatus.expired);
    }
    if (payment.status == PrepaymentStatus.paid && unusable) {
      return _prepayments[code] = payment.withStatus(
        PrepaymentStatus.refundDue,
      );
    }
    return payment;
  }

  @override
  Prepayment startPrepayment(String bookingCode) {
    final code = bookingCode.trim().toUpperCase();
    final booking = demoBookingState(
      demoBookings[code] ?? demoInvalid('Không tìm thấy lịch hẹn.'),
    );
    final current = bookingPayment(code);
    if (current != null && current.status != PrepaymentStatus.expired) {
      return current;
    }
    if (booking.status != BookingStatus.held || booking.holdExpiresAt == null) {
      demoInvalid('Lịch hẹn chưa đủ điều kiện đặt cọc.');
    }
    final amount = demoBookingServices[code]!.fold<int>(
      0,
      (sum, service) => sum + service.price,
    );
    if (amount <= 0) demoInvalid('Số tiền thanh toán không hợp lệ.');
    return _prepayments[code] = Prepayment(
      reference: demoSecret('COC'),
      bookingCode: code,
      amount: amount,
      expiresAt: booking.holdExpiresAt!,
    );
  }

  @override
  Prepayment simulateBookingPayment(String bookingCode) {
    final payment = bookingPayment(bookingCode);
    if (payment?.status == PrepaymentStatus.paid) return payment!;
    if (payment?.status != PrepaymentStatus.pending) {
      demoInvalid('Giao dịch đã kết thúc hoặc chưa được tạo.');
    }
    return _prepayments[payment!.bookingCode] = payment.withStatus(
      PrepaymentStatus.paid,
    );
  }

  @override
  List<Prepayment> prepayments(Access actor) {
    _require(actor.allows('appointments.collect'));
    return List.unmodifiable(
      _prepayments.keys.toList().map((code) => bookingPayment(code)!),
    );
  }

  @override
  Prepayment refundPrepayment(
    Access actor,
    String reference,
    String refundReference,
  ) {
    _require(actor.allows('appointments.collect'));
    final payments = prepayments(actor)
        .where((payment) => payment.reference == reference);
    if (payments.isEmpty ||
        payments.first.status != PrepaymentStatus.refundDue ||
        refundReference.trim().isEmpty ||
        refundReference.trim().length > 100) {
      demoInvalid('Giao dịch hoặc mã đối soát hoàn tiền không hợp lệ.');
    }
    final payment = payments.first;
    return _prepayments[payment.bookingCode] = payment.withStatus(
      PrepaymentStatus.refunded,
      refundReference: refundReference.trim(),
    );
  }

  @override
  List<CareService> manageServices(Access actor) {
    _require(actor.allows('services.view'));
    return List.unmodifiable(demoServices);
  }

  @override
  void saveService(Access actor, CareService service) {
    final index = demoServices.indexWhere((item) => item.id == service.id);
    _require(actor.allows(index < 0 ? 'services.create' : 'services.edit'));
    if (service.id.trim().isEmpty ||
        service.name.trim().isEmpty ||
        service.price < 0 ||
        service.durationMinutes <= 0) {
      demoInvalid('Tên, giá hoặc thời lượng dịch vụ không hợp lệ.');
    }
    if (index < 0) {
      demoServices.add(service);
    } else {
      demoServices[index] = service;
    }
  }

  @override
  void deleteService(Access actor, String id) {
    _require(actor.allows('services.delete'));
    demoServices.removeWhere((service) => service.id == id);
  }

  @override
  List<Booking> requests(Access actor) {
    _require(actor.allows('appointments.create'));
    return List.unmodifiable(
      demoBookings.values.toList().reversed.map(demoBookingState),
    );
  }

  @override
  Booking decideBooking(
    Access actor,
    String code, {
    required bool approve,
    String? assigneeId,
  }) {
    _require(actor.allows('appointments.create'));
    final booking = demoBookingState(
      demoBookings[code] ?? demoInvalid('Không tìm thấy yêu cầu.'),
    );
    if (booking.status != BookingStatus.held &&
        booking.status != BookingStatus.waitlist) {
      demoInvalid('Yêu cầu đã được xử lý hoặc đã hết hạn.');
    }
    final appointment = approve
        ? _saveAppointment(
            booking.request,
            assigneeId,
            demoBookingServices[code]!,
            bookingCode: code,
          )
        : null;
    demoExpires.remove(code);
    return demoBookings[code] = Booking(
      code,
      booking.request,
      approve ? BookingStatus.approved : BookingStatus.rejected,
      customerId: booking.customerId,
      appointmentId: appointment?.id,
      serviceName: booking.serviceName,
    );
  }

  @override
  List<Appointment> appointments(Access actor) {
    _require(actor.allows('appointments.view'));
    return List.unmodifiable(
      demoAppointments.values.where(
        (item) => actor.seesAppointment(item.assigneeId),
      ),
    );
  }

  Appointment _saveAppointment(
    BookingRequest request,
    String? assigneeId,
    List<CareService> services, {
    String? id,
    String? bookingCode,
  }) {
    demoValidateBooking(request);
    final end = demoEnd(request.time, services);
    if (assigneeId != null && !_isCareWorker(assigneeId)) {
      demoInvalid('Nhân viên chăm sóc không hợp lệ.');
    }
    final overlaps = demoAppointments.values.where(
      (item) =>
          item.id != id &&
          item.status == AppointmentStatus.booked &&
          demoOverlaps(request.time, end, item.request.time, item.end),
    );
    if (overlaps.length >= demoSettings.chairs ||
        (assigneeId != null &&
            overlaps.any((item) => item.assigneeId == assigneeId))) {
      demoInvalid('Ca này đã đầy hoặc nhân viên bị trùng lịch.');
    }
    final appointment = Appointment(
      id: id ?? demoId('AP'),
      request: request,
      services: services,
      assigneeId: assigneeId,
      bookingCode: bookingCode,
    );
    return demoAppointments[appointment.id] = appointment;
  }

  @override
  Appointment saveAppointment(
    Access actor,
    BookingRequest request,
    String? assigneeId, {
    String? id,
  }) {
    _require(
      actor.allows(id == null ? 'appointments.create' : 'appointments.edit'),
    );
    final existing = id == null ? null : demoAppointments[id];
    if (id != null && existing?.status != AppointmentStatus.booked) {
      demoInvalid('Chỉ sửa được lịch đang đặt.');
    }
    final services =
        existing != null &&
            existing.request.serviceIds.length == request.serviceIds.length &&
            existing.request.serviceIds.containsAll(request.serviceIds)
        ? existing.services
        : demoSelected(request.serviceIds);
    return _saveAppointment(
      request,
      assigneeId,
      services,
      id: id,
      bookingCode: existing?.bookingCode,
    );
  }

  @override
  Appointment updateAppointment(
    Access actor,
    String id,
    AppointmentStatus status,
  ) {
    final item =
        demoAppointments[id] ?? demoInvalid('Không tìm thấy lịch hẹn.');
    final action = status == AppointmentStatus.completed
        ? 'complete'
        : 'cancel';
    _require(
      actor.allows('appointments.$action') &&
          actor.seesAppointment(item.assigneeId),
    );
    if (item.status != AppointmentStatus.booked ||
        status == AppointmentStatus.booked) {
      demoInvalid('Trạng thái lịch hẹn không hợp lệ.');
    }
    final prepaid =
        item.bookingCode != null &&
        bookingPayment(item.bookingCode!)?.status == PrepaymentStatus.paid;
    return demoAppointments[id] = item.copyWith(
      status: status,
      payment: status == AppointmentStatus.completed && prepaid
          ? PaymentMethod.sepay
          : null,
    );
  }

  @override
  Appointment collectAppointment(
    Access actor,
    String id,
    PaymentMethod? method,
  ) {
    _require(actor.allows('appointments.collect'));
    final item =
        demoAppointments[id] ?? demoInvalid('Không tìm thấy lịch hẹn.');
    if (item.payment == PaymentMethod.sepay) {
      demoInvalid('Lịch đã thanh toán SePay. Hãy xử lý qua đối soát.');
    }
    if (item.status != AppointmentStatus.completed ||
        (method != null &&
            method != PaymentMethod.cash &&
            method != PaymentMethod.transfer)) {
      demoInvalid(
        'Chỉ ghi nhận tiền mặt hoặc chuyển khoản cho lịch đã hoàn tất.',
      );
    }
    return demoAppointments[id] = item.copyWith(
      payment: method,
      clearPayment: method == null,
    );
  }

  @override
  ShopSettings settings(Access actor) {
    _require(actor.administrator);
    return demoSettings;
  }

  @override
  void saveSettings(Access actor, ShopSettings settings) {
    _require(actor.administrator);
    if (settings.openHour < 0 ||
        settings.closeHour > 24 ||
        settings.openHour >= settings.closeHour ||
        settings.chairs < 1) {
      demoInvalid('Giờ mở cửa và số ghế không hợp lệ.');
    }
    demoSettings = settings;
  }

  @override
  List<Product> inventory(Access actor) {
    _require(actor.allows('products.view'));
    demoExpireOrders();
    return List.unmodifiable(demoProducts.values);
  }

  @override
  void saveProduct(Access actor, Product product) {
    final current = demoProducts[product.id];
    _require(
      actor.allows(current == null ? 'products.create' : 'products.edit'),
    );
    if (product.id.trim().isEmpty ||
        product.name.trim().isEmpty ||
        product.price < 0 ||
        product.stock != (current?.stock ?? 0) ||
        product.cost != current?.cost ||
        product.archived != (current?.archived ?? false)) {
      demoInvalid('Sản phẩm hoặc thông tin kho không hợp lệ.');
    }
    demoProducts[product.id] = product;
  }

  @override
  void countStock(Access actor, String id, int stock) {
    _require(actor.allows('products.stock'));
    demoExpireOrders();
    final item = demoItem(id);
    if (stock < 0 || item.archived) demoInvalid('Tồn kiểm kê không hợp lệ.');
    demoChangeStock(id, stock - item.stock, 'Kiểm kê');
  }

  @override
  void setOpeningCost(Access actor, String id, int cost) {
    _require(actor.allows('products.cost'));
    final item = demoItem(id);
    if (cost < 0 || item.archived || item.cost != null) {
      demoInvalid('Không thể đặt giá vốn đầu kỳ.');
    }
    demoProducts[id] = item.copyWith(cost: cost);
  }

  @override
  void archiveProduct(Access actor, String id, bool archived) {
    _require(actor.allows('products.archive'));
    demoExpireOrders();
    final item = demoItem(id);
    if (archived &&
        (item.enabled ||
            item.stock != 0 ||
            demoOrderHolds.keys.any(
              (code) =>
                  demoOrders[code]!.lines.any((line) => line.product.id == id),
            ) ||
            _receipts.values.any(
              (r) =>
                  !r.confirmed && r.lines.any((line) => line.productId == id),
            ))) {
      demoInvalid(
        'Chỉ lưu trữ sản phẩm ngừng bán, hết tồn và không còn trong chứng từ đang mở.',
      );
    }
    demoProducts[id] = item.copyWith(archived: archived);
  }

  @override
  List<StockEntry> ledger(Access actor) {
    _require(actor.allows('products.view'));
    demoExpireOrders();
    return List.unmodifiable(demoLedger.reversed);
  }

  @override
  List<Receipt> receipts(Access actor) {
    _require(actor.allows('purchases.view'));
    return List.unmodifiable(_receipts.values);
  }

  @override
  Receipt saveReceipt(
    Access actor,
    String supplierId,
    List<StockLine> lines, {
    String? id,
  }) {
    _require(actor.allows('purchases.edit'));
    if (!demoRecords[RecordKind.suppliers]!.containsKey(supplierId) ||
        lines.isEmpty ||
        lines.any(
          (line) =>
              line.quantity <= 0 ||
              line.unitCost < 0 ||
              demoItem(line.productId).archived,
        )) {
      demoInvalid('Nhà cung cấp hoặc dòng nhập hàng không hợp lệ.');
    }
    if (id != null && _receipts[id]?.confirmed != false) {
      demoInvalid('Chỉ sửa được phiếu nháp.');
    }
    final receipt = Receipt(id ?? demoId('PN'), supplierId, lines);
    return _receipts[receipt.id] = receipt;
  }

  @override
  Receipt confirmReceipt(Access actor, String id) {
    _require(actor.allows('purchases.confirm'));
    final receipt = _receipts[id] ?? demoInvalid('Không tìm thấy phiếu nhập.');
    if (receipt.confirmed) return receipt;
    for (final line in receipt.lines) {
      final product = demoItem(line.productId);
      final value =
          (product.cost ?? line.unitCost) * product.stock +
          line.unitCost * line.quantity;
      demoChangeStock(product.id, line.quantity, receipt.id);
      demoProducts[product.id] = demoItem(product.id)
          .copyWith(cost: value ~/ (product.stock + line.quantity));
    }
    return _receipts[id] = Receipt(
      id,
      receipt.supplierId,
      receipt.lines,
      confirmed: true,
    );
  }

  List<CartLine> _saleLines(Iterable<StockLine> input) {
    final quantities = <String, int>{};
    for (final line in input) {
      if (line.quantity < 1) demoInvalid('Số lượng phải lớn hơn 0.');
      quantities.update(
        line.productId,
        (count) => count + line.quantity,
        ifAbsent: () => line.quantity,
      );
    }
    if (quantities.isEmpty) demoInvalid('Hãy chọn ít nhất một sản phẩm.');
    return quantities.entries.map((entry) {
      final product = demoItem(entry.key);
      if (!product.enabled || product.archived || product.stock < entry.value) {
        demoInvalid('Sản phẩm ${product.name} không đủ tồn hoặc đã ngừng bán.');
      }
      return CartLine(product, entry.value);
    }).toList();
  }

  @override
  List<CounterSale> sales(Access actor) {
    _require(actor.allows('sales.view'));
    return List.unmodifiable(_sales.values);
  }

  @override
  CounterSale sell(
    Access actor,
    List<StockLine> lines,
    PaymentMethod method, {
    int discount = 0,
  }) {
    _require(
      actor.allows('sales.create') &&
          (discount == 0 || actor.allows('sales.discount')),
    );
    demoExpireOrders();
    final items = _saleLines(lines);
    if (discount < 0 ||
        discount > items.fold<int>(0, (sum, line) => sum + line.total) ||
        (method != PaymentMethod.cash && method != PaymentMethod.transfer)) {
      demoInvalid('Giảm giá hoặc hình thức thanh toán không hợp lệ.');
    }
    final sale = CounterSale(
      demoId('DB'),
      items,
      method,
      demoNow(),
      discount: discount,
    );
    demoMove(items, -1, sale.id);
    return _sales[sale.id] = sale;
  }

  @override
  CounterSale returnSale(
    Access actor,
    String id,
    List<StockLine> lines, {
    required bool restock,
  }) {
    _require(actor.allows('sales.return'));
    final sale = _sales[id] ?? demoInvalid('Không tìm thấy đơn bán.');
    if (sale.cancelled || lines.isEmpty) {
      demoInvalid('Đơn hoặc dòng trả hàng không hợp lệ.');
    }
    final returned = Map<String, int>.of(sale.returned);
    final sold = {
      for (final line in sale.lines) line.product.id: line.quantity,
    };
    for (final line in lines) {
      final newQuantity = (returned[line.productId] ?? 0) + line.quantity;
      if (line.quantity <= 0 ||
          newQuantity > (sold[line.productId] ?? 0) ||
          (restock && demoItem(line.productId).archived)) {
        demoInvalid('Số lượng hoặc SKU trả hàng không hợp lệ.');
      }
      returned[line.productId] = newQuantity;
    }
    if (restock) {
      for (final line in lines) {
        demoChangeStock(line.productId, line.quantity, 'Trả hàng $id');
      }
    }
    return _sales[id] = CounterSale(
      id,
      sale.lines,
      sale.payment,
      sale.createdAt,
      returned: returned,
      discount: sale.discount,
    );
  }

  @override
  CounterSale cancelSale(Access actor, String id) {
    _require(actor.allows('sales.cancel'));
    final sale = _sales[id] ?? demoInvalid('Không tìm thấy đơn bán.');
    if (sale.cancelled) return sale;
    if (sale.returned.isNotEmpty ||
        sale.lines.any((line) => demoItem(line.product.id).archived)) {
      demoInvalid('Đơn đã trả hàng hoặc chứa SKU lưu trữ.');
    }
    demoMove(sale.lines, 1, 'Hủy $id');
    return _sales[id] = CounterSale(
      id,
      sale.lines,
      sale.payment,
      sale.createdAt,
      discount: sale.discount,
      cancelled: true,
    );
  }

  @override
  List<Order> onlineOrders(Access actor) {
    _require(actor.employee);
    demoExpireOrders();
    return List.unmodifiable(demoOrders.values);
  }

  @override
  Order actOnOrder(
    Access actor,
    String code,
    OnlineOrderAction action, {
    String carrier = '',
    String trackingNumber = '',
  }) {
    _require(actor.employee);
    demoExpireOrders();
    final order = demoOrders[code] ?? demoInvalid('Không tìm thấy đơn online.');
    final status = order.status;
    final paid = order.payment == PaymentStatus.paid;
    final pickup = order.details.fulfillment == Fulfillment.pickup;
    if (status == OrderStatus.cancelled || status == OrderStatus.completed) {
      demoInvalid('Đơn đã kết thúc.');
    }
    final next = switch (action) {
      OnlineOrderAction.confirm when paid && status == OrderStatus.pending =>
        OrderStatus.confirmed,
      OnlineOrderAction.pack
          when paid &&
              [OrderStatus.pending, OrderStatus.confirmed].contains(status) =>
        OrderStatus.packing,
      OnlineOrderAction.readyPickup
          when paid && pickup && status != OrderStatus.shipping =>
        OrderStatus.readyPickup,
      OnlineOrderAction.ship
          when paid && !pickup && status != OrderStatus.shipping =>
        OrderStatus.shipping,
      OnlineOrderAction.updateShipping when !pickup && paid => status,
      OnlineOrderAction.complete
          when paid &&
              [
                OrderStatus.shipping,
                OrderStatus.readyPickup,
              ].contains(status) =>
        OrderStatus.completed,
      OnlineOrderAction.collectAndComplete
          when pickup &&
              !paid &&
              order.details.paymentMethod == PaymentMethod.cash =>
        OrderStatus.completed,
      OnlineOrderAction.cancel when !paid => OrderStatus.cancelled,
      _ => demoInvalid(
        'Trạng thái đơn hoặc thanh toán không hỗ trợ thao tác này.',
      ),
    };
    if (action == OnlineOrderAction.collectAndComplete) {
      demoOrderHolds.remove(code);
    }
    if (action == OnlineOrderAction.cancel &&
        demoOrderHolds.remove(code) != null) {
      demoMove(order.lines, 1, 'Hủy $code');
    }
    return demoOrders[code] = order.copyWith(
      status: next,
      payment: action == OnlineOrderAction.collectAndComplete
          ? PaymentStatus.paid
          : next == OrderStatus.cancelled
          ? PaymentStatus.cancelled
          : order.payment,
      carrier: carrier.isNotEmpty ? carrier : null,
      trackingNumber: trackingNumber.isNotEmpty ? trackingNumber : null,
    );
  }

  @override
  List<Coupon> coupons(Access actor) {
    _require(actor.employee);
    return List.unmodifiable(demoCoupons.values);
  }

  @override
  void saveCoupon(Access actor, Coupon coupon) {
    _require(actor.employee);
    if (coupon.code.trim().isEmpty ||
        coupon.percent < 0 ||
        coupon.percent > 100 ||
        coupon.amount < 0 ||
        coupon.minimum < 0 ||
        (coupon.percent > 0 && coupon.amount > 0)) {
      demoInvalid('Thông tin mã giảm giá không hợp lệ.');
    }
    demoCoupons[coupon.code.trim().toUpperCase()] = coupon;
  }

  @override
  FinanceSummary finance(Access actor, DateTime from, DateTime until) {
    _require(actor.allows('finance.view'));
    if (!from.isBefore(until)) demoInvalid('Kỳ báo cáo không hợp lệ.');
    bool inPeriod(DateTime time) =>
        !time.isBefore(from) && time.isBefore(until);
    return FinanceSummary(
      demoAppointments.values
          .where((a) => a.payment != null && inPeriod(a.request.time))
          .fold(0, (sum, a) => sum + a.total),
      _sales.values
          .where((sale) => inPeriod(sale.createdAt))
          .fold(0, (sum, sale) => sum + sale.revenue),
      demoOrders.values
          .where(
            (order) =>
                order.payment == PaymentStatus.paid &&
                inPeriod(order.createdAt),
          )
          .fold(0, (sum, order) => sum + order.total),
    );
  }

  String _recordPermission(RecordKind kind) => switch (kind) {
    RecordKind.customers ||
    RecordKind.contacts ||
    RecordKind.chats => 'customers',
    RecordKind.pets => 'pets',
    RecordKind.productGroups || RecordKind.reviews => 'products',
    RecordKind.suppliers => 'purchases',
  };

  @override
  List<BusinessRecord> records(Access actor, RecordKind kind) {
    _require(actor.allows('${_recordPermission(kind)}.view'));
    return List.unmodifiable(demoRecords[kind]!.values);
  }

  @override
  BusinessRecord saveRecord(
    Access actor,
    RecordKind kind,
    BusinessRecord record,
  ) {
    final incoming = demoRecords[kind]!;
    final catalog = kind == RecordKind.customers || kind == RecordKind.pets;
    final action = catalog && record.id.isEmpty ? 'create' : 'edit';
    _require(actor.allows('${_recordPermission(kind)}.$action'));
    if (record.name.trim().isEmpty) demoInvalid('Hãy nhập tên.');
    if (record.id.isNotEmpty && !incoming.containsKey(record.id)) {
      demoInvalid('Không tìm thấy bản ghi.');
    }
    final id = record.id.isEmpty ? demoId(kind.name) : record.id;
    return incoming[id] = BusinessRecord(
      id,
      record.name.trim(),
      status: record.status,
      fields: record.fields,
    );
  }

  @override
  void deleteRecord(Access actor, RecordKind kind, String id) {
    final action = switch (kind) {
      RecordKind.customers || RecordKind.pets => 'delete',
      RecordKind.reviews => 'edit',
      _ => demoInvalid('Nghiệp vụ này không hỗ trợ xóa bản ghi.'),
    };
    _require(actor.allows('${_recordPermission(kind)}.$action'));
    if (kind == RecordKind.customers &&
        demoRecords[RecordKind.pets]!.values.any(
          (record) => record.fields['customerId'] == id,
        )) {
      demoInvalid('Khách hàng còn hồ sơ thú cưng.');
    }
    demoRecords[kind]!.remove(id);
  }
}
