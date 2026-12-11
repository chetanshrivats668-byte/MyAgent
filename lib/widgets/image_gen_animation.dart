import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

/// Simulated progress: eases toward 92% and holds (server gives no real
/// progress). Parent removes this widget the moment the image loads.
double simStep(double p) => p + (0.92 - p) * 0.06;

int progressPercent(double p) => (p * 100).floor().clamp(0, 99);

/// "Creating image" diffusion-style animation (dot matrix lighting up).
/// Shown while a generated/edited image is still loading.
class ImageGenAnimation extends StatefulWidget {
  const ImageGenAnimation({super.key});

  @override
  State<ImageGenAnimation> createState() => _ImageGenAnimationState();
}

class _ImageGenAnimationState extends State<ImageGenAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Timer _timer;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _timer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      if (!mounted) return;
      setState(() => _progress = simStep(_progress));
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 260,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF06060D),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (_, _) => CustomPaint(
                painter: _DotMatrixPainter(
                  progress: _progress,
                  time: _ctrl.value * 2 * pi,
                ),
              ),
            ),
          ),
          const Positioned(
            left: 16,
            top: 14,
            child: Text(
              'Creating image',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF2A2A33),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${progressPercent(_progress)}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DotMatrixPainter extends CustomPainter {
  final double progress;
  final double time;
  _DotMatrixPainter({required this.progress, required this.time});

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 15.0;
    const radius = 2.1;
    final cols = (size.width / gap).floor();
    final rows = (size.height / gap).floor();
    if (cols < 2 || rows < 2) return;
    final ox = (size.width - (cols - 1) * gap) / 2;
    final oy = (size.height - (rows - 1) * gap) / 2;
    final litPaint = Paint()..style = PaintingStyle.fill;
    final dimPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = const Color(0xFF1B1B2B);

    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        // Diagonal reveal + gentle traveling shimmer near the frontier.
        final order = (i / cols * 0.6 + j / rows * 0.4);
        final frontier = progress * 1.15 - order;
        if (frontier <= 0) {
          canvas.drawCircle(
            Offset(ox + i * gap, oy + j * gap),
            radius,
            dimPaint,
          );
          continue;
        }
        var alpha = (0.45 + 0.55 * frontier.clamp(0.0, 1.0)).clamp(0.0, 1.0);
        if (frontier < 0.12) {
          alpha =
              (alpha + 0.35 * (0.5 + 0.5 * sin(time * 2 + i * 0.5 + j * 0.3)))
                  .clamp(0.0, 1.0);
        }
        litPaint.color = Color(0xFF4C8DFF).withValues(alpha: alpha);
        canvas.drawCircle(Offset(ox + i * gap, oy + j * gap), radius, litPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotMatrixPainter old) =>
      old.progress != progress || old.time != time;
}
