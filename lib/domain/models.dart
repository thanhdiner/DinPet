class AppException implements Exception {
  const AppException(this.message);
  final String message;
  @override
  String toString() => message;
}

String normalizePhone(String value) =>
    value.replaceAll(RegExp(r'[\s.()-]'), '');
bool validPhone(String value) =>
    RegExp(r'^\+?[0-9]{7,15}$').hasMatch(normalizePhone(value));

String timeLabel(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

class ProductCategory {
  const ProductCategory(this.id, this.name);
  final String id, name;
}

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.categoryId,
    required this.price,
    required this.stock,
    this.description = '',
    this.imageUrl,
    this.sku = '',
    this.enabled = true,
    this.archived = false,
    this.cost,
    this.variantId,
    this.parentStock,
    this.variantLabel,
  });
  final String id, name, categoryId, description, sku;
  final String? imageUrl, variantId, variantLabel;
  final int price, stock;
  final int? cost, parentStock;
  final bool enabled, archived;
  String get cartKey => variantId == null ? id : '$id:$variantId';

  Product copyWith({int? stock, int? cost, bool? archived}) => Product(
    id: id,
    name: name,
    categoryId: categoryId,
    price: price,
    stock: stock ?? this.stock,
    description: description,
    imageUrl: imageUrl,
    sku: sku,
    enabled: enabled,
    archived: archived ?? this.archived,
    cost: cost ?? this.cost,
    variantId: variantId,
    variantLabel: variantLabel,
    parentStock: parentStock,
  );
}

class CartLine {
  const CartLine(this.product, this.quantity);
  final Product product;
  final int quantity;
  String get key => product.cartKey;
  String get productId => product.id;
  String? get variantId => product.variantId;
  int get unitPrice => product.price;
  int get total => unitPrice * quantity;
}

enum PaymentMethod { cash, transfer, sepay, cod }

class JavaSpaBill {
  const JavaSpaBill({
    required this.amount,
    required this.paid,
    required this.canStart,
    required this.refundDue,
    required this.refunded,
    this.reference,
    this.expiresAt,
  });

  final int amount, refundDue, refunded;
  final bool paid, canStart;
  final String? reference;
  final DateTime? expiresAt;
}

enum PaymentStatus { pending, paid, cancelled }

enum Fulfillment { pickup, delivery }

enum OrderStatus {
  pending,
  confirmed,
  packing,
  readyPickup,
  shipping,
  completed,
  cancelled,
}

class CheckoutDetails {
  const CheckoutDetails({
    required this.name,
    required this.phone,
    this.address = '',
    this.notes = '',
    this.fulfillment = Fulfillment.pickup,
    this.paymentMethod = PaymentMethod.cash,
    this.couponCode,
    this.addressId,
    this.shippingZone,
  });
  final String name, phone, address, notes;
  final Fulfillment fulfillment;
  final PaymentMethod paymentMethod;
  final String? couponCode;
  final String? addressId;
  final String? shippingZone;
}

class Order {
  Order({
    required this.code,
    required this.details,
    required List<CartLine> lines,
    required this.createdAt,
    this.customerId,
    this.status = OrderStatus.pending,
    this.payment = PaymentStatus.pending,
    this.discount = 0,
    this.shipping = 0,
    this.serverTotal,
    this.carrier = '',
    this.trackingNumber = '',
  }) : lines = List.unmodifiable(lines);
  final String code;
  final CheckoutDetails details;
  final List<CartLine> lines;
  final DateTime createdAt;
  final String? customerId;
  final OrderStatus status;
  final PaymentStatus payment;
  final int discount, shipping;
  final int? serverTotal;
  final String carrier, trackingNumber;
  String get customerName => details.name;
  String get phone => details.phone;
  int get total =>
      serverTotal ??
      (lines.fold<int>(0, (sum, line) => sum + line.total) -
          discount +
          shipping);

  Order copyWith({
    OrderStatus? status,
    PaymentStatus? payment,
    String? carrier,
    String? trackingNumber,
  }) => Order(
    code: code,
    details: details,
    lines: lines,
    createdAt: createdAt,
    customerId: customerId,
    status: status ?? this.status,
    payment: payment ?? this.payment,
    discount: discount,
    shipping: shipping,
    serverTotal: serverTotal,
    carrier: carrier ?? this.carrier,
    trackingNumber: trackingNumber ?? this.trackingNumber,
  );
}

class OrderTracking {
  const OrderTracking({
    required this.code,
    required this.paymentStatus,
    required this.fulfillmentStatus,
    required this.fulfillmentLabel,
    this.paymentMethod = '',
    this.fulfillmentType = '',
    this.createdAt = '',
    this.carrier = '',
    this.trackingNumber = '',
    this.customerName = '—',
    this.phone = '—',
    this.total,
  });
  final String code, paymentStatus, fulfillmentStatus, fulfillmentLabel;
  final String paymentMethod,
      fulfillmentType,
      createdAt,
      carrier,
      trackingNumber;
  final String customerName, phone;
  final int? total;
  String get status => fulfillmentLabel;
}

class CareService {
  const CareService({
    required this.id,
    required this.name,
    required this.price,
    required this.durationMinutes,
    this.description = '',
    this.imageUrl,
  });
  final String id, name, description;
  final String? imageUrl;
  final int price, durationMinutes;
}

enum SlotState { open, waitlist, full }

class BookingSlot {
  const BookingSlot(this.time, this.remaining, this.pending, this.state);
  final DateTime time;
  final int remaining, pending;
  final SlotState state;
  String get label => timeLabel(time);
  bool get available => state != SlotState.full;
}

class BookingRequest {
  BookingRequest({
    required this.name,
    required this.phone,
    required this.petName,
    required this.species,
    required this.time,
    required Iterable<String> serviceIds,
    this.email = '',
    this.notes = '',
    this.backupTime,
    this.profileId,
  }) : serviceIds = Set.unmodifiable(serviceIds);
  final String name, phone, petName, species, email, notes;
  final String? profileId;
  final DateTime time;
  final DateTime? backupTime;
  final Set<String> serviceIds;
}

enum BookingStatus { held, waitlist, approved, completed, rejected, expired }

enum AppointmentStatus { booked, completed, cancelled }

class Booking {
  const Booking(
    this.code,
    this.request,
    this.status, {
    this.customerId,
    this.appointmentId,
    this.serviceName = '',
    this.holdExpiresAt,
  });
  final String code;
  final BookingRequest request;
  final BookingStatus status;
  final String? customerId, appointmentId;
  final String serviceName;
  final DateTime? holdExpiresAt;
  String get petName => request.petName;
  DateTime get date => request.time;
  String get slot => timeLabel(date);
}

class Appointment {
  Appointment({
    required this.id,
    required this.request,
    required List<CareService> services,
    this.assigneeId,
    this.status = AppointmentStatus.booked,
    this.payment,
    this.bookingCode,
  }) : services = List.unmodifiable(services);
  final String id;
  final BookingRequest request;
  final List<CareService> services;
  final String? assigneeId, bookingCode;
  final AppointmentStatus status;
  final PaymentMethod? payment;
  int get total => services.fold(0, (sum, service) => sum + service.price);
  DateTime get end => request.time.add(
    Duration(
      minutes: services.fold(
        0,
        (sum, service) => sum + service.durationMinutes,
      ),
    ),
  );

  Appointment copyWith({
    AppointmentStatus? status,
    PaymentMethod? payment,
    bool clearPayment = false,
  }) => Appointment(
    id: id,
    request: request,
    services: services,
    assigneeId: assigneeId,
    bookingCode: bookingCode,
    status: status ?? this.status,
    payment: clearPayment ? null : payment ?? this.payment,
  );
}

class ShopSettings {
  ShopSettings({
    this.openHour = 8,
    this.closeHour = 18,
    this.chairs = 2,
    Set<String> closedDates = const {},
  }) : closedDates = Set.unmodifiable(closedDates);
  final int openHour, closeHour, chairs;
  final Set<String> closedDates;
}

String dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class Coupon {
  const Coupon(
    this.code, {
    this.percent = 0,
    this.amount = 0,
    this.minimum = 0,
    this.active = true,
  });
  final String code;
  final int percent, amount, minimum;
  final bool active;

  int discount(int subtotal) {
    if (!active || subtotal < minimum) {
      throw const AppException('Mã giảm giá không áp dụng.');
    }
    final value = amount + subtotal * percent ~/ 100;
    return value.clamp(0, subtotal);
  }
}

class StockLine {
  const StockLine(this.productId, this.quantity, {this.unitCost = 0});
  final String productId;
  final int quantity, unitCost;
}

class Receipt {
  Receipt(
    this.id,
    this.supplierId,
    List<StockLine> lines, {
    this.confirmed = false,
  }) : lines = List.unmodifiable(lines);
  final String id, supplierId;
  final List<StockLine> lines;
  final bool confirmed;
}

class CounterSale {
  CounterSale(
    this.id,
    List<CartLine> lines,
    this.payment,
    this.createdAt, {
    Map<String, int> returned = const {},
    this.discount = 0,
    this.cancelled = false,
  }) : lines = List.unmodifiable(lines),
       returned = Map.unmodifiable(returned);
  final String id;
  final List<CartLine> lines;
  final PaymentMethod payment;
  final DateTime createdAt;
  final Map<String, int> returned;
  final int discount;
  final bool cancelled;
  int get subtotal => lines.fold(0, (sum, line) => sum + line.total);
  int get revenue {
    final gross = lines.fold<int>(
      0,
      (sum, line) =>
          sum +
          (line.quantity - (returned[line.product.id] ?? 0)) *
              line.product.price,
    );
    return cancelled || subtotal == 0
        ? 0
        : gross * (subtotal - discount) ~/ subtotal;
  }
}

class StockEntry {
  const StockEntry(this.productId, this.change, this.reason, this.time);
  final String productId, reason;
  final int change;
  final DateTime time;
}

class FinanceSummary {
  const FinanceSummary(this.spa, this.counter, this.online);
  final int spa, counter, online;
  int get total => spa + counter + online;
}

class StaffOverview {
  const StaffOverview({
    required this.upcoming,
    this.bookingRequests,
    this.lowStock,
    this.customers,
    this.pets,
    this.finance,
  });
  final List<Appointment> upcoming;
  final int? bookingRequests, lowStock, customers, pets;
  final FinanceSummary? finance;
}

enum PrepaymentStatus { pending, paid, refundDue, refunded, expired }

class Prepayment {
  const Prepayment({
    required this.reference,
    required this.bookingCode,
    required this.amount,
    required this.expiresAt,
    this.status = PrepaymentStatus.pending,
    this.refundReference,
  });
  final String reference, bookingCode;
  final int amount;
  final DateTime expiresAt;
  final PrepaymentStatus status;
  final String? refundReference;

  Prepayment withStatus(PrepaymentStatus status, {String? refundReference}) =>
      Prepayment(
        reference: reference,
        bookingCode: bookingCode,
        amount: amount,
        expiresAt: expiresAt,
        status: status,
        refundReference: refundReference ?? this.refundReference,
      );
}

enum RecordKind {
  customers,
  pets,
  productGroups,
  suppliers,
  contacts,
  reviews,
  chats,
}

class BusinessRecord {
  BusinessRecord(
    this.id,
    this.name, {
    this.status = '',
    Map<String, String> fields = const {},
  }) : fields = Map.unmodifiable(fields);
  final String id, name, status;
  final Map<String, String> fields;
}

class ContactMessage {
  const ContactMessage({
    required this.name,
    required this.phone,
    required this.body,
    this.email = '',
    this.topic = '',
  });
  final String name, phone, body, email, topic;

  void validate() {
    if (name.trim().isEmpty ||
        name.trim().length > 150 ||
        !validPhone(phone) ||
        email.trim().length > 254 ||
        topic.trim().length > 80 ||
        body.trim().isEmpty ||
        body.trim().length > 1000) {
      throw const AppException(
        'Kiểm tra họ tên, số điện thoại và nội dung liên hệ.',
      );
    }
  }
}
