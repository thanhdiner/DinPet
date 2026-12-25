part of 'java_dinpet_api.dart';

extension JavaCustomerFlows on JavaDinPetApi {
  Future<JavaObject> customerPreferences() async =>
      _object(await _read('customer-preferences'));

  Future<JavaObject> saveCustomerPreferences({
    required bool bookingEmail,
    required bool orderEmail,
    required String theme,
    bool? notifyPromotions,
  }) async {
    await _form('tai-khoan/cai-dat', {
      'action': 'preferences',
      'notifyBookingEmail': '$bookingEmail',
      'notifyOrderEmail': '$orderEmail',
      'themePreference': theme,
    });
    if (notifyPromotions != null) {
      await _form('api/flutter/customer-preferences', {
        'notifyPromotions': '$notifyPromotions',
      });
    }
    return customerPreferences();
  }

  Future<JavaObject> customerNotifications() async =>
      _object(_decode(await _send('tai-khoan/thong-bao')));

  Future<int> markNotificationsRead({String? id}) async {
    final identity = await session();
    if (id != null && (int.tryParse(id) ?? 0) <= 0) {
      throw const AppException('Mã thông báo không hợp lệ.');
    }
    final response = await _send(
      'tai-khoan/thong-bao',
      fields: {'csrfToken': identity.customerCsrf, 'id': ?id},
    );
    return _count(_object(_decode(response)), 'unreadCount');
  }

  Future<void> signOutOtherDevices() async {
    await _form('tai-khoan/cai-dat', {'action': 'signout-all'});
    await session();
  }

  Future<void> deactivateCustomer(String password) async {
    final identity = await session();
    if (identity.customer == null) {
      throw const AppException('Bạn cần đăng nhập tài khoản khách hàng.');
    }
    await _form('tai-khoan/cai-dat', {
      'action': 'deactivate',
      'confirmDeactivatePassword': password,
    });
    if ((await session()).customer != null) {
      throw const AppException('DinPet chưa xác nhận vô hiệu hóa tài khoản.');
    }
  }

  Future<Account> saveCustomerProfile(
    String name,
    String phone,
    String address, {
    String? birthDate,
    String? gender,
  }) async {
    final fields = <String, dynamic>{
      'name': name,
      'phone': phone,
      'address': address,
      'birthDate': ?birthDate,
      'gender': ?gender,
    };
    if (birthDate != null || gender != null) {
      await _form('api/flutter/profile', fields);
    } else {
      await _form('tai-khoan/ho-so', fields);
    }
    return (await session()).customer ??
        (throw const AppException('Phiên khách đã hết hạn.'));
  }

  String? get avatarUrl {
    final identity = currentSession;
    final customer = identity?.customer;
    if (customer == null || identity == null || identity.avatarVersion <= 0) {
      return null;
    }
    return _uri('tai-khoan/avatar', {
      'id': customer.id,
      'v': '${identity.avatarVersion}',
    }).toString();
  }

  Future<String> uploadAvatar(JavaImage image) async {
    final before = await session();
    if (before.customer == null) {
      throw const AppException('Bạn cần đăng nhập tài khoản khách hàng.');
    }
    await _multipart(
      'tai-khoan/ho-so',
      {'action': 'avatar', 'csrfToken': before.customerCsrf},
      [image],
      'avatar',
    );
    final after = await session();
    if (after.avatarVersion == before.avatarVersion || avatarUrl == null) {
      throw const AppException('DinPet chưa lưu ảnh đại diện.');
    }
    return avatarUrl!;
  }

  Future<void> removeAvatar() async {
    await _form('tai-khoan/ho-so', {'action': 'remove-avatar'});
    await session();
  }

  Future<Uri> uploadProductImage(
    String productId,
    JavaImage image, {
    String? variantId,
    bool primary = false,
  }) async {
    final identity = await session();
    final response = await _multipart(
      'admin/products/media',
      {
        'csrfToken': identity.staffCsrf,
        'format': 'flutter-json',
        'productId': productId,
        'variantId': ?variantId,
        'primary': '$primary',
      },
      [image],
      'image',
    );
    return Uri.parse(_text(_object(_decode(response)), 'location'));
  }

  Future<JavaObject> chatState({int afterId = 0}) async => _object(
    _decode(
      await _send('tro-chuyen/trang-thai', query: {'afterId': '$afterId'}),
    ),
  );

  Future<JavaObject> sendChatMessage(
    String message, {
    String? replyToId,
    List<JavaImage> images = const [],
  }) => _chatPost('tro-chuyen/gui', {
    'message': message,
    'replyToId': ?replyToId,
  }, images: images);

  Future<JavaObject> processLiveChatAi() => _chatPost('tro-chuyen/ai-xu-ly', {});

  Future<JavaObject> changePublicChatMode(ChatMode mode) {
    if (mode == ChatMode.closed) {
      throw const AppException('Khách không thể đóng hội thoại.');
    }
    return _chatPost('tro-chuyen/che-do', {'mode': mode.name.toUpperCase()});
  }

  Future<JavaObject> staffChatSessions() async => _object(
    _decode(await _send('admin/chat', query: {'format': 'sessions'})),
  );

  Future<JavaObject> staffChatMessages(String id, {int afterId = 0}) async =>
      _object(
        _decode(
          await _send(
            'admin/chat',
            query: {'format': 'poll', 'id': id, 'afterId': '$afterId'},
          ),
        ),
      );

  Future<JavaObject> chatTyping({String? staffThreadId}) =>
      staffThreadId == null
      ? _chatPost('tro-chuyen/tuong-tac', {'action': 'typing'})
      : _chatPost('admin/chat', {
          'format': 'json',
          'action': 'typing',
          'sessionId': staffThreadId,
        }, staff: true);

  Future<JavaObject> chatReaction(
    String messageId,
    String emoji, {
    String? staffThreadId,
  }) {
    final fields = {'action': 'react', 'messageId': messageId, 'emoji': emoji};
    return staffThreadId == null
        ? _chatPost('tro-chuyen/tuong-tac', fields)
        : _chatPost('admin/chat', {
            ...fields,
            'format': 'json',
            'sessionId': staffThreadId,
          }, staff: true);
  }

  Future<JavaObject> endStaffChat(String id, {required bool close}) async {
    await _form('admin/chat', {
      'action': close ? 'close' : 'to_ai',
      'sessionId': id,
    }, staff: true);
    return staffChatMessages(id);
  }

  Future<JavaObject> replyStaffChat(
    String id,
    String message, {
    String? replyToId,
    List<JavaImage> images = const [],
  }) => _chatPost(
    'admin/chat',
    {
      'action': 'reply',
      'format': 'json',
      'sessionId': id,
      'message': message,
      'replyToId': ?replyToId,
    },
    staff: true,
    images: images,
  );

  Future<JavaObject> _chatPost(
    String route,
    Map<String, String> fields, {
    bool staff = false,
    List<JavaImage> images = const [],
  }) async {
    final identity = await session();
    final form = {
      ...fields,
      'csrfToken': staff ? identity.staffCsrf : identity.customerCsrf,
    };
    final response = images.isEmpty
        ? await _send(route, fields: form)
        : await _multipart(route, form, images, 'images');
    return _object(_decode(response));
  }

  String chatImageUrl(String id) =>
      _uri('tro-chuyen/anh', {'id': id}).toString();
  String reviewImageUrl(String id) =>
      _uri('san-pham/danh-gia/anh', {'id': id}).toString();

  Future<Uint8List> chatImage(String id) => _imageBytes('tro-chuyen/anh', id);
  Future<Uint8List> reviewImage(String id) =>
      _imageBytes('san-pham/danh-gia/anh', id);

  Future<Uint8List> _imageBytes(String route, String id) async {
    final response = await _send(route, query: {'id': id}, json: false);
    if (response.headers['content-type']?.startsWith('image/') != true) {
      throw const AppException('DinPet chưa trả về ảnh hợp lệ.');
    }
    return response.bodyBytes;
  }

  Stream<String> bookingEvents(
    JavaBookingStream channel, {
    String? code,
  }) async* {
    final route = switch (channel) {
      JavaBookingStream.availability => 'dat-lich/events',
      JavaBookingStream.history => 'tai-khoan/lich/events',
      JavaBookingStream.guestTracking => 'tra-cuu/events',
    };
    if (channel == JavaBookingStream.guestTracking &&
        (code == null || code.isEmpty)) {
      throw const AppException('Hãy nhập mã tra cứu lịch.');
    }
    final request = http.Request('GET', _uri(route, {'code': ?code}));
    request.headers['Accept'] = 'text/event-stream';
    try {
      final response = await _transport
          .send(request)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 204) {
        await response.stream.drain<void>();
        return;
      }
      if (response.statusCode != 200 ||
          response.headers['content-type']?.startsWith('text/event-stream') !=
              true) {
        await response.stream.drain<void>();
        throw const AppException('DinPet chưa mở được luồng cập nhật lịch.');
      }
      String? name;
      await for (final line
          in response.stream
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        if (line.startsWith('retry:')) yield 'connected';
        if (line.startsWith('event:')) name = line.substring(6).trim();
        if (line.isEmpty && name != null) {
          yield name;
          name = null;
        }
      }
    } on TimeoutException {
      throw const AppException('Kết nối cập nhật lịch quá thời gian chờ.');
    } on http.ClientException {
      throw const AppException('Mất kết nối cập nhật lịch.');
    }
  }

  Future<JavaObject> confirmSandboxOrder(String code) async {
    final identity = await session();
    if (!identity.sepaySandbox || identity.customer == null) {
      throw const AppException(
        'Mô phỏng SePay chỉ dùng trên backend test đã đăng nhập.',
      );
    }
    final response = await _send(
      'api/flutter/sepay-sandbox/confirm',
      fields: {'csrfToken': identity.customerCsrf, 'code': code},
    );
    return _object(_decode(response));
  }
}
