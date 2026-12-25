import 'dart:convert';
import 'dart:math';

/// Local mock only. Never use a real credential in a Flutter build define.
final String demoPassword = _demoPassword();

String _demoPassword() {
  const configured = String.fromEnvironment('DINPET_DEMO_PASSWORD');
  if (configured.isNotEmpty) return configured;
  final random = Random.secure();
  return base64UrlEncode(List.generate(24, (_) => random.nextInt(256)));
}
