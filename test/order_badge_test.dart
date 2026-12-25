import 'dart:convert';

import 'support/test_values.dart';

import 'package:dinpet/data/java_dinpet_api.dart';
import 'package:dinpet/dinpet.dart';
import 'package:dinpet/features/shared/dinpet_ui.dart';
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

  Map<String, dynamic> mockOrder(String code, String status) => {
    'orderCode': code,
    'customerName': 'Test',
    'customerPhone': '0901234567',
    'deliveryAddress': '',
    'fulfillmentType': 'PICKUP',
    'paymentMethod': 'PAY_AT_STORE',
    'fulfillmentStatus': status,
    'paymentStatus': 'PENDING',
    'total': 59000,
    'discountAmount': 0,
    'shippingFee': 0,
    'createdAt': '2026-12-24T20:00:00',
  };

  testWidgets(
    'Badge Đơn hàng chỉ đếm đơn đang xử lý/chờ nhận/đang giao và ẩn khi = 0',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var orders = <Map<String, dynamic>>[
        mockOrder('DP1', 'READY_PICKUP'),
        mockOrder('DP2', 'PENDING'),
        mockOrder('DP3', 'COMPLETED'),
        mockOrder('DP4', 'CANCELED'),
      ];
      var loggedIn = true;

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
                      'email': 'agy@test.vn',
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
            return jsonResp(orders);
          }
          return jsonResp({'error': 'not found'}, status: 404);
        }),
      );

      final controller = AppController.mock(java: api);
      addTearDown(controller.dispose);
      await controller.restoreJavaSession();
      expect(controller.activeOrderCount, 2);

      await tester.pumpWidget(
        DinPetApp(
          controller: controller,
          screens: {
            AppRoutes.home: (_) => Scaffold(
              bottomNavigationBar: DinPetPersistentNavBar(
                currentRoute: AppRoutes.home,
                onSelected: (_) {},
              ),
            ),
          },
        ),
      );
      await tester.pump();
      expect(find.text('2'), findsOneWidget);

      // Tất cả hoàn thành/hủy -> ẩn badge
      orders = [mockOrder('DP3', 'COMPLETED'), mockOrder('DP4', 'CANCELED')];
      await controller.refreshActiveOrderCount();
      await tester.pump();
      expect(controller.activeOrderCount, 0);
      expect(find.text('0'), findsNothing);
      expect(find.text('2'), findsNothing);

      // Đăng xuất / mất phiên -> badge về 0
      loggedIn = false;
      orders = [mockOrder('DP1', 'SHIPPING')];
      await controller.restoreJavaSession();
      await tester.pump();
      expect(controller.activeOrderCount, 0);
      expect(find.text('1'), findsNothing);
    },
  );
}
