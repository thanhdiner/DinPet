import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Ẩn scrollbar cố định trên toàn bộ giao diện mobile/web DinPet,
/// vẫn giữ đầy đủ cuộn bằng vuốt, kéo chuột, trackpad và con lăn.
class DinPetScrollBehavior extends MaterialScrollBehavior {
  const DinPetScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

class AppTheme {
  static const double spacing = 16;
  static const double radius = 16;

  static ThemeData light() => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF1F5C7A),
      surface: const Color(0xFFFFFFFF),
    ),
    scaffoldBackgroundColor: const Color(0xFFF5FAFB),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(radius)),
    ),
  );
}

String formatVnd(int? amount) {
  if (amount == null) return 'Chưa có dữ liệu';
  final digits = amount.abs().toString();
  final output = StringBuffer(amount.isNegative ? '−' : '');
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) output.write('.');
    output.write(digits[index]);
  }
  return '$output đ';
}
