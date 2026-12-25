import 'package:dinpet/dinpet.dart';

abstract interface class StaffAccounts {
  List<Account> accounts(Access actor, {required bool staff});
  List<StaffGroup> groups(Access actor);
  List<PermissionAudit> permissionAudit(Access actor);
  List<Account> careWorkers(Access actor);
  TemporaryStaffPassword provisionStaff(
    Access actor, {
    required String username,
    required String name,
    required AccountRole role,
    String? groupId,
  });
  TemporaryStaffPassword resetStaffPassword(Access actor, String accountId);
  void setAccount(
    Access actor,
    String id, {
    bool? active,
    bool? approved,
    String? groupId,
  });
  void saveGroup(Access actor, StaffGroup group);
  void deleteGroup(Access actor, String groupId);
}

abstract interface class StaffChat {
  List<ChatThread> staffThreads(Access access);
  ChatThread reply(
    Access access,
    String threadId,
    String body, {
    String? replyTo,
  });
  ChatThread changeStaffMode(Access access, String threadId, ChatMode mode);
}

abstract interface class OperationsRepository {
  Prepayment startPrepayment(String bookingCode);
  Prepayment? bookingPayment(String bookingCode);
  Prepayment simulateBookingPayment(String bookingCode);
  List<Booking> requests(Access actor);
  List<CareService> manageServices(Access actor);
  void saveService(Access actor, CareService service);
  void deleteService(Access actor, String id);
  List<Prepayment> prepayments(Access actor);
  Prepayment refundPrepayment(
    Access actor,
    String reference,
    String refundReference,
  );
  StaffOverview overview(Access actor);
  Booking decideBooking(
    Access actor,
    String code, {
    required bool approve,
    String? assigneeId,
  });
  List<Appointment> appointments(Access actor);
  Appointment saveAppointment(
    Access actor,
    BookingRequest request,
    String? assigneeId, {
    String? id,
  });
  Appointment updateAppointment(
    Access actor,
    String id,
    AppointmentStatus status,
  );
  Appointment collectAppointment(
    Access actor,
    String id,
    PaymentMethod? method,
  );
  ShopSettings settings(Access actor);
  void saveSettings(Access actor, ShopSettings settings);
  List<Product> inventory(Access actor);
  void saveProduct(Access actor, Product product);
  void countStock(Access actor, String id, int stock);
  void setOpeningCost(Access actor, String id, int cost);
  void archiveProduct(Access actor, String id, bool archived);
  List<StockEntry> ledger(Access actor);
  List<Receipt> receipts(Access actor);
  Receipt saveReceipt(
    Access actor,
    String supplierId,
    List<StockLine> lines, {
    String? id,
  });
  Receipt confirmReceipt(Access actor, String id);
  List<CounterSale> sales(Access actor);
  CounterSale sell(
    Access actor,
    List<StockLine> lines,
    PaymentMethod method, {
    int discount = 0,
  });
  CounterSale returnSale(
    Access actor,
    String id,
    List<StockLine> lines, {
    required bool restock,
  });
  CounterSale cancelSale(Access actor, String id);
  List<Order> onlineOrders(Access actor);
  Order actOnOrder(
    Access actor,
    String code,
    OnlineOrderAction action, {
    String carrier = '',
    String trackingNumber = '',
  });
  List<Coupon> coupons(Access actor);
  void saveCoupon(Access actor, Coupon coupon);
  FinanceSummary finance(Access actor, DateTime from, DateTime until);
  List<BusinessRecord> records(Access actor, RecordKind kind);
  BusinessRecord saveRecord(
    Access actor,
    RecordKind kind,
    BusinessRecord record,
  );
  void deleteRecord(Access actor, RecordKind kind, String id);
}

enum OnlineOrderAction {
  confirm,
  pack,
  readyPickup,
  ship,
  updateShipping,
  complete,
  collectAndComplete,
  cancel,
}
