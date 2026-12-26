import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Xi the fox, drawn in code. Floats and blinks.
class XiFox extends StatefulWidget {
  final double size;
  const XiFox({super.key, this.size = 64});

  @override
  State<XiFox> createState() => _XiFoxState();
}

class _XiFoxState extends State<XiFox> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.of(context).disableAnimations ? _c.stop() : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Transform.translate(
          offset: Offset(0, math.sin(_c.value * 2 * math.pi) * 3),
          child: CustomPaint(
            size: Size.square(widget.size),
            painter: _FoxPainter(_c.value > 0.92),
          ),
        ),
      );
}

class _FoxPainter extends CustomPainter {
  final bool blink;
  _FoxPainter(this.blink);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final orange = Paint()..color = const Color(0xFFF47B20);
    final white = Paint()..color = Colors.white;
    final dark = Paint()..color = const Color(0xFF0E1726);
    Path shape(List<double> p) {
      final path = Path()..moveTo(p[0], p[1]);
      for (int i = 2; i < p.length; i += 2) {
        path.lineTo(p[i], p[i + 1]);
      }
      return path..close();
    }

    canvas.drawPath(shape([10, 6, 42, 28, 16, 48]), orange);
    canvas.drawPath(shape([90, 6, 58, 28, 84, 48]), orange);
    canvas.drawPath(
        shape([50, 20, 88, 42, 94, 62, 50, 94, 6, 62, 12, 42]), orange);
    canvas.drawPath(
        shape([6, 62, 36, 60, 50, 72, 64, 60, 94, 62, 50, 94]), white);
    canvas.drawPath(shape([13, 39, 87, 39, 90, 48, 10, 48]), dark);
    for (final x in [35.0, 65.0]) {
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(x, 57), width: 8, height: blink ? 2 : 10),
          dark);
    }
    canvas.drawOval(
        Rect.fromCenter(center: const Offset(50, 80), width: 14, height: 9),
        dark);
  }

  @override
  bool shouldRepaint(_FoxPainter old) => old.blink != blink;
}
