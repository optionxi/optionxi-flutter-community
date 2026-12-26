import 'dart:math' as math;
import 'dart:ui' show ClipOp;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:optionxi/components/cust_xi_fox.dart';

const _purple = Color(0xFF4C0185);
const _ring = Color(0xFF2E0249);
const _deep = Color(0xFF1C0136);
const _logo = AssetImage('assets/images/splash_logo.png');

/// Progress of [t] inside the window a..b, eased.
double _seg(double t, double a, double b, [Curve c = Curves.linear]) =>
    c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

class Splash extends StatefulWidget {
  final Widget child;
  const Splash({super.key, required this.child});

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with TickerProviderStateMixin {
  static bool _played = false; // intro runs once per app launch
  late final _intro = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300));
  late final _exit = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 300));
  bool _showChild = _played;
  bool _done = _played;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || _done) return;
    _started = true;
    _start();
  }

  Future<void> _start() async {
    final still = MediaQuery.of(context).disableAnimations;
    await precacheImage(_logo, context);
    FlutterNativeSplash.remove();
    if (!mounted) return;
    if (still) {
      _intro.value = 1;
      await Future.delayed(const Duration(milliseconds: 500));
    } else {
      await _intro.forward();
    }
    if (!mounted) return;
    // build the app behind the splash first, then fade: no blank gap
    setState(() => _showChild = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _exit.forward();
    if (!mounted) return;
    _played = true;
    setState(() => _done = true);
  }

  @override
  void dispose() {
    _intro.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Colors.white),
          if (_showChild)
            KeyedSubtree(key: const ValueKey('app'), child: widget.child),
          if (!_done)
            FadeTransition(
              key: const ValueKey('splash'),
              opacity: ReverseAnimation(_exit),
              child: ScaleTransition(
                scale: Tween(begin: 1.0, end: 1.25).animate(
                    CurvedAnimation(parent: _exit, curve: Curves.easeIn)),
                child: Material(
                  color: Colors.white,
                  child: AnimatedBuilder(
                    animation: _intro,
                    builder: (context, _) => _frame(_intro.value),
                  ),
                ),
              ),
            ),
        ],
      );

  Widget _frame(double t) {
    final hop = _seg(t, .45, .85, Curves.easeOutBack);
    final mix = _seg(t, .18, .34); // logo turns white as the fill reaches it
    final text = Color.lerp(_purple, Colors.white, mix)!;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: t > .45 ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: CustomPaint(
        painter: _Fill(_seg(t, .08, .55, Curves.easeInOutCubic)),
        child: SizedBox.expand(
          child: Stack(
            alignment: Alignment.center,
            children: [
              // starts identical to the native splash, then the rings spin
              Transform.scale(
                scale: 1 + .08 * math.sin(math.pi * _seg(t, .65, .95)),
                child: CustomPaint(
                  foregroundPainter:
                      _Rings(t, Color.lerp(_ring, Colors.white, mix)!),
                  child: SizedBox.square(
                    dimension: 192,
                    child: ClipRect(
                      clipper: const _TextBand(),
                      // keeps the dark letters, drops the white behind them
                      child: ColorFiltered(
                        colorFilter: ColorFilter.matrix([
                          0,
                          0,
                          0,
                          0,
                          text.r * 255,
                          0,
                          0,
                          0,
                          0,
                          text.g * 255,
                          0,
                          0,
                          0,
                          0,
                          text.b * 255,
                          0,
                          -1,
                          0,
                          1,
                          0,
                        ]),
                        child: const Image(image: _logo),
                      ),
                    ),
                  ),
                ),
              ),
              if (t > .45)
                Transform.translate(
                  offset: Offset(0, -156 + 60 * (1 - hop)),
                  child: Transform.scale(
                      scale: math.max(0, hop), child: const XiFox(size: 96)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Purple flood from the logo outwards, with large faint rings.
class _Fill extends CustomPainter {
  final double p;
  _Fill(this.p);

  @override
  void paint(Canvas canvas, Size size) {
    if (p <= 0) return;
    final c = size.center(Offset.zero);
    final full = c.distance;
    final area = Rect.fromCircle(center: c, radius: full);
    canvas.drawCircle(
        c,
        full * p,
        Paint()
          ..shader = const RadialGradient(colors: [_purple, _deep])
              .createShader(area));

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 28
      ..color = Colors.white.withValues(alpha: .05);
    for (final r in const [170.0, 250.0, 330.0, 410.0]) {
      if (r < full * p) canvas.drawCircle(c, r * (.9 + .1 * p), ring);
    }
  }

  @override
  bool shouldRepaint(_Fill old) => old.p != p;
}

/// Keeps only the "OPTION XI" strip of the logo (measured on the 768px asset).
class _TextBand extends CustomClipper<Rect> {
  const _TextBand();

  @override
  Rect getClip(Size s) =>
      Rect.fromLTRB(0, s.height * 290 / 768, s.width, s.height * 445 / 768);

  @override
  bool shouldReclip(_TextBand old) => false;
}

class _Rings extends CustomPainter {
  final double t;
  final Color color;
  _Rings(this.t, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 768);
    const c = Offset(388.5, 388.5);
    final paint = Paint()..style = PaintingStyle.stroke;

    canvas.clipRect(const Rect.fromLTRB(-100, 283, 868, 451),
        clipOp: ClipOp.difference);
    paint
      ..strokeWidth = 42.5
      ..color = color;
    const radii = [319.5, 255.5, 192.0];
    for (int i = 0; i < 3; i++) {
      final p = _seg(t, .03 + i * .08, .7 + i * .08, Curves.easeInOutCubic);
      final dir = i.isEven ? 1 : -1;
      canvas.drawArc(
          Rect.fromCircle(center: c, radius: radii[i]),
          -math.pi / 2 + dir * 2 * math.pi * p,
          2 * math.pi - 4.4 * math.sin(math.pi * p),
          false,
          paint);
    }
  }

  @override
  bool shouldRepaint(_Rings old) => old.t != t;
}
