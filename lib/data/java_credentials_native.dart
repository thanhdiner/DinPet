import 'package:http/http.dart' as http;

http.Client createClient() => _SessionClient(http.Client());

class _SessionClient extends http.BaseClient {
  _SessionClient(this._inner);
  final http.Client _inner;
  final _sessions = <String, Map<String, String>>{};
  static final _cookie = RegExp(
    r'(?:^|,\s*)(JSESSIONID|dinpet_chat_sid)=([^;,]*)',
  );

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final uri = request.url;
    final session = _sessions[uri.origin];
    if (session != null && session.isNotEmpty) {
      request.headers['cookie'] = session.entries
          .map((item) => '${item.key}=${item.value}')
          .join('; ');
    }
    final redirect = request.followRedirects;
    request.followRedirects = false;
    final response = await _inner.send(request);
    for (final match in _cookie.allMatches(
      response.headers['set-cookie'] ?? '',
    )) {
      final name = match[1]!;
      final value = match[2]!;
      final cookies = _sessions.putIfAbsent(uri.origin, () => {});
      if (value.isEmpty) {
        cookies.remove(name);
      } else {
        cookies[name] = value;
      }
    }
    final location = response.headers['location'];
    if (redirect &&
        location != null &&
        request.maxRedirects > 0 &&
        [301, 302, 303].contains(response.statusCode)) {
      final next = uri.resolve(location);
      if (next.origin != uri.origin) return response;
      await response.stream.drain<void>();
      return send(
        http.Request('GET', next)..maxRedirects = request.maxRedirects - 1,
      );
    }
    return response;
  }

  @override
  void close() => _inner.close();
}
