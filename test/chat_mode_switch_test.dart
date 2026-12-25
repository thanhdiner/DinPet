import 'package:dinpet/data/demo_credentials.dart';
import 'package:dinpet/dinpet.dart';
import 'package:dinpet/features/chat/chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'ChatScreen switches to staff mode and ends back to AI keeping history',
    (tester) async {
      final controller = AppController.mock();
      addTearDown(controller.dispose);
      await controller.signIn(email: 'demo@dinpet.vn', password: demoPassword);

      await tester.pumpWidget(
        DinPetScope(
          controller: controller,
          child: const MaterialApp(home: ChatScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Gửi 1 tin để kiểm tra lịch sử được giữ nguyên.
      await tester.enterText(find.byType(TextField), 'Chào DinPet');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Chào DinPet'), findsOneWidget);
      expect(find.text('AI / Tự động'), findsOneWidget);
      expect(find.text('Gặp NV'), findsOneWidget);

      // Chuyển sang gặp nhân viên.
      await tester.tap(find.text('Gặp NV'));
      await tester.pumpAndSettle();
      expect(find.text('Nhân viên hỗ trợ'), findsOneWidget);
      expect(find.text('Kết thúc'), findsOneWidget);

      // Bấm Kết thúc -> mở hộp thoại xác nhận -> xác nhận quay lại AI.
      await tester.tap(find.text('Kết thúc'));
      await tester.pumpAndSettle();
      expect(find.text('Kết thúc gặp nhân viên?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Kết thúc'));
      await tester.pumpAndSettle();

      expect(find.text('AI / Tự động'), findsOneWidget);
      expect(find.text('Gặp NV'), findsOneWidget);
      expect(find.text('Chào DinPet'), findsOneWidget);
    },
  );
}
