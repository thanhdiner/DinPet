import 'dart:convert';

import 'support/test_values.dart';

import 'package:dinpet/data/java_dinpet_api.dart';
import 'package:dinpet/dinpet.dart';
import 'package:dinpet/features/orders/orders_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  http.Response jsonResp(Object body, {int status = 200}) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  testWidgets(
    'OrdersScreen đồng bộ tự động khi khách đăng nhập và khi phiên Java 401 hết hạn',
    (tester) async {
      var loggedIn = true;
      var ordersCallCount = 0;

      final api = JavaDinPetApi(
        Uri.parse('https://api.example.test'),
        client: MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/api/flutter/session')) {
            return jsonResp({
              'customer': loggedIn
                  ? {
                      'id': '2',
                      'name': 'AGY UI Test',
                      'email': 'agy.uitest.20261224@dinpawly.test',
                      'phone': '',
                      'address': '',
                      'avatarVersion': 0,
                      'verified': false,
                    }
                  : null,
              'customerCsrf': newTestValue(),
              'staffCsrf': newTestValue(),
              'sepaySandbox': false,
              'aiFixture': false,
            });
          }
          if (path.endsWith('/api/flutter/orders')) {
            ordersCallCount++;
            if (!loggedIn) {
              return jsonResp({
                'error': 'Bạn cần đăng nhập tài khoản khách hàng.',
              }, status: 401);
            }
            return jsonResp(const []);
          }
          return jsonResp({'error': 'not found'}, status: 404);
        }),
      );

      final controller = AppController.mock(java: api);
      addTearDown(controller.dispose);
      await controller.restoreJavaSession();
      expect(controller.customer?.name, 'AGY UI Test');

      await tester.pumpWidget(
        DinPetApp(
          controller: controller,
          screens: {
            AppRoutes.home: (_) => const OrdersScreen(),
            AppRoutes.orders: (_) => const OrdersScreen(),
            AppRoutes.accountLogin: (_) => const Scaffold(
              body: Center(child: Text('Đăng nhập để tiếp tục')),
            ),
          },
        ),
      );
      await tester.pumpAndSettle();

      // Đã đăng nhập -> hiện trạng thái trống hợp lệ (không báo lỗi 401).
      expect(ordersCallCount, greaterThanOrEqualTo(1));
      expect(find.text('Bạn chưa có đơn hàng nào'), findsOneWidget);

      // Giả lập phiên Tomcat hết hạn phía server trong khi client vẫn cache customer.
      loggedIn = false;
      await expectLater(controller.loadOrders(), throwsA(isA<AppException>()));
      await tester.pumpAndSettle();

      // Sau 401 -> session tự đồng bộ về null, auth gate bắt buộc chuyển về màn đăng nhập.
      expect(controller.customer, isNull);
      expect(find.text('Đăng nhập để tiếp tục'), findsOneWidget);

      // Đăng nhập lại -> quay về OrdersScreen và tải lại đơn.
      loggedIn = true;
      await controller.restoreJavaSession();
      await tester.pumpAndSettle();

      expect(controller.customer?.name, 'AGY UI Test');
      expect(find.text('Bạn chưa có đơn hàng nào'), findsOneWidget);
    },
  );
}
