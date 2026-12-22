import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:echo_nest/app/theme.dart';

/// Vector CustomPainter implementation of the Echo Nest brand mark:
/// three concentric sound-wave arcs cradling a warm center dot.
class EchoNestLogo extends StatelessWidget {
  const EchoNestLogo({
    super.key,
    this.size = 36,
    this.arcColor,
    this.dotColor,
  });

  final double size;
  final Color? arcColor;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedArcColor =
        arcColor ?? (isDark ? EchoColors.mint : EchoColors.lightTextPrimary);
    final resolvedDotColor =
        dotColor ?? (isDark ? EchoColors.coral : EchoColors.lightAccent);

    return Semantics(
      label: 'Echo Nest logo',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _EchoNestLogoPainter(
            arcColor: resolvedArcColor,
            dotColor: resolvedDotColor,
          ),
        ),
      ),
    );
  }
}

class _EchoNestLogoPainter extends CustomPainter {
  const _EchoNestLogoPainter({
    required this.arcColor,
    required this.dotColor,
  });

  final Color arcColor;
  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    // Design coordinate space is 120x120 matching Main.dc.html / Home.dc.html.
    final scale = math.min(size.width, size.height) / 120.0;
    canvas.save();
    canvas.scale(scale, scale);

    final arcPaint = Paint()
      ..color = arcColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.0
      ..strokeCap = StrokeCap.round;

    const center = Offset(60, 56);
    for (final radius in const [22.0, 36.0, 50.0]) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      // Lower semicircle: from 0 radians (right) to pi radians (left), clockwise.
      canvas.drawArc(rect, 0, math.pi, false, arcPaint);
    }

    final dotPaint = Paint()
      ..color = dotColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(const Offset(60, 50), 11.0, dotPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(_EchoNestLogoPainter oldDelegate) {
    return oldDelegate.arcColor != arcColor || oldDelegate.dotColor != dotColor;
  }
}

