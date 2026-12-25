// OptionXi — streak_card_widget.dart (v4)
// Signature element: the last 7 days drawn as candlesticks.
// Public API unchanged: StreakCard(), StreakMiniCard().

import 'package:flutter/material.dart';
import 'package:optionxi/Main_Pages/Achivements/fastapi_achivement.dart';
import 'package:optionxi/Main_Pages/Achivements/streak_card_loading.dart';

const _milestones = [3, 7, 30, 365];

class StreakColors {
  final bool dark;
  StreakColors(BuildContext c)
      : dark = Theme.of(c).brightness == Brightness.dark;

  Color get surface => dark ? const Color(0xFF141925) : Colors.white;
  Color get line => dark ? const Color(0xFF283044) : const Color(0xFFE4E8F1);
  Color get fill => dark ? const Color(0xFF222A3B) : const Color(0xFFEDF0F7);
  Color get ink => dark ? const Color(0xFFF3F5FA) : const Color(0xFF101526);
  Color get sub => dark ? const Color(0xFF98A2BA) : const Color(0xFF596280);
  Color get accent => dark ? const Color(0xFFFF9A52) : const Color(0xFFF26A0F);

  BoxDecoration get card => BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: line),
      );
}

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

class _Streak {
  final int days;
  final DateTime today = _day(DateTime.now());
  final DateTime? last;

  _Streak(StreakState s)
      : days = s.streakDays,
        last = s.lastActiveDate == null ? null : _day(s.lastActiveDate!);

  bool get doneToday => last == today;
  int? get next => _milestones.where((m) => days < m).firstOrNull;
  int get previous => _milestones.where((m) => days >= m).lastOrNull ?? 0;
  double get toNext =>
      next == null ? 1 : (days - previous) / (next! - previous);

  /// True if [d] falls inside the run that ends on the last active date.
  bool activeOn(DateTime d) {
    if (last == null || d.isAfter(last!)) return false;
    return last!.difference(d).inDays < days;
  }

  String get goal {
    if (next == null) return 'Every streak badge earned';
    final left = next! - days;
    return '$left more day${left == 1 ? '' : 's'} to your $next-day badge';
  }

  String get status {
    if (doneToday) return 'Today counted';
    if (days == 0) return 'Start today';
    return 'Today pending';
  }
}

/// Seven candles, oldest first. Filled = active, outlined = not.
class _Candles extends StatelessWidget {
  final _Streak s;
  final StreakColors c;
  const _Candles(this.s, this.c);

  @override
  Widget build(BuildContext context) {
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Row(
      children: List.generate(7, (i) {
        final d = s.today.subtract(Duration(days: 6 - i));
        final on = s.activeOn(d);
        final isToday = i == 6;
        return Expanded(
          child: Semantics(
            label: '${letters[d.weekday - 1]} ${on ? 'active' : 'not active'}',
            excludeSemantics: true,
            child: Column(children: [
              SizedBox(
                height: 48,
                child: Stack(alignment: Alignment.center, children: [
                  Container(width: 2, color: on ? c.accent : c.line),
                  Container(
                    width: 14,
                    height: 32,
                    decoration: BoxDecoration(
                      color: on ? c.accent : c.surface,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: on || isToday ? c.accent : c.line,
                        width: 1.5,
                      ),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 6),
              Text(letters[d.weekday - 1],
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                      color: isToday ? c.ink : c.sub)),
            ]),
          ),
        );
      }),
    );
  }
}

Widget _bar(double value, StreakColors c, double height) => ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => LinearProgressIndicator(
          value: v,
          minHeight: height,
          color: c.accent,
          backgroundColor: c.fill,
        ),
      ),
    );

class StreakCard extends StatefulWidget {
  final StreakState? streakState;
  final List<Achievement>? streakAchs;
  const StreakCard({super.key, this.streakState, this.streakAchs});

  @override
  State<StreakCard> createState() => _StreakCardState();
}

class _StreakCardState extends State<StreakCard> {
  StreakState? _state;
  List<Achievement> _achs = [];

  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final state =
          widget.streakState ?? await AchievementClient.fetchStreakState();
      final all = widget.streakAchs ?? await AchievementClient.fetchAll();
      _state = state;
      _achs =
          all.where((a) => a.category == AchievementCategory.streak).toList();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const StreakCardSkeleton();
    if (_state == null) return const SizedBox.shrink();

    final c = StreakColors(context);
    final s = _Streak(_state!);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: c.card,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Text('${s.days}',
              style: TextStyle(
                  fontSize: 48,
                  height: 1,
                  letterSpacing: -2,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: c.ink)),
          const SizedBox(width: 10),
          Expanded(
            child: Text('day streak',
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600, color: c.sub)),
          ),
          Icon(
              s.doneToday ? Icons.check_circle_rounded : Icons.schedule_rounded,
              size: 16,
              color: c.accent),
          const SizedBox(width: 5),
          Text(s.status,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: c.ink)),
        ]),
        const SizedBox(height: 18),
        _Candles(s, c),
        const SizedBox(height: 18),
        _bar(s.toNext, c, 8),
        const SizedBox(height: 10),
        Text(s.goal,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: c.ink)),
        const SizedBox(height: 14),
        Row(
          children: _milestones.map((m) {
            final earned = s.days >= m ||
                _achs.any((a) => a.isUnlocked && a.progressMax == m);
            return Expanded(
              child: Row(children: [
                Icon(
                    earned
                        ? Icons.local_fire_department_rounded
                        : Icons.lock_outline_rounded,
                    size: 14,
                    color: earned ? c.accent : c.sub),
                const SizedBox(width: 4),
                Text('$m days',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: earned ? c.ink : c.sub)),
              ]),
            );
          }).toList(),
        ),
      ]),
    );
  }
}

class StreakMiniCard extends StatefulWidget {
  const StreakMiniCard({super.key});

  @override
  State<StreakMiniCard> createState() => _StreakMiniCardState();
}

class _StreakMiniCardState extends State<StreakMiniCard> {
  late final Future<StreakState> _future = AchievementClient.fetchStreakState();

  @override
  Widget build(BuildContext context) => FutureBuilder<StreakState>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const StreakMiniCardSkeleton();
          }
          if (!snap.hasData) return const SizedBox.shrink();

          final c = StreakColors(context);
          final s = _Streak(snap.data!);

          return Container(
            margin: const EdgeInsets.fromLTRB(14, 6, 14, 2),
            padding: const EdgeInsets.all(14),
            decoration: c.card,
            child: Row(children: [
              Icon(Icons.local_fire_department_rounded,
                  size: 26, color: c.accent),
              const SizedBox(width: 6),
              Text('${s.days}',
                  style: TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w800, color: c.ink)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.goal,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: c.ink)),
                      const SizedBox(height: 8),
                      _bar(s.toNext, c, 5),
                    ]),
              ),
            ]),
          );
        },
      );
}
