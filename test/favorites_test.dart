import 'package:dinpet/data/demo_credentials.dart';
import 'package:dinpet/dinpet.dart';
import 'package:dinpet/features/catalog/favorite_products_screen.dart';
import 'package:dinpet/features/shared/dinpet_feature_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    // Đảm bảo trạng thái yêu thích sạch trước mỗi test.
    final bridge = DinPetFeatureBridge.instance;
    for (final id in bridge.favoriteProductIds.toList()) {
      bridge.toggleFavoriteProduct(id);
    }
  });

  test('favoritesNotifier đồng bộ thêm và bỏ yêu thích', () {
    final bridge = DinPetFeatureBridge.instance;
    final events = <Set<String>>[];
    void listener() => events.add(bridge.favoritesNotifier.value);
    bridge.favoritesNotifier.addListener(listener);
    addTearDown(() => bridge.favoritesNotifier.removeListener(listener));

    expect(bridge.toggleFavoriteProduct('food'), isTrue);
    expect(bridge.isFavoriteProduct('food'), isTrue);
    expect(events.last, contains('food'));

    expect(bridge.toggleFavoriteProduct('food'), isFalse);
    expect(bridge.isFavoriteProduct('food'), isFalse);
    expect(events.last, isEmpty);
  });

  testWidgets(
    'FavoriteProductsScreen hiển thị, chọn biến thể thêm giỏ và bỏ yêu thích',
    (tester) async {
      final controller = AppController.mock();
      addTearDown(controller.dispose);
      await controller.signIn(email: 'demo@dinpet.vn', password: demoPassword);
      DinPetFeatureBridge.instance.toggleFavoriteProduct('food');

      await tester.pumpWidget(
        DinPetApp(
          controller: controller,
          screens: {AppRoutes.home: (_) => const FavoriteProductsScreen()},
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hạt cho mèo'), findsOneWidget);

      // Mở sheet chọn biến thể và thêm gói 1.5kg vào giỏ
      await tester.tap(find.text('Thêm giỏ'));
      await tester.pumpAndSettle();
      expect(find.text('Gói 1.5kg'), findsOneWidget);
      await tester.tap(find.text('Gói 1.5kg'));
      await tester.pumpAndSettle();
      expect(controller.cartCount, 1);

      // Bỏ yêu thích -> hiện trạng thái trống
      await tester.tap(find.byTooltip('Bỏ yêu thích'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có sản phẩm yêu thích'), findsOneWidget);
    },
  );
}
