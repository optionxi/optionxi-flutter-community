// OptionXi — streak_card_loading.dart (v4). Mirrors the v4 card layout.

import 'package:flutter/material.dart';
import 'package:optionxi/Main_Pages/Achivements/streak_card_widget.dart';

/// Gentle opacity pulse over plain blocks.
class _Pulse extends StatefulWidget {
  final Widget child;
  const _Pulse({required this.child});

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
      opacity: Tween(begin: 0.5, end: 1.0).animate(_c), child: widget.child);
}

Widget _block(StreakColors c, double h, [double? w]) => Container(
      height: h,
      width: w ?? double.infinity,
      decoration:
          BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(6)),
    );

class StreakCardSkeleton extends StatelessWidget {
  const StreakCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = StreakColors(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: c.card,
      child: _Pulse(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _block(c, 48, 150),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(7, (_) => _block(c, 70, 14)),
          ),
          const SizedBox(height: 18),
          _block(c, 8),
          const SizedBox(height: 10),
          _block(c, 17, 210),
          const SizedBox(height: 14),
          _block(c, 15),
        ]),
      ),
    );
  }
}

class StreakMiniCardSkeleton extends StatelessWidget {
  const StreakMiniCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = StreakColors(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 2),
      padding: const EdgeInsets.all(14),
      decoration: c.card,
      child: _Pulse(child: _block(c, 39)),
    );
  }
}
