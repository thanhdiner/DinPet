import 'package:dinpet/features/chat/chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ChatMarkdownText renders bold, bullets, and newlines without raw **',
      (tester) async {
    const sample =
        'Dạ, dịch vụ cắt tỉa lông cho chó có giá **180.000 ₫** (**30 phút**).\n\n'
        '* **Tắm khô cho mèo**: 90.000 ₫\n'
        '- **Tắm và sấy cho mèo**: 150.000 ₫';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ChatMarkdownText(
            text: sample,
            style: TextStyle(fontSize: 14, color: Colors.black),
          ),
        ),
      ),
    );

    final richTexts = tester.widgetList<RichText>(find.byType(RichText));
    final rendered = richTexts.map((r) => r.text.toPlainText()).join('\n');
    expect(rendered, contains('180.000 ₫'));
    expect(rendered, contains('30 phút'));
    expect(rendered, contains('Tắm khô cho mèo'));
    expect(rendered, isNot(contains('**')));
    expect(find.text('• '), findsNWidgets(2));
  });
}
