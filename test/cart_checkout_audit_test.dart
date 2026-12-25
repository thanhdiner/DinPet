import 'package:dinpet/dinpet.dart';
import 'package:dinpet/features/cart/cart_screen.dart';
import 'package:dinpet/features/shared/dinpet_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(AppController controller, Widget child, {Size size = const Size(390, 844)}) {
    return MediaQuery(
      data: MediaQueryData(size: size),
      child: DinPetScope(
        controller: controller,
        child: MaterialApp(
          home: child,
          routes: {
            AppRoutes.products: (_) => const Scaffold(body: Text('Products')),
            AppRoutes.orders: (_) => const Scaffold(body: Text('Orders')),
            AppRoutes.account: (_) => const Scaffold(body: Text('Account')),
          },
        ),
      ),
    );
  }

  Product makeProduct(
    String id,
    String name, {
    int price = 100000,
    int stock = 3,
    String? variantId,
    String? variantLabel,
  }) => Product(
    id: id,
    variantId: variantId,
    variantLabel: variantLabel,
    sku: 'SKU-$id',
    name: name,
    categoryId: 'cat-1',
    price: price,
    stock: stock,
    enabled: true,
    archived: false,
  );

  testWidgets('CartScreen 320px & 1280px render without overflow, show variant & low stock',
      (tester) async {
    final controller = AppController.mock();
    controller.addToCart(
      makeProduct('p1', 'Hạt dinh dưỡng cho mèo trưởng thành', price: 120000, stock: 2, variantId: 'v1', variantLabel: 'Gói 500g'),
    );
    controller.addToCart(
      makeProduct('p2', 'Bát inox chống trượt', price: 80000, stock: 10),
    );

    // Narrow mobile 320px
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final prevOnError = FlutterError.onError;
    final errors = <FlutterErrorDetails>[];
    FlutterError.onError = (d) => errors.add(d);
    await tester.pumpWidget(wrap(controller, const CartScreen(), size: const Size(320, 720)));
    await tester.pumpAndSettle();
    FlutterError.onError = prevOnError;
    for (final e in errors) {
      debugPrint(e.toString());
    }

    expect(find.text('Chọn tất cả (2/2)'), findsOneWidget);
    expect(find.text('Gói 500g'), findsOneWidget);
    expect(find.text('Chỉ còn 2 sản phẩm'), findsOneWidget);
    expect(errors, isEmpty);

    // Desktop 1280px
    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpWidget(wrap(controller, const CartScreen(), size: const Size(1280, 900)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Select/deselect updates subtotal, bulk delete removes selected with confirm',
      (tester) async {
    final controller = AppController.mock();
    controller.addToCart(makeProduct('p1', 'Sữa tắm cún', price: 100000, stock: 5));
    controller.addToCart(makeProduct('p2', 'Bóng đồ chơi', price: 50000, stock: 5));

    await tester.pumpWidget(wrap(controller, const CartScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Chọn tất cả (2/2)'), findsOneWidget);
    expect(find.text('Tạm tính (2 món)'), findsOneWidget);

    // Toggle "Chọn tất cả" off
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.text('Chọn tất cả (0/2)'), findsOneWidget);
    expect(find.text('Chọn sản phẩm để đặt'), findsOneWidget);

    // Select only first item
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pumpAndSettle();
    expect(find.text('Chọn tất cả (1/2)'), findsOneWidget);
    expect(find.text('Tạm tính (1 món)'), findsOneWidget);

    // Bulk delete selected (only 1 item removed)
    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();
    expect(find.text('Xóa sản phẩm đã chọn?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
    await tester.pumpAndSettle();

    expect(controller.cart.length, 1);
    expect(controller.cart.single.product.name, 'Bóng đồ chơi');
  });

  testWidgets('Quantity increment past stock shows toast without throwing',
      (tester) async {
    final controller = AppController.mock();
    controller.addToCart(makeProduct('p1', 'Xương gặm', price: 30000, stock: 1));

    await tester.pumpWidget(wrap(controller, const CartScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Số lượng hoặc tồn kho không hợp lệ.'), findsOneWidget);
    expect(controller.cart.single.quantity, 1);
  });

  test('Partial checkout removes only checked-out lines and preserves rest',
      () async {
    final controller = AppController.mock();
    final p1 = (await controller.loadProducts()).first;
    final p2 = (await controller.loadProducts())[1];
    controller.addToCart(p1, quantity: 1);
    controller.addToCart(p2, quantity: 1);
    expect(controller.cartCount, 2);

    await controller.checkout(
      const CheckoutDetails(
        name: 'Khách thử',
        phone: '0988111222',
        address: 'Nhận tại tiệm',
        fulfillment: Fulfillment.pickup,
        paymentMethod: PaymentMethod.cash,
      ),
      lineKeys: [p1.cartKey],
    );

    expect(controller.cart.length, 1);
    expect(controller.cart.single.productId, p2.id);
    expect(controller.cartCount, 1);
  });

  testWidgets('showDinPetToast replaces previous toast and clears bottom nav margin',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () {
                    showDinPetToast(ctx, 'Toast 1', avoidBottomNav: true);
                    showDinPetToast(ctx, 'Toast 2', avoidBottomNav: true);
                  },
                  child: const Text('Trigger'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Toast 1'), findsNothing);
    expect(find.text('Toast 2'), findsOneWidget);
    final snack = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snack.behavior, SnackBarBehavior.floating);
    expect((snack.margin as EdgeInsets).bottom, 92);
  });
}
