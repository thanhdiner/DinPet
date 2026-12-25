import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/models.dart';

class JavaPublicApi {
  JavaPublicApi(this.baseUrl, {http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null {
    if (!['http', 'https'].contains(baseUrl.scheme) ||
        baseUrl.host.isEmpty ||
        baseUrl.hasQuery ||
        baseUrl.hasFragment ||
        baseUrl.userInfo.isNotEmpty) {
      throw const AppException('DINPET_JAVA_BASE_URL không hợp lệ.');
    }
  }

  final Uri baseUrl;
  final http.Client _client;
  final bool _ownsClient;

  Future<Object?> _request(
    String path, {
    Map<String, dynamic>? query,
    Map<String, String>? form,
  }) async {
    final uri = baseUrl.replace(
      path: '${baseUrl.path.replaceFirst(RegExp(r'/+$'), '')}/$path',
      queryParameters: query,
    );
    try {
      final request = http.Request(form == null ? 'GET' : 'POST', uri)
        ..followRedirects = false;
      request.headers['Accept'] = 'application/json';
      if (form != null) request.bodyFields = form;
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        if (form != null &&
            response.headers['content-type']?.startsWith('application/json') ==
                true) {
          final body = jsonDecode(utf8.decode(response.bodyBytes));
          if (body is Map<String, dynamic> && body['error'] is String) {
            throw AppException(body['error'] as String);
          }
        }
        if (response.statusCode == 400) {
          throw const AppException('Thông tin tra cứu chưa hợp lệ.');
        }
        throw const AppException('Máy chủ DinPet chưa trả về dữ liệu.');
      }
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const AppException(
        'Dữ liệu trả về từ DinPet không đúng định dạng.',
      );
    } on TimeoutException {
      throw const AppException('Kết nối DinPet quá thời gian chờ.');
    } on http.ClientException {
      throw const AppException('Không thể kết nối máy chủ DinPet.');
    }
  }

  Future<List<BookingSlot>> slots(DateTime date, Set<String> serviceIds) async {
    if (serviceIds.isEmpty ||
        serviceIds.any((id) => (int.tryParse(id) ?? 0) <= 0)) {
      throw const AppException('Chọn mã dịch vụ Java hợp lệ.');
    }
    final result = await _request(
      'dat-lich/gio-trong',
      query: {'date': dateKey(date), 'serviceId': serviceIds},
    );
    if (result is! List) {
      throw const AppException('Dữ liệu giờ trống không hợp lệ.');
    }
    return List.unmodifiable(
      result.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const AppException('Khung giờ không hợp lệ.');
        }
        final timeValue = item['time'];
        final time = timeValue is String ? DateTime.tryParse(timeValue) : null;
        final remaining = item['remaining'];
        final pending = item['pending'];
        final state = switch (item['state']) {
          'OPEN' => SlotState.open,
          'WAITLIST' => SlotState.waitlist,
          'FULL' => SlotState.full,
          _ => null,
        };
        if (time == null ||
            remaining is! int ||
            pending is! int ||
            state == null) {
          throw const AppException('Khung giờ không hợp lệ.');
        }
        return BookingSlot(time, remaining, pending, state);
      }),
    );
  }

  Future<OrderTracking?> lookupOrder(String code, String phone) async {
    final result = await _request(
      'tra-cuu-don',
      query: {
        'format': 'json',
        'code': code.trim().toUpperCase(),
        'phone': normalizePhone(phone),
      },
    );
    if (result is! Map<String, dynamic> || result['found'] is! bool) {
      throw const AppException('Dữ liệu tra cứu đơn không hợp lệ.');
    }
    if (result['found'] == false) return null;
    String value(String key) =>
        result[key] is String ? result[key] as String : '';
    final orderCode = value('orderCode');
    if (orderCode.isEmpty) {
      throw const AppException('Mã đơn trả về không hợp lệ.');
    }
    return OrderTracking(
      code: orderCode,
      paymentStatus: value('paymentStatus'),
      fulfillmentStatus: value('fulfillmentStatus'),
      fulfillmentLabel: value('fulfillmentLabel'),
      paymentMethod: value('paymentMethod'),
      fulfillmentType: value('fulfillmentType'),
      createdAt: value('createdAt'),
      carrier: value('shippingCarrier'),
      trackingNumber: value('trackingNumber'),
    );
  }

  Future<String> sendContact(
    ContactMessage message, {
    String? csrfToken,
  }) async {
    message.validate();
    final result = await _request(
      'lien-he',
      form: {
        'senderName': message.name.trim(),
        'senderPhone': normalizePhone(message.phone),
        'senderEmail': message.email.trim(),
        'topic': message.topic.trim(),
        'message': message.body.trim(),
        'csrfToken': ?csrfToken,
      },
    );
    if (result is! Map<String, dynamic> ||
        result['ok'] != true ||
        result['message'] is! String) {
      throw const AppException('DinPet chưa xác nhận đã nhận lời nhắn.');
    }
    return result['message'] as String;
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}
