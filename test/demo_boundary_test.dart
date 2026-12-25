import 'package:dinpet/data/demo_catalog.dart';
import 'package:dinpet/data/java_dinpet_api.dart';
import 'package:dinpet/data/java_public_api.dart';
import 'package:dinpet/dinpet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'Demo fixture retains the full catalogue and isolates mutable stock',
    () {
      final first = DemoCatalog();
      final second = DemoCatalog();
      expect(first.products, hasLength(42));
      expect(first.categories, hasLength(2));
      expect(first.services, hasLength(3));
      expect(first.variants.values.expand((v) => v.values), hasLength(4));
      expect(first.variants['food']!['food-lg']!.price, 184000);
      first.products.clear();
      first.variants['food']!.clear();
      first.services.clear();
      expect(second.products, hasLength(42));
      expect(second.variants['food']!['food-lg']!.stock, 5);
      expect(second.services, hasLength(3));
    },
  );

  test('Public API mode retains demo catalogue and customer chat', () async {
    final java = JavaPublicApi(
      Uri.parse('http://localhost'),
      client: MockClient(
        (request) async => throw StateError('Unexpected network request'),
      ),
    );
    final app = AppController.mock(java: java);
    addTearDown(app.dispose);
    expect(app.liveMode, isFalse);
    expect(await app.loadProducts(), hasLength(42));
    expect(await app.loadServices(), hasLength(3));
    app.sendChat('Demo');
    app.changeChatMode(ChatMode.staff);
    expect(app.customerChat!.messages.single.body, 'Demo');
    expect(app.customerChat!.mode, ChatMode.staff);
  });

  test('Live mode never substitutes a demo catalogue or chat', () async {
    final calls = <String>[];
    final api = JavaDinPetApi(
      Uri.parse('http://localhost'),
      client: MockClient((request) async {
        calls.add(request.url.path);
        return request.url.path.endsWith('/products')
            ? http.Response('[]', 200)
            : http.Response('{}', 503);
      }),
    );
    final app = AppController.live(api);
    addTearDown(app.dispose);
    expect(app.liveMode, isTrue);
    expect(await app.loadProducts(), isEmpty);
    await expectLater(app.loadServices(), throwsA(isA<AppException>()));
    expect(calls, ['/api/flutter/products', '/api/flutter/services']);
    expect(() => app.sendChat('Demo'), throwsA(isA<AppException>()));
    expect(app.customerChat, isNull);
  });
}
