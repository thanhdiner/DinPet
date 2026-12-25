import 'package:dinpet/data/demo_credentials.dart';
import 'package:dinpet/dinpet.dart';
import 'package:dinpet/features/home/home_screen.dart';
import 'package:dinpet/features/shared/dinpet_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'HomeScreen hides activity footer when no booking or order exists',
    (tester) async {
      final controller = AppController.mock();
      addTearDown(controller.dispose);
      await controller.signIn(email: 'demo@dinpet.vn', password: demoPassword);

      await tester.pumpWidget(
        DinPetScope(
          controller: controller,
          child: DinPetTabScope(
            onSelectRoute: (_) => true,
            child: const MaterialApp(home: HomeScreen()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Tra cứu đơn'), findsNothing);
      expect(find.textContaining('Chào '), findsNothing);
      expect(find.text('Lịch hẹn sắp tới'), findsNothing);
      expect(find.text('Đơn gần nhất'), findsNothing);
    },
  );

  testWidgets(
    'HomeScreen shows upcoming booking and latest order and navigates properly',
    (tester) async {
      final controller = AppController.mock();
      addTearDown(controller.dispose);
      await controller.signIn(email: 'demo@dinpet.vn', password: demoPassword);

      final services = await controller.loadServices();
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final slots = await controller.loadSlots(
        date: tomorrow,
        serviceId: services.first.id,
        serviceIds: {services.first.id},
      );
      final openSlot = slots.firstWhere((s) => s.state == SlotState.open);
      await controller.book(
        BookingRequest(
          name: 'Khách test',
          phone: '0900000001',
          petName: 'Mochi',
          species: 'Mèo',
          time: openSlot.time,
          serviceIds: {services.first.id},
        ),
      );

      final products = await controller.loadProducts();
      final product = products.first;
      controller.addToCart(product);
      final order = await controller.checkout(
        const CheckoutDetails(name: 'Khách test', phone: '0900000001'),
      );

      final navigated = <String>[];
      await tester.pumpWidget(
        DinPetScope(
          controller: controller,
          child: DinPetTabScope(
            onSelectRoute: (route) {
              navigated.add(route);
              return true;
            },
            child: const MaterialApp(home: HomeScreen()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Cuộn thẳng tới cuối trang để kiểm tra cả 2 thẻ hoạt động.
      await tester.drag(find.byType(ListView).first, const Offset(0, -1800));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.drag(find.byType(ListView).first, const Offset(0, -1800));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Tra cứu đơn'), findsNothing);
      expect(find.textContaining('Chào '), findsNothing);
      expect(find.text('Lịch hẹn sắp tới'), findsOneWidget);
      expect(find.textContaining('Mochi'), findsOneWidget);
      expect(find.text('Đơn gần nhất'), findsOneWidget);
      expect(find.text('#${order.code}'), findsOneWidget);

      await tester.tap(find.text('Lịch hẹn sắp tới'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(navigated.last, AppRoutes.booking);

      await tester.tap(find.text('Đơn gần nhất'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(navigated.last, AppRoutes.orders);
    },
  );
}
