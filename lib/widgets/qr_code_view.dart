import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

/// Renders a crisp scannable QR code matrix inside a padded white card.
class QrCodeView extends StatelessWidget {
  const QrCodeView({
    super.key,
    required this.data,
    this.size = 240,
  });

  /// Payload string encoded inside the QR code.
  final String data;

  /// Outer square dimension of the QR card in logical pixels.
  final double size;

  @override
  Widget build(BuildContext context) {
    final QrCode qrCode = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final QrImage qrImage = QrImage(qrCode);

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: CustomPaint(
        painter: _QrCodePainter(qrImage: qrImage),
      ),
    );
  }
}

class _QrCodePainter extends CustomPainter {
  _QrCodePainter({required this.qrImage});

  final QrImage qrImage;

  @override
  void paint(Canvas canvas, Size size) {
    final int count = qrImage.moduleCount;
    if (count <= 0) return;

    final double cellSize = size.width / count;
    final Paint darkPaint = Paint()..color = const Color(0xFF0F172A);

    for (int row = 0; row < count; row++) {
      for (int col = 0; col < count; col++) {
        if (qrImage.isDark(row, col)) {
          // Slight overlap avoids hairline anti-aliasing gaps between modules.
          canvas.drawRect(
            Rect.fromLTWH(
              col * cellSize,
              row * cellSize,
              cellSize + 0.35,
              cellSize + 0.35,
            ),
            darkPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrCodePainter oldDelegate) {
    return oldDelegate.qrImage != qrImage;
  }
}
