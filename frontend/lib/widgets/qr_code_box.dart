import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

/// Renders a crisp, scannable QR code directly via Canvas using `package:qr`.
class QrCodeBox extends StatelessWidget {
  final String data;
  final double size;
  final Color darkColor;
  final Color lightColor;
  final EdgeInsetsGeometry padding;

  const QrCodeBox({
    super.key,
    required this.data,
    this.size = 148,
    this.darkColor = const Color(0xFF111827),
    this.lightColor = Colors.white,
    this.padding = const EdgeInsets.all(10),
  });

  @override
  Widget build(BuildContext context) {
    final safeData = data.trim().isEmpty ? 'DEYVEE_HOTEL' : data.trim();
    final qrCode = QrCode.fromData(
      data: safeData,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qrCode);

    return Container(
      width: size,
      height: size,
      padding: padding,
      decoration: BoxDecoration(
        color: lightColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: CustomPaint(
        painter: _QrPainter(qrImage: qrImage, darkColor: darkColor),
        size: Size.square(size),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  final QrImage qrImage;
  final Color darkColor;

  _QrPainter({required this.qrImage, required this.darkColor});

  @override
  void paint(Canvas canvas, Size size) {
    final count = qrImage.moduleCount;
    if (count <= 0) return;

    final moduleSize = size.shortestSide / count;
    final paint = Paint()
      ..color = darkColor
      ..style = PaintingStyle.fill;

    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (qrImage.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTWH(
              col * moduleSize,
              row * moduleSize,
              moduleSize + 0.15,
              moduleSize + 0.15,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) {
    return oldDelegate.qrImage != qrImage || oldDelegate.darkColor != darkColor;
  }
}
