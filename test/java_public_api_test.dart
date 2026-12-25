import 'dart:convert';

import 'package:dinpet/data/java_public_api.dart';
import 'package:dinpet/dinpet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  http.Response json(Object data, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    status,
    headers: {'content-type': 'application/json; charset=UTF-8'},
  );

  test(
    'Dùng context Java, ngày và nhiều serviceId khi đọc giờ trống',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/DinPet/dat-lich/gio-trong');
        expect(request.url.queryParametersAll, {
          'date': ['2030-03-12'],
          'serviceId': ['12', '19'],
        });
        return json([
          {
            'time': '2030-03-12T09:00',
            'remaining': 0,
            'pending': 1,
            'state': 'WAITLIST',
          },
        ]);
      });
      final api = JavaPublicApi(
        Uri.parse('https://dinpet.example/DinPet/'),
        client: client,
      );
      final slots = await api.slots(DateTime(2030, 3, 12), {'12', '19'});
      expect(slots.single.state, SlotState.waitlist);
      expect(slots.single.time.hour, 9);
    },
  );

  test('Giải mã UTF-8 và giữ giá trị thiếu trong JSON tra cứu', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/tra-cuu-don');
      expect(request.url.queryParameters, {
        'format': 'json',
        'code': 'DP12',
        'phone': '0901234567',
      });
      return json({
        'found': true,
        'orderCode': 'DP12',
        'fulfillmentLabel': 'Đang giao hàng',
        'fulfillmentStatus': 'SHIPPING',
        'paymentStatus': 'PAID',
      });
    });
    final api = JavaPublicApi(
      Uri.parse('https://dinpet.example'),
      client: client,
    );
    final tracking = await api.lookupOrder(' dp12 ', '090-123-4567');
    expect(tracking!.fulfillmentLabel, 'Đang giao hàng');
    expect(tracking.total, isNull);
  });

  test('Gửi form liên hệ theo trường Java và trả lỗi từ backend', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/lien-he');
      expect(request.bodyFields['senderName'], 'Linh');
      expect(request.bodyFields['senderPhone'], '0901234567');
      expect(request.bodyFields['message'], 'Tư vấn spa');
      return json({'ok': false, 'error': 'Bạn gửi quá nhiều yêu cầu.'}, 429);
    });
    final api = JavaPublicApi(
      Uri.parse('https://dinpet.example'),
      client: client,
    );
    await expectLater(
      api.sendContact(
        const ContactMessage(
          name: 'Linh',
          phone: '090 123 4567',
          body: 'Tư vấn spa',
        ),
      ),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          'Bạn gửi quá nhiều yêu cầu.',
        ),
      ),
    );
  });
}
