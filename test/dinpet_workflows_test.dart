import 'fakes/staff_contracts.dart';
import 'fakes/staff_auth.dart';
import 'fakes/staff_chat.dart';
import 'fakes/staff_dinpet_repository.dart';

import 'support/test_values.dart';

import 'package:dinpet/dinpet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2030, 3, 12, 8);
  late DateTime now;
  late StaffStoreFake repo;
  late StaffAuthFake auth;
  late Access admin, reception, care, staff;

  setUp(() {
    now = today;
    repo = StaffStoreFake(now: () => now);
    auth = StaffAuthFake();
    Access forId(String id) =>
        Access(auth.current(id), auth.group(auth.current(id)?.groupId));
    admin = forId('admin');
    reception = forId('reception');
    care = forId('care');
    staff = forId('staff');
  });

  BookingRequest request(DateTime time) => BookingRequest(
    name: 'Linh',
    phone: '0901234567',
    petName: 'Mochi',
    species: 'Mèo',
    time: time,
    serviceIds: {'wash', 'nails'},
  );

  const contact = CheckoutDetails(name: 'Linh', phone: '0901234567');

  test(
    'Hai biến thể có giá, tồn và số lượng độc lập xuyên suốt giỏ và checkout',
    () async {
      final controller = AppController(auth: auth, store: repo);
      addTearDown(controller.dispose);
      final variants = await controller.loadVariants('food');
      final small = variants.firstWhere((item) => item.variantId == 'food-sm');
      final large = variants.firstWhere((item) => item.variantId == 'food-lg');
      await controller.addVariantToCart('food', large.variantId!, quantity: 2);
      controller.addToCart(small, quantity: 3);
      expect(controller.cartTotal, 635000);
      expect(controller.cart.map((line) => line.key).toSet(), {
        small.cartKey,
        large.cartKey,
      });
      controller.setCartQuantity(large.cartKey, 3);
      expect(controller.cartTotal, 819000);
      expect(
        () => controller.setCartQuantity(large.cartKey, 6),
        throwsA(isA<AppException>()),
      );
      controller.removeFromCart(small.cartKey);
      expect(controller.cart.single.quantity, 3);
      controller.addToCart(small, quantity: 2);
      final order = await controller.checkout(contact);
      expect(order.total, 730000);
      expect(
        {for (final line in order.lines) line.variantId: line.quantity},
        {'food-sm': 2, 'food-lg': 3},
      );
      final remaining = await controller.loadVariants('food');
      expect(remaining.map((item) => item.stock), [8, 2]);
      expect((await controller.loadProduct('food'))!.stock, 10);
      repo.actOnOrder(admin, order.code, OnlineOrderAction.cancel);
      expect(
        (await controller.loadVariants('food')).map((item) => item.stock),
        [10, 5],
      );
    },
  );

  test(
    'Tài khoản do quản trị cấp phải đổi mật khẩu trước khi tác nghiệp',
    () async {
      expect(
        () => auth.provisionStaff(
          admin,
          username: 'newadmin',
          name: 'Admin mới',
          role: AccountRole.admin,
        ),
        throwsA(isA<AppException>()),
      );
      final temporary = auth.provisionStaff(
        admin,
        username: 'nhanvien2',
        name: 'Nhân viên mới',
        role: AccountRole.staff,
        groupId: 'RECEPTION',
      );
      final account = await auth.signIn(
        'nhanvien2',
        temporary.password,
        staff: true,
      );
      expect(Access(account, auth.group(account.groupId)).employee, isFalse);
      final updated = await auth.changePassword(
        account,
        temporary.password,
        newTestPassword(),
      );
      expect(
        Access(
          updated,
          auth.group(updated.groupId),
        ).allows('appointments.create'),
        isTrue,
      );
      expect(auth.permissionAudit(admin).single.targetId, account.id);
    },
  );

  test('Chat dùng mã phiên riêng và yêu cầu quyền khi phản hồi', () {
    final chat = StaffChatFake();
    final first = chat.startCustomerThread();
    final other = chat.startCustomerThread();
    final thread = chat.sendCustomerMessage(first, 'Tư vấn cắt lông');
    expect(chat.readCustomerThread(other)!.messages, isEmpty);
    expect(chat.readCustomerThread(thread.id), isNull);
    expect(
      () => chat.reply(care, thread.id, 'Chào bạn'),
      throwsA(isA<AppException>()),
    );
    final replied = chat.reply(
      reception,
      thread.id,
      'Bạn muốn đặt lúc nào?',
      replyTo: thread.messages.single.id,
    );
    expect(replied.mode, ChatMode.staff);
    expect(replied.assigneeId, 'reception');
    chat.changeStaffMode(reception, thread.id, ChatMode.closed);
    expect(
      () => chat.sendCustomerMessage(first, 'Xin chào'),
      throwsA(isA<AppException>()),
    );
  });

  test('Phân quyền theo view, phạm vi Chăm sóc và quyền Super Admin', () {
    final custom = Access(
      staff.account,
      StaffGroup(id: 'test', name: 'Thử', permissions: {'products.stock'}),
    );
    expect(custom.allows('products.stock'), isFalse);
    expect(care.allows('appointments.complete'), isTrue);
    expect(care.allows('appointments.create'), isFalse);
    expect(care.seesAppointment('care'), isTrue);
    expect(care.seesAppointment('reception'), isFalse);
    expect(admin.allows('products.archive'), isTrue);
    expect(
      () => auth.setAccount(admin, 'super', active: false),
      throwsA(isA<AppException>()),
    );
    expect(
      () => auth.setAccount(admin, 'admin', active: false),
      throwsA(isA<AppException>()),
    );
    final superAdmin = Access(auth.current('super'));
    auth.setAccount(superAdmin, 'admin', active: false);
    expect(auth.current('admin')!.active, isFalse);
  });

  test(
    'Xác minh trước duyệt nhân viên, đặt lại mật khẩu dùng token một lần',
    () async {
      final password = newTestPassword();
      final replacement = newTestPassword();
      final account = await auth.register(
        'Lan',
        'lan@example.com',
        password,
        staff: true,
        username: 'lan',
      );
      expect(
        () => auth.setAccount(admin, account.id, approved: true),
        throwsA(isA<AppException>()),
      );
      final token = auth.outbox.last.token;
      await auth.redeemAuthLink(token, AuthLinkPurpose.verifyEmail);
      await expectLater(
        auth.redeemAuthLink(token, AuthLinkPurpose.verifyEmail),
        throwsA(isA<AppException>()),
      );
      auth.setAccount(admin, account.id, approved: true);
      await auth.requestAuthLink(
        account.email,
        AuthLinkPurpose.resetPassword,
        staff: true,
      );
      await auth.redeemAuthLink(
        auth.outbox.last.token,
        AuthLinkPurpose.resetPassword,
        password: replacement,
      );
      await expectLater(
        auth.signIn('lan', password, staff: true),
        throwsA(isA<AppException>()),
      );
      expect(
        (await auth.signIn('lan', replacement, staff: true)).id,
        account.id,
      );
    },
  );

  test('Duyệt yêu cầu nhiều dịch vụ, giữ đơn giá, chặn trùng và hoàn tất theo người được giao', () async {
    final at = today.add(const Duration(hours: 2));
    final booking = await repo.book(request(at), 'customer');
    expect(booking.holdExpiresAt, today.add(const Duration(minutes: 30)));
    repo.saveService(
      admin,
      const CareService(
        id: 'wash',
        name: 'Tắm',
        price: 200000,
        durationMinutes: 60,
      ),
    );
    final approved = repo.decideBooking(
      reception,
      booking.code,
      approve: true,
      assigneeId: 'care',
    );
    final id = approved.appointmentId!;
    expect(repo.appointments(care).single.total, 160000);
    expect(
      () => repo.saveAppointment(reception, request(at), 'care'),
      throwsA(isA<AppException>()),
    );
    final next = repo.saveAppointment(
      reception,
      request(at.add(const Duration(hours: 2))),
      null,
    );
    expect(
      () => repo.updateAppointment(care, next.id, AppointmentStatus.completed),
      throwsA(isA<AppException>()),
    );
    expect(repo.overview(care).upcoming.map((a) => a.id), [id]);
    repo.updateAppointment(care, id, AppointmentStatus.completed);
    expect(
      repo.collectAppointment(reception, id, PaymentMethod.cash).payment,
      PaymentMethod.cash,
    );
    expect(repo.collectAppointment(reception, id, null).payment, isNull);
  });

  test('Giữ chỗ hết hạn, đặt cọc thử và hoàn theo đối soát', () async {
    final booking = await repo.book(
      request(today.add(const Duration(hours: 2))),
      null,
    );
    final fee = repo.startPrepayment(booking.code);
    expect(repo.startPrepayment(booking.code).reference, fee.reference);
    expect(
      repo.simulateBookingPayment(booking.code).status,
      PrepaymentStatus.paid,
    );
    now = today.add(const Duration(minutes: 31));
    expect(
      (await repo.lookupBooking(booking.code))!.status,
      BookingStatus.expired,
    );
    expect(
      repo.bookingPayment(booking.code)!.status,
      PrepaymentStatus.refundDue,
    );
    expect(
      () => repo.refundPrepayment(care, fee.reference, 'REF-01'),
      throwsA(isA<AppException>()),
    );
    expect(
      repo.refundPrepayment(reception, fee.reference, 'REF-01').refundReference,
      'REF-01',
    );
    expect(
      () => repo.refundPrepayment(reception, fee.reference, 'REF-02'),
      throwsA(isA<AppException>()),
    );
  });

  test(
    'Phiếu nhập xác nhận một lần, bán và trả/hủy kiểm tra tồn nguyên tử',
    () {
      final supplier = repo.saveRecord(
        admin,
        RecordKind.suppliers,
        BusinessRecord('', 'Nhà cung cấp'),
      );
      final receipt = repo.saveReceipt(admin, supplier.id, const [
        StockLine('food', 5, unitCost: 70000),
      ]);
      expect(repo.inventory(admin).first.stock, 15);
      repo.confirmReceipt(admin, receipt.id);
      repo.confirmReceipt(admin, receipt.id);
      expect(repo.inventory(admin).first.stock, 20);
      expect(repo.inventory(admin).first.cost, 64000);
      final sale = repo.sell(
        admin,
        const [StockLine('food', 3)],
        PaymentMethod.cash,
        discount: 10000,
      );
      expect(repo.inventory(admin).first.stock, 17);
      expect(
        () => repo.returnSale(admin, sale.id, const [
          StockLine('food', 2),
          StockLine('food', 2),
        ], restock: true),
        throwsA(isA<AppException>()),
      );
      expect(repo.inventory(admin).first.stock, 17);
      repo.returnSale(admin, sale.id, const [
        StockLine('food', 1),
      ], restock: true);
      expect(repo.inventory(admin).first.stock, 18);
      expect(
        () => repo.cancelSale(admin, sale.id),
        throwsA(isA<AppException>()),
      );
      expect(
        () => repo.sell(reception, const [
          StockLine('food', 1),
        ], PaymentMethod.cash),
        throwsA(isA<AppException>()),
      );
    },
  );

  test('Đơn SePay thử giữ tồn và hạn chế tra cứu theo số điện thoại', () async {
    final food = (await repo.product('food'))!;
    final details = CheckoutDetails(
      name: contact.name,
      phone: contact.phone,
      paymentMethod: PaymentMethod.sepay,
    );
    final first = await repo.checkout(details, [CartLine(food, 2)], 'customer');
    expect((await repo.product('food'))!.stock, 13);
    expect(await repo.lookupOrder(first.code, '0911111111'), isNull);
    expect((await repo.lookupOrder(first.code, contact.phone))!.total, 178000);
    expect(await repo.orders('other'), isEmpty);
    now = today.add(const Duration(minutes: 21));
    expect((await repo.product('food'))!.stock, 15);
    final second = await repo.checkout(details, [
      CartLine(food, 1),
    ], 'customer');
    repo.simulateOnlinePayment(second.code);
    expect(
      repo.actOnOrder(admin, second.code, OnlineOrderAction.complete).status,
      OrderStatus.completed,
    );
    expect((await repo.product('food'))!.stock, 14);
  });

  test(
    'Giỏ giữ nguyên sau thanh toán lỗi và dùng tồn hiện tại khi gửi',
    () async {
      final controller = AppController(auth: auth, store: repo);
      addTearDown(controller.dispose);
      final food = (await controller.loadProduct('food'))!;
      controller.addToCart(food, quantity: 2);
      repo.countStock(admin, food.id, 1);
      await expectLater(
        controller.checkout(contact),
        throwsA(isA<AppException>()),
      );
      expect(controller.cartCount, 2);
      controller.setCartQuantity(food.id, 1);
      expect((await controller.checkout(contact)).total, 89000);
      expect(controller.cart, isEmpty);
    },
  );
}
