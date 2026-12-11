import 'dart:math';
import 'package:flutter/material.dart';

/// Floating Grok-style blobs (purple circle, pink triangle, orange oval,
/// teal hexagon, blue drop, yellow arch, gray rounded square).
class GrokBlobs extends StatefulWidget {
  final double opacity;
  const GrokBlobs({super.key, this.opacity = 1.0});

  @override
  State<GrokBlobs> createState() => _GrokBlobsState();
}

class _BlobSpec {
  final Color color;
  final double size;
  final double x; // 0..1
  final double y; // 0..1
  final int
  shape; // 0 circle, 1 triangle, 2 oval, 3 hex, 4 drop, 5 arch, 6 squircle
  final double phase;
  const _BlobSpec(
    this.color,
    this.size,
    this.x,
    this.y,
    this.shape,
    this.phase,
  );
}

class _GrokBlobsState extends State<GrokBlobs>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  static const _blobs = [
    _BlobSpec(Color(0xFF7C4DFF), 64, 0.18, 0.16, 0, 0.0),
    _BlobSpec(Color(0xFFEC4899), 44, 0.66, 0.05, 1, 1.2),
    _BlobSpec(Color(0xFFF97316), 52, 0.86, 0.22, 2, 2.1),
    _BlobSpec(Color(0xFF64748B), 56, 0.10, 0.36, 6, 0.6),
    _BlobSpec(Color(0xFF14B8A6), 58, 0.88, 0.56, 3, 1.7),
    _BlobSpec(Color(0xFF3B82F6), 54, 0.14, 0.74, 4, 2.6),
    _BlobSpec(Color(0xFFEAB308), 54, 0.80, 0.90, 5, 0.9),
  ];

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6000),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        return LayoutBuilder(
          builder: (ctx, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            return Stack(
              children: [
                for (final b in _blobs)
                  Positioned(
                    left: b.x * w + sin(_ctrl.value * 2 * pi + b.phase) * 10,
                    top: b.y * h + cos(_ctrl.value * 2 * pi + b.phase) * 12,
                    child: Opacity(opacity: widget.opacity, child: _shape(b)),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _shape(_BlobSpec b) {
    switch (b.shape) {
      case 1: // triangle
        return CustomPaint(
          size: Size(b.size, b.size),
          painter: _TrianglePainter(b.color),
        );
      case 2: // oval
        return Container(
          width: b.size * 0.8,
          height: b.size * 1.05,
          decoration: BoxDecoration(
            color: b.color,
            borderRadius: BorderRadius.circular(b.size * 0.5),
          ),
          child: const Center(
            child: Text(
              "||",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 14,
              ),
            ),
          ),
        );
      case 3: // hexagon
        return CustomPaint(
          size: Size(b.size, b.size),
          painter: _HexPainter(b.color),
        );
      case 4: // drop
        return CustomPaint(
          size: Size(b.size, b.size),
          painter: _DropPainter(b.color),
        );
      case 5: // arch
        return Container(
          width: b.size,
          height: b.size * 1.15,
          decoration: BoxDecoration(
            color: b.color,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(b.size * 0.5),
              bottom: const Radius.circular(8),
            ),
          ),
          child: const Center(
            child: Text(
              "||",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 14,
              ),
            ),
          ),
        );
      case 6: // squircle
        return Container(
          width: b.size,
          height: b.size * 0.9,
          decoration: BoxDecoration(
            color: b.color,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Center(
            child: Text(
              "||",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 14,
              ),
            ),
          ),
        );
      default: // circle
        return Container(
          width: b.size,
          height: b.size,
          decoration: BoxDecoration(color: b.color, shape: BoxShape.circle),
          child: const Center(
            child: Text(
              "||",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
          ),
        );
    }
  }
}

class _TrianglePainter extends CustomPainter {
  final Color color;
  _TrianglePainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, p);
    const t = TextSpan(
      text: "..",
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w900,
        fontSize: 14,
      ),
    );
    final tp = TextPainter(text: t, textDirection: TextDirection.ltr);
    tp.layout();
    tp.paint(
      canvas,
      Offset(size.width / 2 - tp.width / 2, size.height / 2 - 4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _HexPainter extends CustomPainter {
  final Color color;
  _HexPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final cx = size.width / 2, cy = size.height / 2, r = size.width / 2;
    final path = Path();
    for (var i = 0; i < 6; i++) {
      final a = pi / 3 * i - pi / 6;
      final x = cx + r * cos(a), y = cy + r * sin(a);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, p);
    const t = TextSpan(
      text: "||",
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w900,
        fontSize: 14,
      ),
    );
    final tp = TextPainter(text: t, textDirection: TextDirection.ltr);
    tp.layout();
    tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _DropPainter extends CustomPainter {
  final Color color;
  _DropPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..quadraticBezierTo(
        size.width,
        size.height * 0.6,
        size.width / 2,
        size.height,
      )
      ..quadraticBezierTo(0, size.height * 0.6, size.width / 2, 0);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
