import 'package:flutter/material.dart';

class CheckerboardBackground extends StatelessWidget {
  final double cellSize;
  final Widget? child;

  const CheckerboardBackground({
    super.key,
    this.cellSize = 14,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(
      painter: _CheckerboardPainter(
        cellSize: cellSize,
        lightColor: isDark ? const Color(0xFF23262F) : const Color(0xFFF0F2F5),
        darkColor: isDark ? const Color(0xFF181A20) : const Color(0xFFDCDFE6),
      ),
      child: child,
    );
  }
}

class _CheckerboardPainter extends CustomPainter {
  final double cellSize;
  final Color lightColor;
  final Color darkColor;

  const _CheckerboardPainter({
    required this.cellSize,
    required this.lightColor,
    required this.darkColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paintLight = Paint()..color = lightColor;
    final paintDark = Paint()..color = darkColor;
    canvas.drawRect(Offset.zero & size, paintLight);

    final cols = (size.width / cellSize).ceil();
    final rows = (size.height / cellSize).ceil();

    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if ((r + c).isOdd) {
          canvas.drawRect(
            Rect.fromLTWH(c * cellSize, r * cellSize, cellSize, cellSize),
            paintDark,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CheckerboardPainter oldDelegate) {
    return oldDelegate.cellSize != cellSize ||
        oldDelegate.lightColor != lightColor ||
        oldDelegate.darkColor != darkColor;
  }
}
