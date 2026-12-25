import 'dart:convert';

import 'support/test_values.dart';

import 'package:dinpet/data/demo_credentials.dart';
import 'package:dinpet/data/java_dinpet_api.dart';
import 'package:dinpet/dinpet.dart';
import 'package:dinpet/features/account/account_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('avatarUrl chỉ trả URL khi avatarVersion > 0', () async {
    var version = 0;
    final api = JavaDinPetApi(
      Uri.parse('https://api.example.test'),
      client: MockClient((_) async {
        return http.Response(
          jsonEncode({
            'customer': {
              'id': '7',
              'name': 'An',
              'email': 'an@example.test',
              'phone': '',
              'address': '',
              'avatarVersion': version,
              'verified': false,
            },
            'customerCsrf': newTestValue(),
            'staffCsrf': newTestValue(),
            'sepaySandbox': false,
            'aiFixture': false,
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(api.close);

    await api.session();
    expect(api.avatarUrl, isNull);

    version = 3;
    await api.session();
    expect(api.avatarUrl, 'https://api.example.test/tai-khoan/avatar?id=7&v=3');
  });

  testWidgets('AccountScreen hiện chữ cái đầu khi chưa có avatar', (
    tester,
  ) async {
    final controller = AppController.mock();
    addTearDown(controller.dispose);
    await controller.signIn(email: 'demo@dinpet.vn', password: demoPassword);

    await tester.pumpWidget(
      DinPetApp(
        controller: controller,
        screens: {
          AppRoutes.home: (_) => const AccountScreen(),
          AppRoutes.account: (_) => const AccountScreen(),
        },
      ),
    );
    await tester.pump();

    final initial = controller.customer!.name.trim()[0].toUpperCase();
    expect(find.text(initial), findsOneWidget);
  });
}
