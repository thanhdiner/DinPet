import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'support/test_values.dart';

import 'package:dinpet/data/java_credentials.dart';
import 'package:dinpet/data/java_dinpet_api.dart';
import 'package:dinpet/dinpet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart' show XFile;

const runFixture = bool.fromEnvironment('DINPET_RUN_JAVA_E2E');
const base = 'http://127.0.0.1:18088';
final fixturePassword = Platform.environment['DINPET_FIXTURE_PASSWORD'] ?? '';
const fixtureOutbox = String.fromEnvironment('DINPET_FIXTURE_OUTBOX');

Future<String> fixtureMailToken(String email, String route) async {
  final outbox = Directory(fixtureOutbox);
  await for (final entry in outbox.list()) {
    if (entry is! File || !entry.path.endsWith('.eml')) continue;
    final message = await entry.readAsString();
    if (!RegExp(
      '^To: ${RegExp.escape(email)}\\r?\$',
      multiLine: true,
    ).hasMatch(message)) {
      continue;
    }
    final decoded = message
        .replaceAll(RegExp(r'=\r?\n'), '')
        .replaceAll('=3D', '=');
    final match = RegExp('${RegExp.escape(route)}\\?token=([A-Za-z0-9_-]+)')
        .firstMatch(decoded);
    if (match != null) return match[1]!;
  }
  throw StateError('Không tìm thấy liên kết trong outbox cục bộ của fixture.');
}

Future<List<BookingSlot>> availableFixtureSlots(
  JavaDinPetApi api,
  Set<String> services, {
  required int daysAhead,
  required int count,
}) async {
  for (var offset = daysAhead; offset < daysAhead + 7; offset++) {
    final slots = await api.slots(
      DateTime.now().add(Duration(days: offset)),
      services,
    );
    final open = slots.where((slot) => slot.state == SlotState.open).toList();
    if (open.length >= count) return open;
  }
  throw StateError('Fixture thiếu giờ trống cho ca kiểm thử đặt lịch.');
}

void main() {
  if (runFixture && fixturePassword.isEmpty) {
    throw StateError(
      'Set DINPET_FIXTURE_PASSWORD for the isolated Java fixture.',
    );
  }
  test('Java fixture: xác minh email, đổi mật khẩu bằng token một lần và vô hiệu tài khoản', () async {
    final api = JavaDinPetApi(Uri.parse(base));
    final app = AppController.mock(java: api);
    addTearDown(app.dispose);
    expect((await api.session()).sepaySandbox, isTrue);
    final email =
        'auth-token-${DateTime.now().microsecondsSinceEpoch}@example.test';
    final account = await api.registerCustomer(
      'Khách token fixture',
      email,
      fixturePassword,
    );
    await app.requestAuthLink(email, AuthLinkPurpose.verifyEmail);
    final verification = await fixtureMailToken(
      email,
      '/tai-khoan/xac-minh-email',
    );
    await app.redeemAuthLink(verification, AuthLinkPurpose.verifyEmail);
    expect(app.customer?.verified, isTrue);
    await app.signOut();
    await app.requestAuthLink(email, AuthLinkPurpose.resetPassword);
    final reset = await fixtureMailToken(email, '/tai-khoan/dat-lai-mat-khau');
    final newPassword = newTestPassword();
    await app.redeemAuthLink(
      reset,
      AuthLinkPurpose.resetPassword,
      password: newPassword,
    );
    await expectLater(
      app.redeemAuthLink(
        reset,
        AuthLinkPurpose.resetPassword,
        password: fixturePassword,
      ),
      throwsA(isA<AppException>()),
    );
    await expectLater(
      api.signIn(email, fixturePassword, staff: false),
      throwsA(isA<AppException>()),
    );
    expect((await api.signIn(email, newPassword, staff: false)).id, account.id);
    await expectLater(
      app.deactivateJavaCustomer(fixturePassword),
      throwsA(isA<AppException>()),
    );
    expect(app.customer?.id, account.id);
    await app.deactivateJavaCustomer(newPassword);
    expect(app.customer, isNull);
    await expectLater(
      api.signIn(email, newPassword, staff: false),
      throwsA(isA<AppException>()),
    );
  }, skip: !runFixture || fixtureOutbox.isEmpty);

  test(
    'Java fixture: đặt lịch sau đăng xuất nhân viên và đổi session ở tab khác',
    () async {
      final transport = createJavaClient();
      final api = JavaDinPetApi(Uri.parse(base), client: transport);
      final otherTab = JavaDinPetApi(Uri.parse(base), client: transport);
      addTearDown(transport.close);
      expect(
        (await api.signIn('fixture_admin', fixturePassword, staff: true)).role,
        AccountRole.admin,
      );
      expect(api.currentSession?.staff, isNotNull);
      await api.signOut(staff: true);
      final guestSession = api.currentSession!;
      expect(guestSession.staff, isNull);
      expect(guestSession.customer, isNull);

      final service = (await api.services()).first;
      final slots = await availableFixtureSlots(
        api,
        {service.id},
        daysAhead: 5,
        count: 2,
      );
      final stamp = DateTime.now().microsecondsSinceEpoch;
      BookingRequest request(BookingSlot slot, String pet) => BookingRequest(
        name: 'Khách lịch fixture',
        phone: '0901234567',
        petName: '$pet $stamp',
        species: 'Mèo',
        time: slot.time,
        serviceIds: {service.id},
      );
      final guest = await api.book(request(slots.first, 'Miu khách'));
      expect(await otherTab.lookupBooking(guest.code), isNotNull);

      final owner = await otherTab.registerCustomer(
        'Khách lịch fixture',
        'booking-session-$stamp@example.test',
        fixturePassword,
      );
      expect(
        otherTab.currentSession!.customerCsrf,
        isNot(guestSession.customerCsrf),
      );
      expect(api.currentSession!.customer, isNull);
      final rejected = await transport.post(
        Uri.parse('$base/dat-lich'),
        body: {'csrfToken': guestSession.customerCsrf},
      );
      expect(rejected.statusCode, 403);
      final mine = await api.book(request(slots.last, 'Miu tài khoản'));
      expect(api.currentSession?.customer?.id, owner.id);
      expect(
        (await api.bookings()).map((booking) => booking.request.petName),
        contains(mine.request.petName),
      );
      final tracked = (await api.lookupBooking(mine.code))!;
      expect(tracked.request.species, 'Mèo');
      expect(tracked.serviceName, service.name);
      await api.signIn('fixture_admin', fixturePassword, staff: true);
      await api.signOut(staff: true);
      expect(api.currentSession?.staff, isNull);
      expect(api.currentSession?.customer?.id, owner.id);
      final stranger = JavaDinPetApi(Uri.parse(base));
      addTearDown(stranger.close);
      expect(await stranger.lookupBooking(mine.code), isNull);
      expect(
        await stranger
            .bookingEvents(JavaBookingStream.guestTracking, code: mine.code)
            .isEmpty
            .timeout(const Duration(seconds: 7)),
        isTrue,
      );
    },
    skip: !runFixture,
  );

  test(
    'Java fixture: tra mã lịch trả tên thú cưng, loài và các dịch vụ từ DB',
    () async {
      final api = JavaDinPetApi(Uri.parse(base));
      final other = JavaDinPetApi(Uri.parse(base));
      addTearDown(api.close);
      addTearDown(other.close);
      final services = (await api.services()).take(2).toList();
      final ids = services.map((service) => service.id).toSet();
      expect(ids, hasLength(2));
      final slots = await availableFixtureSlots(
        api,
        ids,
        daysAhead: 6,
        count: 1,
      );
      final slot = slots.first;
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final name = 'Miu tra cứu $stamp';
      final created = await api.book(
        BookingRequest(
          name: 'Khách lịch fixture',
          phone: '0901234567',
          petName: '  $name  ',
          species: '  Mèo  ',
          time: slot.time,
          serviceIds: ids,
        ),
      );
      final tracked = (await other.lookupBooking(' ${created.code} '))!;
      expect(tracked.request.petName, name);
      expect(tracked.request.species, 'Mèo');
      expect(
        tracked.serviceName.split(' · '),
        unorderedEquals(services.map((service) => service.name)),
      );
      expect(tracked.request.name, isEmpty);
      expect(tracked.request.phone, isEmpty);
      expect(
        await other
            .bookingEvents(JavaBookingStream.guestTracking, code: created.code)
            .first
            .timeout(const Duration(seconds: 7)),
        'connected',
      );
      final legacy = await http.get(
        Uri.parse('$base/tra-cuu')
            .replace(queryParameters: {'code': created.code}),
      );
      expect(legacy.statusCode, 200);
      expect(legacy.headers['content-type'], startsWith('text/html'));
    },
    skip: !runFixture,
  );

  test(
    'Java fixture: tài liệu RAG, quyền quản trị và trả lời chat thử',
    () async {
      final admin = JavaDinPetApi(Uri.parse(base));
      final guest = JavaDinPetApi(Uri.parse(base));
      addTearDown(admin.close);
      addTearDown(guest.close);
      expect(
        (await admin.signIn(
          'fixture_admin',
          fixturePassword,
          staff: true,
        )).role,
        AccountRole.admin,
      );
      expect((await guest.session()).aiFixture, isTrue);
      await expectLater(guest.ragDocuments(), throwsA(isA<AppException>()));
      final configuration = await admin.aiConfiguration();
      expect(configuration.keys, isNot(contains('apiKey')));
      expect(configuration.keys, isNot(contains('systemPrompt')));
      final keyword = 'ragfixture${DateTime.now().microsecondsSinceEpoch}';
      final excerpt = 'Chính sách đổi hàng dùng dữ liệu thử $keyword.';
      await admin.saveRagDocument(
        title: keyword,
        keywords: keyword,
        file: JavaUpload(
          Uint8List.fromList(utf8.encode(excerpt)),
          'fixture.txt',
        ),
      );
      await admin.saveRagDocument(
        title: 'Ẩn $keyword',
        keywords: keyword,
        content: 'Đoạn tài liệu đã tắt $keyword',
        active: false,
      );
      final documents = await admin.ragDocuments();
      final document = documents.singleWhere(
        (item) => item['title'] == keyword,
      );
      expect(document['sourceFile'], 'fixture.txt');
      final inactive = documents.singleWhere(
        (item) => item['title'] == 'Ẩn $keyword',
      );
      addTearDown(() async {
        await admin.deleteRagDocument('${document['id']}');
        await admin.deleteRagDocument('${inactive['id']}');
      });
      await guest.chatState();
      await guest.changePublicChatMode(ChatMode.ai);
      await guest.sendChatMessage(keyword);
      await guest.processChatAi();
      final messages = (await guest.chatState())['messages'] as List;
      final answer = messages.singleWhere((item) => item['senderType'] == 'AI');
      expect(answer['content'], contains(excerpt));
      expect(answer['content'], isNot(contains('tài liệu đã tắt')));
      expect((await guest.processChatAi())['skipped'], isTrue);
    },
    skip: !runFixture,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'Java fixture: hóa đơn Spa, thanh toán mô phỏng và đối soát hoàn',
    () async {
      final admin = JavaDinPetApi(Uri.parse(base));
      final customer = JavaDinPetApi(Uri.parse(base));
      final guest = JavaDinPetApi(Uri.parse(base));
      final care = JavaDinPetApi(Uri.parse(base));
      addTearDown(admin.close);
      addTearDown(customer.close);
      addTearDown(guest.close);
      addTearDown(care.close);
      expect(
        (await admin.signIn(
          'fixture_admin',
          fixturePassword,
          staff: true,
        )).role,
        AccountRole.admin,
      );
      expect((await customer.session()).sepaySandbox, isTrue);
      final stamp = DateTime.now().microsecondsSinceEpoch;
      await customer.registerCustomer(
        'Khách Spa fixture',
        'spa-$stamp@example.test',
        fixturePassword,
      );
      final service = (await customer.services()).firstWhere(
        (item) => item.price > 0,
      );
      final slots = await customer.slots(
        DateTime.now().add(const Duration(days: 3)),
        {service.id},
      );
      final slot = slots.firstWhere((item) => item.state == SlotState.open);
      final petName = 'Spa $stamp';
      final created = await customer.book(
        BookingRequest(
          name: 'Khách Spa fixture',
          phone: '0901234567',
          petName: petName,
          species: 'Mèo',
          time: slot.time,
          serviceIds: {service.id},
        ),
      );
      final id = (await customer.bookings())
          .singleWhere((item) => item.request.petName == petName)
          .code;
      await expectLater(
        guest.spaBill(requestId: id),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        guest.spaBill(code: created.code),
        throwsA(isA<AppException>()),
      );
      final bill = await customer.spaBill(requestId: id);
      expect(bill.amount, service.price);
      expect(bill.canStart, isTrue);
      expect(bill.paid, isFalse);
      final started = await customer.startSpaSandbox(requestId: id);
      final reference = started.reference!;
      expect(started.expiresAt, isNotNull);
      expect(
        (await customer.startSpaSandbox(requestId: id)).reference,
        reference,
      );
      await expectLater(
        customer.confirmSpaSandbox(
          '00000000000000000000000000000000',
          requestId: id,
        ),
        throwsA(isA<AppException>()),
      );
      expect(
        (await customer.confirmSpaSandbox(reference, requestId: id)).paid,
        isTrue,
      );
      expect(
        (await customer.confirmSpaSandbox(reference, requestId: id)).paid,
        isTrue,
      );
      await expectLater(
        customer.confirmSpaSandbox(
          '00000000000000000000000000000000',
          requestId: id,
        ),
        throwsA(isA<AppException>()),
      );
      expect(await customer.bookingPaid(requestId: id), isTrue);
      await admin.submitStaffAction(JavaStaffAction.bookingRequest, {
        'action': 'decline',
        'id': id,
      });
      expect((await customer.spaBill(requestId: id)).refundDue, service.price);
      await care.signIn('fixture_care', fixturePassword, staff: true);
      final refundRef = 'FIXTURE-$stamp';
      await expectLater(
        care.recordSpaSandboxRefund(reference, refundRef),
        throwsA(isA<AppException>()),
      );
      await admin.recordSpaSandboxRefund(reference, refundRef);
      final refunded = await customer.spaBill(requestId: id);
      expect(refunded.refundDue, 0);
      expect(refunded.refunded, service.price);
      final guestBooking = await guest.book(
        BookingRequest(
          name: 'Khách vãng lai fixture',
          phone: '0901234567',
          petName: 'Spa vãng lai $stamp',
          species: 'Mèo',
          time: slot.time,
          serviceIds: {service.id},
        ),
      );
      final guestBill = await guest.startSpaSandbox(code: guestBooking.code);
      expect(guestBill.amount, service.price);
      final missingCsrf = await http.post(
        Uri.parse('$base/api/flutter/spa-sandbox/confirm'),
        body: {'code': guestBooking.code, 'reference': guestBill.reference!},
      );
      expect(missingCsrf.statusCode, 403);
      expect(
        (await guest.confirmSpaSandbox(
          guestBill.reference!,
          code: guestBooking.code,
        )).paid,
        isTrue,
      );
      final report = await admin.staffFinance(
        from: DateTime.now(),
        to: DateTime.now(),
      );
      expect(report['spaReport'], isA<Map>());
      expect((report['retailReport'] as Map).keys, contains('refunds'));
      final today = DateTime.now().toIso8601String().split('T').first;
      final financeCsv = await admin.exportStaff(
        JavaStaffExport.finance,
        JavaExportFormat.csv,
        filters: {'period': 'custom', 'from': today, 'to': today},
      );
      expect(utf8.decode(financeCsv), contains('Doanh thu sau hoàn'));
      expect(
        await admin.exportStaff(
          JavaStaffExport.prepayments,
          JavaExportFormat.csv,
        ),
        isNotNull,
      );
    },
    skip: !runFixture,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'Java fixture: hai biến thể, giữ tồn và giá lưu từ server',
    () async {
      final api = JavaDinPetApi(Uri.parse(base));
      final app = AppController.mock(java: api);
      addTearDown(app.dispose);
      expect(
        (await api.signIn('fixture_admin', fixturePassword, staff: true)).role,
        AccountRole.admin,
      );
      final baseProduct = (await api.products()).firstWhere(
        (item) => item.sku == 'DP-DGT-250',
      );
      expect((await api.session()).sepaySandbox, isTrue);
      final existing = await api.variants(baseProduct.id);
      for (final fixture in [
        (
          label: 'Fixture 500g',
          sku: 'FIXTURE-500G',
          price: '89000',
          stock: '10',
        ),
        (
          label: 'Fixture 1.5kg',
          sku: 'FIXTURE-1500G',
          price: '184000',
          stock: '5',
        ),
      ]) {
        final ids = existing
            .where((item) => item.sku == fixture.sku)
            .map((item) => item.variantId);
        await api.submitStaffAction(JavaStaffAction.productVariant, {
          'productId': baseProduct.id,
          if (ids.isNotEmpty) 'variantId': ids.first!,
          'label': fixture.label,
          'variantSku': fixture.sku,
          'variantPrice': fixture.price,
          'variantStock': fixture.stock,
        });
      }

      await api.signOut(staff: true);
      final variants = await app.loadVariants(baseProduct.id);
      final small = variants.firstWhere((item) => item.sku == 'FIXTURE-500G');
      final large = variants.firstWhere((item) => item.sku == 'FIXTURE-1500G');
      expect([small.price, large.price], [89000, 184000]);
      expect([small.stock, large.stock], [10, 5]);
      expect(small.cartKey, isNot(large.cartKey));

      final stamp = DateTime.now().microsecondsSinceEpoch;
      await api.registerCustomer(
        'Khách biến thể fixture',
        'variants-$stamp@example.test',
        fixturePassword,
      );
      const details = CheckoutDetails(
        name: 'Khách biến thể fixture',
        phone: '0901234567',
      );
      final forged = Product(
        id: large.id,
        variantId: large.variantId,
        name: large.name,
        categoryId: large.categoryId,
        price: 1,
        stock: 999,
      );
      await expectLater(
        api.checkout(details, [CartLine(small, 1), CartLine(forged, 6)]),
        throwsA(isA<AppException>()),
      );
      expect(
        (await api.variants(baseProduct.id))
            .firstWhere((item) => item.sku == small.sku)
            .stock,
        10,
      );
      await app.addVariantToCart(baseProduct.id, small.variantId!, quantity: 3);
      await app.addVariantToCart(baseProduct.id, large.variantId!, quantity: 1);
      expect(app.cartTotal, 451000);
      app.addToCart(forged);
      expect(app.cart, hasLength(2));
      final order = await app.checkout(details);
      expect(order.total, 635000);
      expect(
        {for (final line in order.lines) line.variantId: line.unitPrice},
        {small.variantId: 89000, large.variantId: 184000},
      );
      expect(
        {for (final line in order.lines) line.variantId: line.quantity},
        {small.variantId: 3, large.variantId: 2},
      );
      final reserved = await api.variants(baseProduct.id);
      expect(reserved.firstWhere((item) => item.sku == small.sku).stock, 7);
      expect(reserved.firstWhere((item) => item.sku == large.sku).stock, 3);
      final saved = await app.loadJavaOrderDetails(order.code);
      expect(
        (saved?['items'] as List)
            .map((item) => item['variantId'].toString())
            .toSet(),
        {small.variantId, large.variantId},
      );
      await app.cancelJavaOrder(order.code);
      final restored = await api.variants(baseProduct.id);
      expect(restored.firstWhere((item) => item.sku == small.sku).stock, 10);
      expect(restored.firstWhere((item) => item.sku == large.sku).stock, 5);
      expect((await api.session()).sepaySandbox, isTrue);
      final sandboxOrder = await api.checkout(
        const CheckoutDetails(
          name: 'Khách sandbox',
          phone: '0901234567',
          paymentMethod: PaymentMethod.sepay,
        ),
        [CartLine(large, 1)],
        sandbox: true,
      );
      expect(sandboxOrder.total, 184000);
      final paid = await api.confirmSandboxOrder(sandboxOrder.code);
      expect(paid['paymentStatus'], 'PAID');
    },
    skip: !runFixture,
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'Java fixture: hồ sơ, tuỳ chọn, ảnh và chat khách/nhân viên',
    () async {
      final api = JavaDinPetApi(Uri.parse(base));
      addTearDown(api.close);
      expect(
        (await api.signIn('fixture_admin', fixturePassword, staff: true)).role,
        AccountRole.admin,
      );
      final stamp = DateTime.now().microsecondsSinceEpoch;
      await api.registerCustomer(
        'Khách hình ảnh',
        'media-$stamp@example.test',
        fixturePassword,
      );
      final image = await JavaImage.fromPicker(
        XFile.fromData(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAD0lEQVR4nGNg+M8AQhAKABvyA/1tVLjHAAAAAElFTkSuQmCC',
          ),
          path: 'fixture.png',
          name: 'fixture.png',
        ),
      );
      await expectLater(
        JavaImage.fromPicker(XFile.fromData(Uint8List(16), path: 'fake.png')),
        throwsA(isA<AppException>()),
      );
      final after = await api.saveCustomerProfile(
        'Khách hồ sơ',
        '0901234567',
        'Địa chỉ fixture',
      );
      expect(after.phone, '0901234567');
      final prefs = await api.saveCustomerPreferences(
        bookingEmail: false,
        orderEmail: false,
        theme: 'dark',
      );
      expect(prefs['themePreference'], 'dark');
      expect((await api.customerNotifications())['loggedIn'], isTrue);
      expect(await api.markNotificationsRead(), 0);
      final avatar = await api.uploadAvatar(image);
      expect(
        (await http.get(Uri.parse(avatar))).headers['content-type'],
        startsWith('image/'),
      );
      await api.removeAvatar();

      final product = (await api.products()).firstWhere(
        (item) => item.sku == 'DP-LC-01',
      );
      final previousMedia =
          (await api.productDetails(product.id))?['images'] as List;
      await api.uploadProductImage(product.id, image);
      final media = (await api.productDetails(product.id))?['images'] as List;
      final added = Uri.parse(
        media.firstWhere((path) => !previousMedia.contains(path)) as String,
      );
      expect(
        (await http.get(Uri.parse(base).resolveUri(added))).statusCode,
        200,
      );
      await api.submitStaffAction(JavaStaffAction.productMedia, {
        'operation': 'delete',
        'productId': product.id,
        'mediaId': added.queryParameters['mediaId']!,
      });
      final review = await api.submitReview(
        product.id,
        5,
        'Ảnh fixture',
        'Kiểm tra ảnh đính kèm.',
        images: [image],
      );
      final reviewImageId = (review['imageIds'] as List).single;
      expect(await api.reviewImage('$reviewImageId'), isNotEmpty);
      final updatedReview = await api.submitReview(
        product.id,
        5,
        'Ảnh fixture',
        'Gỡ ảnh đã lưu.',
        keepImageIds: {},
      );
      expect(updatedReview['imageIds'], isEmpty);

      final initial = await api.chatState();
      await api.changePublicChatMode(ChatMode.staff);
      final sent = await api.sendChatMessage(
        'Tin nhắn fixture $stamp',
        images: [image],
      );
      final chatImageId = (sent['imageIds'] as List).single;
      final thread = await api.chatState();
      expect(thread['sessionId'], initial['sessionId']);
      expect(await api.chatImage('$chatImageId'), isNotEmpty);
      final stranger = JavaDinPetApi(Uri.parse(base));
      addTearDown(stranger.close);
      await expectLater(
        stranger.chatImage('$chatImageId'),
        throwsA(isA<AppException>()),
      );
      final reply = await api.replyStaffChat(
        '${thread['sessionId']}',
        'Phản hồi fixture',
        replyToId: '${sent['messageId']}',
      );
      expect(reply['mode'], 'STAFF');
      expect((await api.staffChatSessions())['sessions'], isNotEmpty);
      expect((await api.chatState())['messages'], isNotEmpty);
      expect((await api.chatTyping())['ok'], isTrue);
      final closed = await api.endStaffChat(
        '${thread['sessionId']}',
        close: true,
      );
      expect(closed['mode'], 'CLOSED');
      await api.deactivateCustomer(fixturePassword);
      final logout = await api.session();
      expect(logout.customer, isNull);
      expect(logout.staff?.role, AccountRole.admin);
    },
    skip: !runFixture,
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test(
    'Java fixture: CORS chính xác và checkout cần CSRF',
    () async {
      final route = Uri.parse('$base/api/flutter/session');
      final allowed = await http.get(
        route,
        headers: {'Origin': 'http://127.0.0.1:7357'},
      );
      expect(allowed.statusCode, 200);
      expect(
        allowed.headers['access-control-allow-origin'],
        'http://127.0.0.1:7357',
      );
      expect(allowed.headers['access-control-allow-credentials'], 'true');
      final other = await http.get(
        route,
        headers: {'Origin': 'http://localhost:7358'},
      );
      expect(other.headers['access-control-allow-origin'], isNull);
      final checkout = await http.post(
        Uri.parse('$base/api/flutter/checkout'),
        body: {'fulfillmentType': 'PICKUP', 'paymentMethod': 'PAY_AT_STORE'},
      );
      expect(checkout.statusCode, 403);
    },
    skip: !runFixture,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'Java fixture: khách, giỏ, đơn, lịch, review, nhân viên và kho',
    () async {
      final api = JavaDinPetApi(Uri.parse(base));
      addTearDown(api.close);
      expect(
        (await api.signIn(
          'fixture_care',
          fixturePassword,
          staff: true,
        )).username,
        'fixture_care',
      );
      await api.signOut(staff: true);
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final email = 'dinpet-fixture-$stamp@example.test';
      expect((await api.session()).customer, isNull);
      final guest = await api.products();
      final product = guest.firstWhere((item) => item.stock > 1);
      expect((await api.productDetails(product.id))?['sku'], product.sku);
      expect(await api.categories(), isNotEmpty);

      await expectLater(
        api.staffData(JavaStaffData.inventory),
        throwsA(isA<AppException>()),
      );
      final customer = await api.registerCustomer(
        'Khách API Test',
        email,
        fixturePassword,
      );
      expect(customer.email, email);
      final contact = await api.sendContact(
        ContactMessage(
          name: 'Khách API Test',
          phone: '0901234567',
          email: email,
          body: 'Liên hệ fixture $stamp',
        ),
      );
      expect(contact, contains('lời nhắn'));
      expect(
        (await api.updateName('Tên API Test', staff: false)).name,
        'Tên API Test',
      );
      final newPassword = newTestPassword();
      expect(
        (await api.changePassword(
          fixturePassword,
          newPassword,
          staff: false,
        )).id,
        customer.id,
      );
      await api.signOut(staff: false);
      expect(
        (await api.signIn(email, newPassword, staff: false)).id,
        customer.id,
      );
      await api.requestAuthLink(
        email,
        AuthLinkPurpose.verifyEmail,
        staff: false,
      );

      final order = await api.checkout(
        const CheckoutDetails(name: 'Khách API Test', phone: '0901234567'),
        [CartLine(product, 1)],
      );
      expect(order.total, greaterThan(0));
      expect(order.payment, PaymentStatus.pending);
      expect(
        (await api.orders()).map((item) => item.code),
        contains(order.code),
      );
      expect((await api.orderDetail(order.code))?['items'], isNotEmpty);
      expect(
        (await api.lookupOrder(order.code, '0901234567'))?.code,
        order.code,
      );
      final stranger = JavaDinPetApi(Uri.parse(base));
      addTearDown(stranger.close);
      expect(await stranger.lookupOrder(order.code, '0900000000'), isNull);
      await api.cancelOrder(order.code);

      final review = await api.submitReview(
        product.id,
        5,
        'Kiểm thử',
        'Đánh giá từ fixture Java.',
      );
      expect(review['rating'], 5);

      final services = await api.services();
      final available = await availableFixtureSlots(
        api,
        {services.first.id},
        daysAhead: 2,
        count: 1,
      );
      final slot = available.first;
      final petName = 'Mochi $stamp';
      final events = StreamIterator(
        api.bookingEvents(JavaBookingStream.availability),
      );
      addTearDown(events.cancel);
      expect(
        await events.moveNext().timeout(const Duration(seconds: 7)),
        isTrue,
      );
      expect(events.current, 'connected');
      final changed = events.moveNext();
      final booking = await api.book(
        BookingRequest(
          name: 'Khách API Test',
          phone: '0901234567',
          petName: petName,
          species: 'Mèo',
          time: slot.time,
          serviceIds: {services.first.id},
        ),
      );
      expect(await changed.timeout(const Duration(seconds: 10)), isTrue);
      expect(events.current, 'availability');
      await events.cancel();
      expect((await api.lookupBooking(booking.code))?.holdExpiresAt, isNotNull);
      expect(
        (await api.bookings()).where((item) => item.request.petName == petName),
        isNotEmpty,
      );

      final care = await api.signIn(
        'fixture_care',
        fixturePassword,
        staff: true,
      );
      expect(care.role, AccountRole.staff);
      expect(await api.staffData(JavaStaffData.appointments), isA<Map>());
      await expectLater(
        api.exportStaff(JavaStaffExport.products, JavaExportFormat.csv),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        api.staffData(JavaStaffData.inventory),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        api.countStock(
          product.id,
          expected: product.stock,
          count: product.stock + 1,
          reason: 'Fixture',
        ),
        throwsA(isA<AppException>()),
      );

      final admin = await api.signIn(
        'fixture_admin',
        fixturePassword,
        staff: true,
      );
      expect(admin.role, AccountRole.admin);
      expect((await api.session()).customer?.id, customer.id);
      final contactRow = (await api.staffContacts(
        status: 'NEW',
        query: '$stamp',
      )).single;
      expect(contactRow['message'], 'Liên hệ fixture $stamp');
      final handled = await api.submitStaffAction(JavaStaffAction.contact, {
        'id': '${contactRow['id']}',
        'status': 'CLOSED',
        'staffNote': 'Đã xử lý fixture',
      });
      expect(handled.queryParameters['saved'], '1');
      final closedContact = (await api.staffContacts(
        status: 'CLOSED',
        query: '$stamp',
      )).single;
      expect(closedContact['staffNote'], 'Đã xử lý fixture');
      expect(await api.staffData(JavaStaffData.staffAccounts), isNotEmpty);
      expect(await api.staffData(JavaStaffData.inventory), isA<Map>());
      expect(await api.staffData(JavaStaffData.bookingRequests), isA<Map>());
      expect(await api.staffData(JavaStaffData.shopSettings), isA<Map>());
      final requestId = (await api.bookings())
          .singleWhere((item) => item.request.petName == petName)
          .code;
      expect(await api.bookingPaid(requestId: requestId), isFalse);
      final history = StreamIterator(
        api.bookingEvents(JavaBookingStream.history),
      );
      addTearDown(history.cancel);
      expect(
        await history.moveNext().timeout(const Duration(seconds: 7)),
        isTrue,
      );
      expect(history.current, 'connected');
      final bookingChanged = history.moveNext();
      await api.submitStaffAction(JavaStaffAction.bookingRequest, {
        'action': 'decline',
        'id': requestId,
      });
      expect(await bookingChanged.timeout(const Duration(seconds: 10)), isTrue);
      expect(history.current, 'booking-status');
      await history.cancel();
      expect(
        (await api.lookupBooking(booking.code))?.status,
        BookingStatus.rejected,
      );
      final availableStock = (await api.product(product.id))!.stock;
      final inventory = await api.staffData(JavaStaffData.products) as Map;
      final stocked = (inventory['items'] as List).firstWhere(
        (item) => '${item['id']}' == product.id,
      );
      final stock = stocked['stock'] as int;
      expect(
        await api.countStock(
          product.id,
          expected: stock,
          count: stock + 1,
          reason: 'Kiểm kê fixture',
        ),
        isTrue,
      );
      expect((await api.product(product.id))?.stock, availableStock + 1);
      expect(
        await api.countStock(
          product.id,
          expected: stock + 1,
          count: stock,
          reason: 'Hoàn dữ liệu fixture',
        ),
        isTrue,
      );
      final supplierName = 'Nhà cung cấp $stamp';
      await api.submitStaffAction(JavaStaffAction.supplier, {
        'name': supplierName,
        'active': 'true',
      });
      final suppliers = await api.staffData(JavaStaffData.suppliers) as Map;
      final supplier = (suppliers['items'] as List).firstWhere(
        (item) => item['name'] == supplierName,
      );
      final draft = await api.submitStaffAction(JavaStaffAction.receipt, {
        'action': 'save',
        'supplier': '${supplier['id']}',
        'product': [product.id],
        'quantity': ['2'],
        'unitCost': ['40000'],
        'notes': 'Phiếu nhập fixture',
      });
      final receiptId = draft.queryParameters['id'];
      expect(receiptId, isNotNull);
      final receipts = await api.staffData(JavaStaffData.purchases) as Map;
      final receipt = (receipts['items'] as List).firstWhere(
        (item) => '${item['id']}' == receiptId,
      );
      if (stocked['averageCost'] == null) {
        await api.submitStaffAction(JavaStaffAction.openingCost, {
          'id': product.id,
          'cost': '35000',
        });
      }
      await api.submitStaffAction(JavaStaffAction.confirmReceipt, {
        'id': receiptId!,
        'revision': '${receipt['revision']}',
      });
      expect((await api.product(product.id))?.stock, availableStock + 2);

      final hex = stamp.toRadixString(16).padLeft(12, '0');
      final token = hex.substring(hex.length - 12);
      final sale = await api.submitStaffAction(JavaStaffAction.counterSale, {
        'item': ['${product.id}:${product.price}'],
        'quantity': ['1'],
        'method': 'CASH',
        'requestToken': 'c0d3cafe-0000-4000-8000-$token',
      });
      final saleId = sale.queryParameters['id'];
      expect(saleId, isNotNull);
      expect((await api.product(product.id))?.stock, availableStock + 1);
      await api.submitStaffAction(JavaStaffAction.cancelCounterSale, {
        'id': saleId!,
        'handledPayment': 'true',
        'reason': 'Hủy giao dịch giả lập',
      });
      expect((await api.product(product.id))?.stock, availableStock + 2);
      expect(await api.staffData(JavaStaffData.dashboard), isA<Map>());
      expect(await api.staffData(JavaStaffData.notifications), isA<Map>());
      final csv = await api.exportStaff(
        JavaStaffExport.products,
        JavaExportFormat.csv,
        selectedIds: {product.id},
      );
      expect(csv.take(3), [0xef, 0xbb, 0xbf]);
      final pdf = await api.exportStaff(
        JavaStaffExport.products,
        JavaExportFormat.pdf,
        selectedIds: {product.id},
      );
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
      final xlsx = await api.exportStaff(
        JavaStaffExport.products,
        JavaExportFormat.xlsx,
        selectedIds: {product.id},
      );
      expect(String.fromCharCodes(xlsx.take(2)), 'PK');
      await api.signOut(staff: true);
      expect((await api.session()).customer?.id, customer.id);
      await expectLater(
        api.staffData(JavaStaffData.staffAccounts),
        throwsA(isA<AppException>()),
      );
    },
    skip: !runFixture,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
