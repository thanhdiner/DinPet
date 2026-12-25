import 'package:dinpet/dinpet.dart';
import 'package:flutter/material.dart';

import 'dinpet_ui.dart';

/// Hộp thoại thanh toán SePay VietQR mô phỏng (khớp luồng `SepayCheckoutServlet` / `BookingPaymentServlet`).
class SepayQrDialog extends StatefulWidget {
  const SepayQrDialog({
    super.key,
    required this.referenceCode,
    required this.amount,
    required this.description,
  });

  final String referenceCode;
  final int amount;
  final String description;

  /// Hiển thị hộp thoại QR và trả về `true` nếu người dùng xác nhận mô phỏng đã thanh toán.
  static Future<bool> show(
    BuildContext context, {
    required String referenceCode,
    required int amount,
    required String description,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SepayQrDialog(
        referenceCode: referenceCode,
        amount: amount,
        description: description,
      ),
    );
    return result ?? false;
  }

  @override
  State<SepayQrDialog> createState() => _SepayQrDialogState();
}

class _SepayQrDialogState extends State<SepayQrDialog> {
  bool _confirming = false;

  Future<void> _simulateWebhook() async {
    setState(() => _confirming = true);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: DinPetPalette.paper,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Row(
        children: [
          Icon(Icons.qr_code_2_rounded, color: DinPetPalette.primary),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Thanh toán SePay VietQR',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: DinPetPalette.line),
              ),
              child: SizedBox(
                width: 170,
                height: 170,
                child: CustomPaint(
                  painter: _MockQrPainter(widget.referenceCode),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              formatVnd(widget.amount),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: DinPetPalette.primary,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: DinPetPalette.skyTint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ngân hàng: MBBank • STK: 0988777666 (DINPET)',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Nội dung CK: ${widget.referenceCode}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: DinPetPalette.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.description,
                    style: const TextStyle(
                      fontSize: 12,
                      color: DinPetPalette.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Chế độ thử nghiệm: Dùng nút mô phỏng webhook bên dưới để xác nhận thanh toán không phát sinh giao dịch thật.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: DinPetPalette.muted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _confirming ? null : () => Navigator.of(context).pop(false),
          child: const Text('Để sau'),
        ),
        FilledButton.icon(
          onPressed: _confirming ? null : _simulateWebhook,
          style: FilledButton.styleFrom(backgroundColor: DinPetPalette.success),
          icon: _confirming
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_circle_outline_rounded, size: 18),
          label: const Text('Mô phỏng đã thanh toán'),
        ),
      ],
    );
  }
}

class _MockQrPainter extends CustomPainter {
  _MockQrPainter(this.seed);

  final String seed;

  @override
  void paint(Canvas canvas, Size size) {
    const grid = 21;
    final cell = size.width / grid;
    final paint = Paint()..color = DinPetPalette.ink;

    void drawFinder(int gx, int gy) {
      for (var y = 0; y < 7; y++) {
        for (var x = 0; x < 7; x++) {
          final isBorder = x == 0 || y == 0 || x == 6 || y == 6;
          final isCenter = x >= 2 && x <= 4 && y >= 2 && y <= 4;
          if (isBorder || isCenter) {
            canvas.drawRect(
              Rect.fromLTWH((gx + x) * cell, (gy + y) * cell, cell, cell),
              paint,
            );
          }
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(grid - 7, 0);
    drawFinder(0, grid - 7);

    var hash = seed.hashCode;
    for (var y = 0; y < grid; y++) {
      for (var x = 0; x < grid; x++) {
        final inFinder =
            (x < 8 && y < 8) ||
            (x >= grid - 8 && y < 8) ||
            (x < 8 && y >= grid - 8);
        if (inFinder) continue;
        hash = (hash * 31 + x * 17 + y * 13) & 0x7fffffff;
        if (hash % 2 == 0) {
          canvas.drawRect(
            Rect.fromLTWH(x * cell, y * cell, cell, cell),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MockQrPainter oldDelegate) =>
      oldDelegate.seed != seed;
}
