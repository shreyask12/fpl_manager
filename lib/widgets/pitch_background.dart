import 'package:flutter/material.dart';

/// A simple, code-drawn football pitch: green field, boundary lines, a goal
/// box at the top, and a center circle peeking in from the bottom. Used as
/// the backdrop for the squad selection slots.
class PitchBackground extends StatelessWidget {
  const PitchBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _PitchPainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _PitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final fieldPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.green.shade800, Colors.green.shade700],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), fieldPaint);

    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    const margin = 12.0;

    // Outer boundary.
    canvas.drawRect(
      Rect.fromLTWH(
        margin,
        margin,
        size.width - margin * 2,
        size.height - margin * 2,
      ),
      linePaint,
    );

    // Goal box at the top.
    final boxWidth = size.width * 0.55;
    final boxHeight = size.height * 0.12;
    final boxRect = Rect.fromLTWH(
      (size.width - boxWidth) / 2,
      margin,
      boxWidth,
      boxHeight,
    );
    canvas.drawRect(boxRect, linePaint);

    final goalWidth = size.width * 0.25;
    canvas.drawRect(
      Rect.fromLTWH(
        (size.width - goalWidth) / 2,
        margin,
        goalWidth,
        boxHeight * 0.45,
      ),
      linePaint,
    );

    // Center circle, peeking in from the bottom edge.
    canvas.drawCircle(
      Offset(size.width / 2, size.height - margin),
      size.width * 0.28,
      linePaint,
    );

    // Halfway line near the bottom.
    canvas.drawLine(
      Offset(margin, size.height - margin),
      Offset(size.width - margin, size.height - margin),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _PitchPainter oldDelegate) => false;
}
