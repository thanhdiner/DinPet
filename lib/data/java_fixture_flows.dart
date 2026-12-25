part of 'java_dinpet_api.dart';

extension JavaFixtureFlows on JavaDinPetApi {
  Future<JavaObject> processChatAi() async {
    final identity = await session();
    if (!identity.aiFixture) {
      throw const AppException(
        'Trợ lý RAG thử nghiệm chưa bật trên backend test.',
      );
    }
    final response = await _send(
      'tro-chuyen/ai-xu-ly',
      fields: {'mode': 'flutter-fixture', 'csrfToken': identity.customerCsrf},
    );
    return _object(_decode(response));
  }

  Future<List<JavaObject>> ragDocuments() async =>
      _list(_decode(await _send('admin/api/flutter/rag-documents')));

  Future<JavaObject> aiConfiguration() async =>
      _object(_decode(await _send('admin/api/flutter/ai-configuration')));

  Future<void> saveRagDocument({
    String? id,
    required String title,
    String category = 'POLICY',
    String keywords = '',
    String content = '',
    bool active = true,
    JavaUpload? file,
  }) async {
    if (title.trim().isEmpty && file == null ||
        content.trim().isEmpty && file == null) {
      throw const AppException('Cần tiêu đề và nội dung hoặc tệp tài liệu.');
    }
    final identity = await session();
    final fields = {
      'format': 'flutter-json',
      'action': 'rag_save',
      'csrfToken': identity.staffCsrf,
      'docId': ?id,
      'docTitle': title,
      'docCategory': category,
      'docKeywords': keywords,
      'docContent': content,
      'docActive': '$active',
    };
    final response = file == null
        ? await _send('admin/chat', fields: fields)
        : await _multipart('admin/chat', fields, [file], 'docFile');
    _verifyRagSaved(response);
  }

  Future<void> deleteRagDocument(String id) async {
    if ((int.tryParse(id) ?? 0) <= 0) {
      throw const AppException('Mã tài liệu không hợp lệ.');
    }
    final identity = await session();
    final response = await _send(
      'admin/chat',
      fields: {
        'format': 'flutter-json',
        'action': 'rag_delete',
        'csrfToken': identity.staffCsrf,
        'docId': id,
      },
    );
    _verifyRagSaved(response);
  }

  void _verifyRagSaved(http.Response response) {
    final result = _object(_decode(response));
    final location = Uri.tryParse(_text(result, 'location'));
    if (location?.queryParameters['saved'] != 'rag') {
      throw const AppException('DinPet chưa lưu được thay đổi tài liệu RAG.');
    }
  }

  Future<JavaSpaBill> spaBill({String? requestId, String? code}) async =>
      _spaBill(await _read('spa-bill', query: _spaTarget(requestId, code)));

  Future<JavaSpaBill> startSpaSandbox({String? requestId, String? code}) =>
      _spaSandbox('start', _spaTarget(requestId, code));

  Future<JavaSpaBill> confirmSpaSandbox(
    String reference, {
    String? requestId,
    String? code,
  }) => _spaSandbox('confirm', {
    ..._spaTarget(requestId, code),
    'reference': reference,
  });

  Future<JavaSpaBill> _spaSandbox(
    String action,
    Map<String, String> fields,
  ) async {
    final identity = await session();
    if (!identity.sepaySandbox) {
      throw const AppException('Mô phỏng Spa chỉ dùng trên backend test.');
    }
    final response = await _send(
      'api/flutter/spa-sandbox/$action',
      fields: {...fields, 'csrfToken': identity.customerCsrf},
    );
    return _spaBill(_decode(response));
  }

  Map<String, String> _spaTarget(String? requestId, String? code) {
    if ((requestId == null) == (code == null) ||
        requestId?.trim().isEmpty == true ||
        code?.trim().isEmpty == true) {
      throw const AppException('Chọn đúng một mã yêu cầu hoặc mã tra cứu.');
    }
    return {'id': ?requestId?.trim(), 'code': ?code?.trim()};
  }

  JavaSpaBill _spaBill(Object? data) {
    final bill = _object(data);
    return JavaSpaBill(
      amount: _money(bill, 'amount'),
      paid: bill['paid'] == true,
      canStart: bill['canStart'] == true,
      refundDue: _money(bill, 'refundDue'),
      refunded: _money(bill, 'refunded'),
      reference: bill['reference'] as String?,
      expiresAt: _date(bill, 'expiresAt'),
    );
  }

  Future<void> recordSpaSandboxRefund(
    String reference,
    String refundReference,
  ) async {
    final identity = await session();
    if (!identity.sepaySandbox) {
      throw const AppException('Đối soát thử chỉ dùng trên backend test.');
    }
    final response = await _send(
      'admin/api/flutter/spa-sandbox/refund',
      fields: {
        'csrfToken': identity.staffCsrf,
        'reference': reference,
        'refundReference': refundReference,
      },
    );
    if (_object(_decode(response))['refunded'] != true) {
      throw const AppException('DinPet chưa xác nhận đối soát thử.');
    }
  }

  Future<List<JavaObject>> staffContacts({
    String status = '',
    String query = '',
  }) async => _list(
    _decode(
      await _send(
        'admin/api/flutter/contacts',
        query: {'status': status, 'q': query},
      ),
    ),
  );

  Future<JavaObject> staffFinance({DateTime? from, DateTime? to}) async =>
      _object(
        _decode(
          await _send(
            'admin/api/flutter/finance',
            query: {
              'from': ?(from == null ? null : dateKey(from)),
              'to': ?(to == null ? null : dateKey(to)),
            },
          ),
        ),
      );
}
