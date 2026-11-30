import 'package:flutter/material.dart';
import '../core/app_theme.dart';

/// The existing LIDIA monogram from the web's components/lidia-mark.blade.php.
class LidiaBrandMark extends StatelessWidget {
  const LidiaBrandMark({super.key, this.size = 56});
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'LIDIA',
    image: true,
    child: Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * .12),
      decoration: BoxDecoration(
        color: AppTheme.teal,
        borderRadius: BorderRadius.circular(size * .24),
      ),
      child: const CustomPaint(painter: LidiaMarkPainter()),
    ),
  );
}

class LidiaMarkPainter extends CustomPainter {
  const LidiaMarkPainter({this.color = Colors.white});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final scale = size.shortestSide / 32;
    canvas.translate(
      (size.width - 32 * scale) / 2,
      (size.height - 32 * scale) / 2,
    );
    canvas.scale(scale);
    final path = Path()
      ..moveTo(9, 5)
      ..lineTo(9, 22)
      ..arcToPoint(
        const Offset(14, 27),
        radius: const Radius.circular(5),
        clockwise: false,
      )
      ..lineTo(23, 27)
      ..moveTo(16, 5)
      ..lineTo(16, 18)
      ..arcToPoint(
        const Offset(18, 20),
        radius: const Radius.circular(2),
        clockwise: false,
      )
      ..lineTo(23, 20)
      ..moveTo(22, 5)
      ..lineTo(22, 12);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant LidiaMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
