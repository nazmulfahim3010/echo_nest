import 'dart:math' as math;

import 'package:echo_nest/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.onFinished});

  /// Optional callback for testing; defaults to navigating to `/home`.
  final VoidCallback? onFinished;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _complete();
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion) {
      _controller.value = 1.0;
      Future<void>.delayed(const Duration(milliseconds: 600), _complete);
    } else if (!_controller.isAnimating && _controller.status == AnimationStatus.dismissed) {
      _controller.forward();
    }
  }

  void _complete() {
    if (_navigated || !mounted) return;
    _navigated = true;
    if (widget.onFinished != null) {
      widget.onFinished!();
    } else {
      context.go('/home');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EchoColors.darkBackground,
      body: SafeArea(
        child: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;

              // 1.6s–2.1s (0.64–0.84) text fade & gentle upward settle
              final textProgress = Curves.easeOut.transform(
                ((t - 0.64) / 0.20).clamp(0.0, 1.0),
              );

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    label: 'Echo Nest logo',
                    child: SizedBox(
                      width: 144,
                      height: 144,
                      child: CustomPaint(
                        painter: _AnimatedEchoLogoPainter(progress: t),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Opacity(
                    opacity: textProgress,
                    child: Transform.translate(
                      offset: Offset(0, 10 * (1.0 - textProgress)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'echo nest',
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                              color: EchoColors.darkTextPrimary,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Your music, at home.',
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 16,
                              fontWeight: FontWeight.w400,
                              color: EchoColors.darkTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AnimatedEchoLogoPainter extends CustomPainter {
  const _AnimatedEchoLogoPainter({required this.progress});

  /// Normalized timeline `0.0` .. `1.0` across 2.5 seconds.
  final double progress;

  double _segment(double start, double end) {
    return ((progress - start) / (end - start)).clamp(0.0, 1.0);
  }

  /// Smooth drop with one soft bounce at the end (`0.0–0.5s` -> `0.0–0.20`).
  double _dotDropY() {
    final p = _segment(0.0, 0.20);
    if (p <= 0.0) return -20.0;
    if (p >= 1.0) return 50.0;

    // 0..0.72: fall from 10 to 52 (slight overshoot), 0.72..1.0: settle 52 -> 50
    if (p < 0.72) {
      final fall = Curves.easeInOut.transform(p / 0.72);
      return 12.0 + (52.5 - 12.0) * fall;
    } else {
      final settle = Curves.easeOut.transform((p - 0.72) / 0.28);
      return 52.5 + (50.0 - 52.5) * settle;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / 120.0;
    canvas.save();
    canvas.scale(scale, scale);

    // 0.5–1.3s (0.20–0.52): three arcs draw outward from center, ~0.15s (0.06) apart
    const arcSpecs = <(double radius, double start, double end)>[
      (22.0, 0.20, 0.38), // 0.50s–0.95s
      (36.0, 0.26, 0.44), // 0.65s–1.10s
      (50.0, 0.32, 0.52), // 0.80s–1.30s
    ];

    final arcPaint = Paint()
      ..color = EchoColors.mint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.0
      ..strokeCap = StrokeCap.round;

    const arcCenter = Offset(60, 56);
    for (final (radius, start, end) in arcSpecs) {
      final raw = _segment(start, end);
      if (raw <= 0) continue;
      final eased = Curves.easeOutCubic.transform(raw);
      final halfSweep = (math.pi / 2) * eased;
      final rect = Rect.fromCircle(center: arcCenter, radius: radius);
      // Draw outward symmetrically from bottom center (pi / 2)
      canvas.drawArc(
        rect,
        (math.pi / 2) - halfSweep,
        halfSweep * 2,
        false,
        arcPaint,
      );
    }

    // 1.3–1.8s (0.52–0.72): one faint ring pulses out from the dot and fades
    final pulse = _segment(0.52, 0.72);
    if (pulse > 0.0 && pulse < 1.0) {
      final easedPulse = Curves.easeOut.transform(pulse);
      final pulseRadius = 11.0 + 30.0 * easedPulse;
      final pulseOpacity = (1.0 - easedPulse) * 0.38;
      final pulsePaint = Paint()
        ..color = EchoColors.coral.withValues(alpha: pulseOpacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0;
      canvas.drawCircle(const Offset(60, 50), pulseRadius, pulsePaint);
    }

    // 0.0–0.5s (0.0–0.20): coral dot drops and settles
    final dotOpacity = _segment(0.0, 0.06);
    if (dotOpacity > 0) {
      final dotPaint = Paint()
        ..color = EchoColors.coral.withValues(alpha: dotOpacity)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(60, _dotDropY()), 11.0, dotPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_AnimatedEchoLogoPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
