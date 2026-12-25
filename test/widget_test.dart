import 'support/test_values.dart';

import 'package:dinpet/data/demo_credentials.dart';
import 'package:dinpet/dinpet.dart';
import 'package:dinpet/features/dinpet_features.dart';
import 'package:dinpet/features/shared/dinpet_ui.dart';
import 'package:dinpet/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<AppController> signedInCustomer() async {
  final controller = AppController.mock();
  addTearDown(controller.dispose);
  await controller.register(
    name: 'Widget test',
    email: 'customer@example.test',
    password: newTestPassword(),
  );
  return controller;
}

// The home carousel keeps scheduling frames even when another tab is visible.
Future<void> pumpTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('Chọn gói 1,5 kg trên màn sản phẩm giữ giá 184.000 đ trong giỏ', (
    tester,
  ) async {
    final controller = await signedInCustomer();
    await tester.pumpWidget(
      DinPetApp(
        controller: controller,
        screens: {
          AppRoutes.home: (_) => const Scaffold(),
          AppRoutes.productPattern: (_) => const ProductDetailScreen(),
        },
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed(AppRoutes.product('food'));
    await pumpTransition(tester);
    final size = find.textContaining('Gói 1.5kg');
    await Scrollable.ensureVisible(tester.element(size.first), alignment: 0.5);
    await tester.pump();
    await tester.tap(size.first);
    await pumpTransition(tester);
    expect(find.text('184.000 đ'), findsOneWidget);
    await tester.tap(find.text('Thêm giỏ'));
    await pumpTransition(tester);
    expect(controller.cart.single.variantId, 'food-lg');
    expect(controller.cartTotal, 184000);
  });

  testWidgets('Khởi động giao diện bàn giao và mở đúng chi tiết sản phẩm', (
    tester,
  ) async {
    await tester.pumpWidget(
      app.createDinPetApp(controller: await signedInCustomer()),
    );
    await pumpTransition(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed(AppRoutes.product('toy'));
    await pumpTransition(tester);
    expect(find.byType(ProductDetailScreen), findsOneWidget);
    await tester.ensureVisible(find.text('Đồ chơi cho chó').first);
    expect(find.text('Đồ chơi cho chó'), findsWidgets);
  });

  testWidgets('Route nhân viên kiểm tra phiên và quyền thay đổi trực tiếp', (
    tester,
  ) async {
    final controller = AppController.mock();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      DinPetApp(
        controller: controller,
        screens: {
          AppRoutes.home: (_) => const Scaffold(body: Text('Trang thử')),
          AppRoutes.staffLogin: (_) =>
              const Scaffold(body: Text('Đăng nhập thử')),
          AppRoutes.inventory: (_) => const Scaffold(body: Text('Kiểm kê thử')),
        },
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed(AppRoutes.inventory);
    await pumpTransition(tester);
    expect(find.text('Đăng nhập thử'), findsOneWidget);

    await controller.signIn(
      email: 'chamsoc',
      password: demoPassword,
      staff: true,
    );
    await pumpTransition(tester);
    expect(find.text('Bạn không có quyền truy cập.'), findsOneWidget);

    await controller.signIn(
      email: 'admin',
      password: demoPassword,
      staff: true,
    );
    await pumpTransition(tester);
    expect(find.text('Kiểm kê thử'), findsOneWidget);
  });

  testWidgets('Floating navbar chuyển cả 5 tab mượt trên mobile hẹp 320px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      app.createDinPetApp(controller: await signedInCustomer()),
    );
    await pumpTransition(tester);
    expect(find.byType(HomeScreen), findsOneWidget);

    Finder navTab(String label) => find.descendant(
      of: find.byType(DinPetPersistentNavBar),
      matching: find.byTooltip(label),
    );

    await tester.tap(navTab('Sản phẩm'));
    await pumpTransition(tester);
    expect(find.byType(ProductsScreen), findsOneWidget);

    await tester.tap(navTab('Lịch hẹn'));
    await pumpTransition(tester);
    expect(find.byType(BookingScreen), findsOneWidget);

    await tester.tap(navTab('Đơn hàng'));
    await pumpTransition(tester);
    expect(find.byType(OrdersScreen), findsOneWidget);

    await tester.tap(navTab('Tài khoản'));
    await pumpTransition(tester);
    expect(find.byType(AccountScreen), findsOneWidget);

    await tester.tap(navTab('Trang chủ'));
    await pumpTransition(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('Hai tab ngoài cùng cân đối không tràn ở 320, 375 và 430px', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1.0;

    Finder navTab(String label) => find.descendant(
      of: find.byType(DinPetPersistentNavBar),
      matching: find.byTooltip(label),
    );

    for (final width in [320.0, 375.0, 430.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(
        app.createDinPetApp(controller: await signedInCustomer()),
      );
      await pumpTransition(tester);
      expect(find.byType(HomeScreen), findsOneWidget);

      await tester.tap(navTab('Tài khoản'));
      await pumpTransition(tester);
      expect(find.byType(AccountScreen), findsOneWidget);

      await tester.tap(navTab('Trang chủ'));
      await pumpTransition(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
    }
  });
}
