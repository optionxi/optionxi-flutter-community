import 'package:flutter/material.dart';

class StockTradingSkeleton extends StatefulWidget {
  final bool isDark;

  const StockTradingSkeleton({Key? key, required this.isDark})
      : super(key: key);

  @override
  State<StockTradingSkeleton> createState() => _StockTradingSkeletonState();
}

class _StockTradingSkeletonState extends State<StockTradingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Color get _surface => widget.isDark ? const Color(0xFF15181D) : Colors.white;
  Color get _base =>
      widget.isDark ? const Color(0xFF232830) : const Color(0xFFE6E9ED);
  Color get _glow =>
      widget.isDark ? const Color(0xFF343B45) : const Color(0xFFF5F7F9);

  // Sweeps one highlight across all the placeholders inside a card.
  Widget _shimmer(Widget child) => AnimatedBuilder(
        animation: _c,
        child: child,
        builder: (_, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (r) => LinearGradient(
            colors: [_base, _glow, _base],
            stops: const [0.35, 0.5, 0.65],
            transform: _Slide(_c.value * 2 - 1),
          ).createShader(r),
          child: child,
        ),
      );

  Widget _bone(double w, double h, [double r = 8]) => Container(
        width: w,
        height: h,
        decoration:
            BoxDecoration(color: _base, borderRadius: BorderRadius.circular(r)),
      );

  Widget _card(Widget child, {double radius = 20, double pad = 16}) =>
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: EdgeInsets.all(pad),
        decoration: BoxDecoration(
            color: _surface, borderRadius: BorderRadius.circular(radius)),
        child: _shimmer(child),
      );

  Widget _split(Widget a, Widget b) =>
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [a, b]);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading order screen',
      child: Column(children: [
        Expanded(
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            children: [
              // Price header
              _card(Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _bone(170, 34),
                    const SizedBox(height: 10),
                    _bone(96, 14),
                    const SizedBox(height: 18),
                    _bone(double.infinity, 4, 2),
                    const SizedBox(height: 10),
                    _split(_bone(84, 12), _bone(84, 12)),
                  ])),
              // Buy / Sell switch
              _card(
                  Row(children: [
                    Expanded(child: _bone(double.infinity, 44, 22)),
                    const Expanded(child: SizedBox()),
                  ]),
                  radius: 26,
                  pad: 4),
              // Quantity
              _card(Column(children: [
                _split(_bone(40, 40, 20), _bone(40, 40, 20)),
                const SizedBox(height: 14),
                _bone(56, 12),
                const SizedBox(height: 20),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < 4; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: _bone(48, 32),
                    ),
                ]),
              ])),
              // Order summary
              _card(Column(children: [
                for (var i = 0; i < 4; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: _split(_bone(104, 14), _bone(72, 14)),
                  ),
              ])),
            ],
          ),
        ),
        // Swipe button
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: _shimmer(_bone(double.infinity, 60, 30)),
        ),
      ]),
    );
  }
}

class _Slide extends GradientTransform {
  final double offset;
  const _Slide(this.offset);

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * offset, 0, 0);
}
