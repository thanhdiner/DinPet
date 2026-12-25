import 'package:dinpet/dinpet.dart';
import 'package:dinpet/features/shared/dinpet_search_overlay.dart';
import 'package:dinpet/features/shared/dinpet_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dinPetServiceImagePath prefers backend imageUrl and falls back by service type', () {
    const withUrl = CareService(
      id: '1',
      name: 'Dịch vụ đặc biệt',
      price: 100000,
      durationMinutes: 30,
      imageUrl: 'https://api.dinpawly.tech/media/svc.jpg',
    );
    expect(dinPetServiceImagePath(withUrl), 'https://api.dinpawly.tech/media/svc.jpg');

    const nails = CareService(id: '2', name: 'Cắt và mài móng', price: 40000, durationMinutes: 30);
    const trim = CareService(id: '3', name: 'Cắt tỉa lông cho chó', price: 180000, durationMinutes: 30);
    const combo = CareService(id: '4', name: 'Combo tắm, sấy', price: 250000, durationMinutes: 30);
    expect(dinPetServiceImagePath(nails), 'assets/images/dinpet/categories/cat-nails.jpg');
    expect(dinPetServiceImagePath(trim), 'assets/images/dinpet/categories/cat-trim.jpg');
    expect(dinPetServiceImagePath(combo), 'assets/images/dinpet/spa-combo.webp');
  });

  test('dinPetFoldVietnamese removes Vietnamese diacritics and handles đ', () {
    expect(dinPetFoldVietnamese('Tắm spa cho mèo'), 'tam spa cho meo');
    expect(dinPetFoldVietnamese('Cắt tỉa lông'), 'cat tia long');
    expect(dinPetFoldVietnamese('Đồ chơi cho chó'), 'do choi cho cho');
    expect(dinPetFoldVietnamese('  Dầu Gội  '), 'dau goi');
  });

  testWidgets('Search overlay autofocuses, matches unaccented products/services, handles empty state, and routes on tap',
      (tester) async {
    final controller = AppController.mock();
    addTearDown(controller.dispose);
    final products = await controller.loadProducts();
    final services = await controller.loadServices();

    Product? tappedProduct;
    CareService? tappedService;

    await tester.pumpWidget(
      DinPetScope(
        controller: controller,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              appBar: AppBar(
                actions: [
                  IconButton(
                    tooltip: 'Tìm kiếm',
                    icon: const Icon(Icons.search_rounded),
                    onPressed: () => showDinPetSearchOverlay(
                      context,
                      initialProducts: products,
                      initialServices: services,
                      onOpenProduct: (p) => tappedProduct = p,
                      onOpenService: (s) => tappedService = s,
                    ),
                  ),
                ],
              ),
              body: const Center(child: Text('Trang hiện tại')),
            ),
          ),
        ),
      ),
    );

    // Mở overlay ngay trên trang hiện tại.
    await tester.tap(find.byTooltip('Tìm kiếm'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Đóng tìm kiếm'), findsOneWidget);
    final input = tester.widget<TextField>(find.byType(TextField));
    expect(input.autofocus, isTrue);

    // Debounce 250ms: gõ liên tiếp -> chưa hiện kết quả cũ ngay, sau 250ms mới áp dụng từ khoá cuối.
    await tester.enterText(find.byType(TextField), 'xyz-khong-co-1');
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('Không tìm thấy kết quả'), findsNothing);
    await tester.enterText(find.byType(TextField), 'tam');
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Không tìm thấy kết quả'), findsNothing);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dịch vụ ('), findsOneWidget);
    expect(find.textContaining('Sản phẩm ('), findsOneWidget);

    // Trạng thái không có kết quả rõ ràng (sau 250ms debounce).
    await tester.enterText(find.byType(TextField), 'xyz-khong-co-999');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy kết quả'), findsOneWidget);

    // Tìm không dấu dịch vụ "cat tia" và bấm mở đặt lịch.
    await tester.enterText(find.byType(TextField), 'cat tia');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    final firstServiceTitle = services
        .firstWhere((s) => dinPetFoldVietnamese(s.name).contains('cat tia'))
        .name;
    await tester.tap(find.text(firstServiceTitle));
    await tester.pumpAndSettle();
    expect(tappedService?.name, firstServiceTitle);
    expect(find.byTooltip('Đóng tìm kiếm'), findsNothing);

    // Mở lại, tìm sản phẩm không dấu và bấm mở chi tiết.
    await tester.tap(find.byTooltip('Tìm kiếm'));
    await tester.pumpAndSettle();
    final targetProduct = products.first;
    final foldedName = dinPetFoldVietnamese(targetProduct.name);
    await tester.enterText(find.byType(TextField), foldedName);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text(targetProduct.name));
    await tester.pumpAndSettle();
    expect(tappedProduct?.id, targetProduct.id);

    // Mở lại và đóng bằng nút Đóng.
    await tester.tap(find.byTooltip('Tìm kiếm'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Đóng tìm kiếm'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Đóng tìm kiếm'), findsNothing);
    expect(find.text('Trang hiện tại'), findsOneWidget);
  });
}
