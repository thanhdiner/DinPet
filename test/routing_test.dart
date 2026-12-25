import 'package:dinpet/data/demo_credentials.dart';
import 'package:dinpet/dinpet.dart';
import 'package:dinpet/features/dinpet_features.dart';
import 'package:dinpet/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Chưa đăng nhập bị chặn toàn app, chuyển /tai-khoan/dang-nhap và redirect đúng sau login',
    (tester) async {
      final controller = AppController.mock();
      addTearDown(controller.dispose);

      await tester.pumpWidget(app.createDinPetApp(controller: controller));
      await tester.pump(const Duration(milliseconds: 200));

      final delegate =
          tester.widget<MaterialApp>(find.byType(MaterialApp)).routerDelegate!
              as RouterDelegate<Uri>;

      // Mở app chưa login -> hiển thị thẳng màn đăng nhập, không thấy nội dung/chat/nút back.
      expect(find.byType(AccountLoginScreen), findsOneWidget);
      expect(find.text('Chat hỗ trợ'), findsNothing);
      expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
      expect(find.byType(BookingScreen), findsNothing);

      // Deep link các màn chức năng khi chưa login đều chuyển về /tai-khoan/dang-nhap.
      for (final path in [
        AppRoutes.products,
        AppRoutes.product('toy'),
        AppRoutes.cart,
        AppRoutes.orders,
        AppRoutes.chat,
        AppRoutes.account,
        AppRoutes.booking,
      ]) {
        await delegate.setNewRoutePath(Uri.parse(path));
        await tester.pump(const Duration(milliseconds: 100));
        expect(delegate.currentConfiguration?.path, AppRoutes.accountLogin);
        expect(find.byType(AccountLoginScreen), findsOneWidget);
      }

      // Deep link khu vực nhân viên (/admin/login) vẫn hiện thông báo chỉ dành cho khách hàng.
      await delegate.setNewRoutePath(Uri(path: AppRoutes.staffLogin));
      await tester.pumpAndSettle();
      expect(delegate.currentConfiguration?.path, AppRoutes.staffLogin);
      expect(find.text('Ứng dụng dành riêng cho khách hàng'), findsOneWidget);

      // Quay lại deep link /dat-lich rồi đăng nhập -> tự vào thẳng /dat-lich.
      await delegate.setNewRoutePath(Uri(path: AppRoutes.booking));
      await tester.pump(const Duration(milliseconds: 100));
      expect(delegate.currentConfiguration?.path, AppRoutes.accountLogin);

      await controller.signIn(email: 'demo@dinpet.vn', password: demoPassword);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(delegate.currentConfiguration?.path, AppRoutes.booking);
      expect(find.byType(BookingScreen), findsOneWidget);

      // Đăng xuất -> quay lại ngay màn đăng nhập.
      await controller.signOut();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(delegate.currentConfiguration?.path, AppRoutes.accountLogin);
      expect(find.byType(AccountLoginScreen), findsOneWidget);
    },
  );

  testWidgets(
    'Đã đăng nhập chuyển 5 tab, deep link và Back/Forward qua Router',
    (tester) async {
      final controller = AppController.mock();
      addTearDown(controller.dispose);
      await controller.signIn(email: 'demo@dinpet.vn', password: demoPassword);

      await tester.pumpWidget(app.createDinPetApp(controller: controller));
      await tester.pump(const Duration(milliseconds: 200));

      final delegate =
          tester.widget<MaterialApp>(find.byType(MaterialApp)).routerDelegate!
              as RouterDelegate<Uri>;

      expect(delegate.currentConfiguration?.path, AppRoutes.home);

      await delegate.setNewRoutePath(Uri(path: AppRoutes.products));
      await tester.pump(const Duration(milliseconds: 250));
      expect(delegate.currentConfiguration?.path, AppRoutes.products);
      expect(find.byType(ProductsScreen), findsOneWidget);

      await delegate.setNewRoutePath(Uri(path: AppRoutes.booking));
      await tester.pump(const Duration(milliseconds: 250));
      expect(delegate.currentConfiguration?.path, AppRoutes.booking);
      expect(find.byType(BookingScreen), findsOneWidget);

      await delegate.setNewRoutePath(Uri(path: AppRoutes.orders));
      await tester.pump(const Duration(milliseconds: 250));
      expect(delegate.currentConfiguration?.path, AppRoutes.orders);
      expect(find.byType(OrdersScreen), findsOneWidget);

      await delegate.setNewRoutePath(Uri.parse(AppRoutes.product('toy')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(delegate.currentConfiguration?.path, AppRoutes.product('toy'));
      expect(find.byType(ProductDetailScreen), findsOneWidget);

      await delegate.setNewRoutePath(Uri(path: AppRoutes.cart));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(delegate.currentConfiguration?.path, AppRoutes.cart);
      expect(find.byType(CartScreen), findsOneWidget);

      // Giả lập Back về /dat-lich rồi /san-pham
      await delegate.setNewRoutePath(Uri(path: AppRoutes.booking));
      await tester.pump(const Duration(milliseconds: 250));
      expect(delegate.currentConfiguration?.path, AppRoutes.booking);

      await delegate.setNewRoutePath(Uri(path: AppRoutes.products));
      await tester.pump(const Duration(milliseconds: 250));
      expect(delegate.currentConfiguration?.path, AppRoutes.products);
    },
  );

  testWidgets('Khách đã đăng nhập mở /tai-khoan/dang-nhap sẽ về /tai-khoan', (
    tester,
  ) async {
    final controller = AppController.mock();
    addTearDown(controller.dispose);
    await controller.signIn(email: 'demo@dinpet.vn', password: demoPassword);

    await tester.pumpWidget(
      DinPetApp(
        controller: controller,
        tabShellBuilder: (_, _, _) => const Scaffold(body: Text('Shell')),
        screens: {
          AppRoutes.accountLogin: (_) => const AccountLoginScreen(),
          AppRoutes.account: (_) => const AccountScreen(),
        },
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final delegate =
        tester.widget<MaterialApp>(find.byType(MaterialApp)).routerDelegate!
            as RouterDelegate<Uri>;

    await delegate.setNewRoutePath(Uri(path: AppRoutes.accountLogin));
    await tester.pump(const Duration(milliseconds: 100));
    expect(delegate.currentConfiguration?.path, AppRoutes.account);
  });
}
