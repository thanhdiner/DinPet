import 'dart:convert';

import 'support/test_values.dart';

import 'package:dinpet/data/demo_credentials.dart';
import 'package:dinpet/data/java_dinpet_api.dart';
import 'package:dinpet/dinpet.dart';
import 'package:dinpet/features/booking/booking_screen.dart';
import 'package:dinpet/features/shared/dinpet_tab_shell.dart';
import 'package:dinpet/features/shared/dinpet_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('BookingScreen renders at 320px and 1280px without overflow', (
    tester,
  ) async {
    final controller = AppController.mock();
    addTearDown(controller.dispose);

    Widget build(Size size) => MediaQuery(
      data: MediaQueryData(size: size),
      child: DinPetScope(
        controller: controller,
        child: DinPetTabScope(
          onSelectRoute: (_) => true,
          child: const MaterialApp(home: BookingScreen()),
        ),
      ),
    );

    // 320px mobile
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final prev = FlutterError.onError;
    final errors = <FlutterErrorDetails>[];
    FlutterError.onError = (d) => errors.add(d);
    await tester.pumpWidget(build(const Size(320, 720)));
    await tester.pumpAndSettle();
    FlutterError.onError = prev;

    expect(find.text('Lịch hẹn'), findsOneWidget);
    expect(find.text('Lịch của tôi'), findsOneWidget);
    expect(find.text('Đặt lịch mới'), findsOneWidget);
    expect(find.text('Tra cứu mã'), findsNothing);
    expect(
      errors,
      isEmpty,
      reason: errors.map((e) => e.exceptionAsString()).join('\n'),
    );

    // 1280px desktop
    tester.view.physicalSize = const Size(1280, 900);
    FlutterError.onError = (d) => errors.add(d);
    await tester.pumpWidget(build(const Size(1280, 900)));
    await tester.pumpAndSettle();
    FlutterError.onError = prev;
    expect(errors, isEmpty);
  });

  testWidgets(
    'BookingScreen defaults to Lịch của tôi without lookup tab and form starts unselected',
    (tester) async {
      final controller = AppController.mock();
      addTearDown(controller.dispose);
      await controller.signIn(email: 'demo@dinpet.vn', password: demoPassword);

      await tester.pumpWidget(
        DinPetScope(
          controller: controller,
          child: DinPetTabScope(
            onSelectRoute: (_) => true,
            child: const MaterialApp(home: BookingScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Chỉ còn 2 tab, mặc định là Lịch của tôi (không còn Tra cứu mã).
      expect(find.widgetWithText(Tab, 'Lịch của tôi'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Đặt lịch mới'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Tra cứu mã'), findsNothing);
      expect(
        find.text('1. Chọn dịch vụ chăm sóc (chọn được nhiều)'),
        findsNothing,
      );
      expect(find.text('Bạn chưa có lịch hẹn nào'), findsOneWidget);

      // Bấm "Đặt lịch mới" -> mở form và không chọn sẵn dịch vụ nào.
      await tester.tap(find.widgetWithText(Tab, 'Đặt lịch mới'));
      await tester.pumpAndSettle();
      expect(
        find.text('1. Chọn dịch vụ chăm sóc (chọn được nhiều)'),
        findsOneWidget,
      );
      expect(find.text('Chưa chọn dịch vụ nào'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(
        find.text('Chọn ít nhất một dịch vụ để xem khung giờ trống.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Lịch của tôi supports search, status filter chips, and upcoming-first sorting',
    (tester) async {
      final controller = AppController.mock();
      addTearDown(controller.dispose);
      await controller.signIn(email: 'demo@dinpet.vn', password: demoPassword);

      final services = await controller.loadServices();
      final firstService = services.first;
      final secondService = services.length > 1 ? services[1] : firstService;
      final day1 = DateTime.now().add(const Duration(days: 1));
      final day2 = DateTime.now().add(const Duration(days: 2));
      final slots1 = await controller.loadSlots(
        date: day1,
        serviceId: firstService.id,
        serviceIds: {firstService.id},
      );
      final slots2 = await controller.loadSlots(
        date: day2,
        serviceId: secondService.id,
        serviceIds: {secondService.id},
      );
      final open1 = slots1.firstWhere((s) => s.state == SlotState.open);
      final open2 = slots2.firstWhere((s) => s.state == SlotState.open);

      final bSoon = await controller.book(
        BookingRequest(
          name: 'Khách test',
          phone: '0900000001',
          petName: 'Mochi',
          species: 'Mèo',
          time: open1.time,
          serviceIds: {firstService.id},
        ),
      );
      final bLater = await controller.book(
        BookingRequest(
          name: 'Khách test',
          phone: '0900000001',
          petName: 'Bông',
          species: 'Chó',
          time: open2.time,
          serviceIds: {secondService.id},
        ),
      );

      await tester.pumpWidget(
        DinPetScope(
          controller: controller,
          child: DinPetTabScope(
            onSelectRoute: (_) => true,
            child: const MaterialApp(home: BookingScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Hiển thị thanh tìm kiếm và đủ 5 chip lọc.
      expect(find.widgetWithText(ChoiceChip, 'Tất cả'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Đang giữ chỗ'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Đã xác nhận'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Đã huỷ'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Đã xong'), findsOneWidget);

      // Lịch sắp tới gần hơn (Mochi) phải xếp trước (Bông).
      final mochiY = tester.getTopLeft(find.textContaining('Mochi')).dy;
      final bongY = tester.getTopLeft(find.textContaining('Bông')).dy;
      expect(mochiY, lessThan(bongY));

      // Tìm theo tên thú cưng.
      await tester.enterText(find.byType(TextField), 'Bông');
      await tester.pumpAndSettle();
      expect(find.text('Bông (Chó)'), findsOneWidget);
      expect(find.text('Mochi (Mèo)'), findsNothing);

      // Tìm theo mã hẹn (hỗ trợ cả dấu #).
      await tester.enterText(find.byType(TextField), '#${bSoon.code}');
      await tester.pumpAndSettle();
      expect(find.text('Mochi (Mèo)'), findsOneWidget);
      expect(find.text('Mã: ${bLater.code}'), findsNothing);

      // Tìm theo tên dịch vụ.
      await tester.enterText(find.byType(TextField), secondService.name);
      await tester.pumpAndSettle();
      expect(find.text('Bông (Chó)'), findsOneWidget);

      // Xoá từ khoá và lọc trạng thái "Đã xong" -> hiện empty state có nút Xoá bộ lọc.
      await tester.tap(find.byTooltip('Xoá từ khoá'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Đã xong'));
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy lịch hẹn phù hợp'), findsOneWidget);
      await tester.tap(find.text('Xoá bộ lọc'));
      await tester.pumpAndSettle();
      expect(find.text('Mochi (Mèo)'), findsOneWidget);
      expect(find.text('Bông (Chó)'), findsOneWidget);
    },
  );

  test('DinPetTabShell maps booking routes to the right sub-tab intent', () {
    expect(
      DinPetTabShell.bookingTabForRoute(AppRoutes.booking),
      BookingScreen.myBookingsTabIndex,
    );
    expect(
      DinPetTabShell.bookingTabForRoute(AppRoutes.bookingNew),
      BookingScreen.newBookingTabIndex,
    );
  });

  testWidgets(
    'showDinPetToast auto-avoids bottom nav inside DinPetTabScope and adapts to keyboard',
    (tester) async {
      Future<void> trigger(double keyboardHeight) async {
        await tester.pumpWidget(
          DinPetTabScope(
            key: ValueKey(keyboardHeight),
            onSelectRoute: (_) => true,
            child: MaterialApp(
              home: Builder(
                builder: (ctx) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(
                    viewInsets: EdgeInsets.only(bottom: keyboardHeight),
                  ),
                  child: Builder(
                    builder: (innerCtx) => Scaffold(
                      body: TextButton(
                        onPressed: () {
                          showDinPetToast(innerCtx, 'First');
                          showDinPetToast(innerCtx, 'Latest');
                        },
                        child: const Text('Show'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Show'));
        await tester.pumpAndSettle();
      }

      // Closed keyboard -> margin 92 clears floating bottom nav
      await trigger(0);
      expect(find.text('First'), findsNothing);
      expect(find.text('Latest'), findsOneWidget);
      var snack = tester.widget<SnackBar>(find.byType(SnackBar));
      expect((snack.margin as EdgeInsets).bottom, 92);

      // Open keyboard -> margin 16 sits cleanly above keyboard without double-padding
      await trigger(280);
      snack = tester.widget<SnackBar>(find.byType(SnackBar));
      expect((snack.margin as EdgeInsets).bottom, 16);
    },
  );

  test(
    'JavaDinPetApi.cancelBooking sends CSRF + id and parses DECLINED status',
    () async {
      final customerCsrf = newTestValue();
      String? postedBody;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/api/flutter/session')) {
          return http.Response(
            jsonEncode({
              'customerCsrf': customerCsrf,
              'staffCsrf': newTestValue(),
              'sepaySandbox': false,
              'aiFixture': false,
            }),
            200,
            headers: {'content-type': 'application/json;charset=UTF-8'},
          );
        }
        if (request.url.path.endsWith('/api/flutter/bookings/cancel')) {
          postedBody = request.body;
          return http.Response(
            jsonEncode({
              'id': 15,
              'petName': 'Mochi',
              'species': 'Mèo',
              'status': {
                'status': 'DECLINED',
                'time': '2026-12-25T08:30:00',
                'services': ['Tắm spa'],
              },
            }),
            200,
            headers: {'content-type': 'application/json;charset=UTF-8'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = JavaDinPetApi(
        Uri.parse('https://api.dinpawly.tech'),
        client: client,
      );
      final cancelled = await api.cancelBooking('15');
      expect(postedBody, contains('csrfToken=$customerCsrf'));
      expect(postedBody, contains('id=15'));
      expect(cancelled.code, '15');
      expect(cancelled.status, BookingStatus.rejected);
    },
  );
}
