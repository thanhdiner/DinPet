import 'dart:convert';

import 'package:dinpet/data/java_dinpet_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('orders() parses batched items and images in a single HTTP request',
      () async {
    final requestedPaths = <String>[];
    final client = MockClient((request) async {
      requestedPaths.add(request.url.path);
      if (request.url.path.endsWith('/api/flutter/orders')) {
        return http.Response(
          jsonEncode([
            {
              'id': 2,
              'orderCode': 'DP2612241795',
              'customerName': 'AGY UI Test',
              'customerPhone': '0988111222',
              'deliveryAddress': 'Nhận tại cửa hàng DinPet',
              'fulfillmentType': 'PICKUP',
              'shippingZone': 'PICKUP',
              'shippingFee': 0,
              'discountAmount': 0,
              'total': 59000,
              'paymentMethod': 'PAY_AT_STORE',
              'paymentStatus': 'PENDING',
              'fulfillmentStatus': 'READY_PICKUP',
              'createdAt': '2026-12-24T23:54:24',
              'itemCount': 1,
              'primaryImage':
                  '/assets/images/dinpet/products/stainless-steel-bowl-cutout.webp',
              'items': [
                {
                  'productId': 5,
                  'sku': 'DP-BAT-01',
                  'productName': 'Bát inox',
                  'unitPrice': 59000,
                  'quantity': 1,
                  'image':
                      '/assets/images/dinpet/products/stainless-steel-bowl-cutout.webp',
                },
              ],
            },
          ]),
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
    final orders = await api.orders();

    expect(requestedPaths, ['/api/flutter/orders']);
    expect(orders, hasLength(1));
    final order = orders.single;
    expect(order.code, 'DP2612241795');
    expect(order.lines, hasLength(1));
    expect(order.lines.first.product.name, 'Bát inox');
    expect(order.lines.first.quantity, 1);
    expect(
      order.lines.first.product.imageUrl,
      'https://api.dinpawly.tech/assets/images/dinpet/products/stainless-steel-bowl-cutout.webp',
    );
  });

  test('orderDetail() keeps real statusHistory without inventing steps',
      () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/flutter/order')) {
        return http.Response(
          jsonEncode({
            'order': {'orderCode': 'DP2612241795', 'total': 59000},
            'items': [
              {
                'productId': 5,
                'sku': 'DP-BAT-01',
                'productName': 'Bát inox',
                'unitPrice': 59000,
                'quantity': 1,
                'image':
                    '/assets/images/dinpet/products/stainless-steel-bowl-cutout.webp',
              },
            ],
            'statusHistory': [
              {
                'status': 'CREATED',
                'paymentStatus': 'PENDING',
                'label': 'Đặt đơn hàng',
                'timestamp': '2026-12-24T23:54:24',
                'source': 'order',
              },
            ],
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
    final detail = await api.orderDetail('DP2612241795');
    final history = detail?['statusHistory'] as List?;
    expect(history, hasLength(1));
    expect((history!.single as Map)['status'], 'CREATED');
    expect((history.single as Map)['timestamp'], '2026-12-24T23:54:24');
  });
}
