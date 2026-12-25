import 'dart:convert';
import 'dart:math';

String newTestValue() {
  final random = Random.secure();
  return base64UrlEncode(List.generate(18, (_) => random.nextInt(256)));
}

// Exercise mixed-character policies without a shared test password.
String newTestPassword() => 'Aa1!${newTestValue()}';
