// ============================================================
//  OptionXi — act_learn_optionxi.dart   (v4)
//
//  What's new vs v3
//  • ONE "START" bubble for the whole course (the first unlocked,
//    unfinished lesson) instead of one per unlocked lesson
//  • Path handles any number of lessons per module (smooth sine
//    winding instead of a fixed offset table) and any number of modules
//  • New path-screen skeleton: mirrors the real layout (progress header,
//    quest cards, two unit banners, winding nodes + START bubble) with a
//    proper left→right shimmer sweep
//  • Refresh keeps the existing path on screen (no skeleton flash after
//    finishing a lesson or pull-to-refresh)
//  • Nodes have a real "press down" 3D tap, START bubble bobs
//  • Lesson "action route" button now works reliably (see
//    _openActionRoute): checks the route is registered with GetX, falls
//    back to the plain Navigator if the app root is a MaterialApp, and
//    shows a message instead of silently doing nothing
// ============================================================

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:optionxi/Main_Pages/Learning/act_lessons_leaderboard.dart';
import 'package:optionxi/Main_Pages/Learning/quest_sheet.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:optionxi/Main_Pages/Learning/fastapi_onboarding.dart';
import 'package:optionxi/Main_Pages/SubscriptionsRazorpay/act_subscription_razorpay.dart';

// ─────────────────────────────────────────────────────────────
// Type-safe route names. Register every route a lesson's
// `action_route` can point to in GetMaterialApp.getPages, e.g.
//
//   GetPage(name: '/screeners', page: () => const ScreenerPage()),
//
// The backend's `action_route` must match a registered name exactly.
// ─────────────────────────────────────────────────────────────

abstract class AppRoutes {
  AppRoutes._();
  static const String home = '/';
}

/// Opens a route coming from the backend (`lesson.actionRoute`).
///
/// Why the old `Get.toNamed(route)` call "did nothing":
///  • if the route isn't registered in `getPages`, GetX silently opens its
///    unknown-route page (or nothing at all);
///  • if the app root is a plain `MaterialApp`, GetX has no navigator.
/// This handles both cases and reports problems to the user.
Future<bool> _openActionRoute(BuildContext context, String? rawRoute) async {
  var route = rawRoute?.trim() ?? '';
  if (route.isEmpty) return false;
  if (!route.startsWith('/')) route = '/$route';

  final messenger = ScaffoldMessenger.of(context);
  bool fail(String msg) {
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(msg),
      ),
    );
    return false;
  }

  try {
    if (Get.key.currentState != null) {
      // GetMaterialApp is the root: make sure the route exists.
      if (Get.routeTree.matchRoute(route).route == null) {
        return fail('This page isn\'t available in your app version yet.');
      }
      await Get.toNamed(route, preventDuplicates: false);
    } else {
      // Plain MaterialApp root: use the regular navigator.
      await Navigator.of(context).pushNamed(route);
    }
    return true;
  } catch (_) {
    return fail('Couldn\'t open that page. Please try again.');
  }
}
// ─────────────────────────────────────────────────────────────
// Brand palette (Duolingo-flavoured)
// ─────────────────────────────────────────────────────────────

class DColors {
  DColors._();

  static const green = Color(0xFF0F9D6E);
  static const greenDark = Color(0xFF0B7A55);
  static const blue = Color(0xFF2F5BFF);
  static const blueDark = Color(0xFF2146D1);
  static const red = Color(0xFFFF4B4B);
  static const redDark = Color(0xFFEA2B2B);
  static const orange = Color(0xFFFF9600);
  static const gold = Color(0xFFF5A524);
  static const purple = Color(0xFF0E1726);
  static const ink = Color(0xFF0E1726);
  static const grey = Color(0xFF667085);
  static const border = Color(0xFFE4E7EC);
  static const lockedFill = Color(0xFFEEF0F4);
  static const scaffold = Color(0xFFF5F7FB);
  static const cardBlue = Color(0xFFEAF0FF);
  static const cardGreen = Color(0xFFE3F6EE);
  static const skeletonBase = Color(0xFFEBEBEB);
  static const skeletonHighlight = Color(0xFFF8F8F8);
}

// ─────────────────────────────────────────────────────────────
// Flat button
// ─────────────────────────────────────────────────────────────

class DButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final Color color, shadow, textColor;
  final IconData? icon;
  final bool uppercase;
  final double height;

  const DButton({
    super.key,
    required this.text,
    this.onPressed,
    this.color = DColors.blue,
    this.shadow = DColors.blueDark,
    this.textColor = Colors.white,
    this.icon,
    this.uppercase = false,
    this.height = 52,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: height,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: color,
            foregroundColor: textColor,
            side: color == Colors.white
                ? const BorderSide(color: DColors.border)
                : null,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16)),
              ),
            ],
          ),
        ),
      );
}

// ─────────────────────────────────────────────────────────────
// Mascot and loader
// ─────────────────────────────────────────────────────────────

/// Runs a looping 0..1 value; still when the user turns animations off.
class _Loop extends StatefulWidget {
  final Widget Function(double t) builder;
  const _Loop(this.builder);

  @override
  State<_Loop> createState() => _LoopState();
}

class _LoopState extends State<_Loop> with SingleTickerProviderStateMixin {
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
      animation: _c, builder: (_, __) => widget.builder(_c.value));
}

/// Xi the fox, drawn in code so no image asset is needed.
class _Fox extends StatelessWidget {
  final double size;
  const _Fox({this.size = 64});

  @override
  Widget build(BuildContext context) => _Loop((t) => Transform.translate(
        offset: Offset(0, math.sin(t * 2 * math.pi) * 3),
        child: CustomPaint(
            size: Size.square(size), painter: _FoxPainter(t > 0.92)),
      ));
}

class _FoxPainter extends CustomPainter {
  final bool blink;
  _FoxPainter(this.blink);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final orange = Paint()..color = const Color(0xFFF47B20);
    final white = Paint()..color = Colors.white;
    final dark = Paint()..color = DColors.ink;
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
    // ninja headband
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

/// Fox above a row of candles that rise and fall.
class _Loader extends StatelessWidget {
  final String text;
  const _Loader(this.text);

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _Fox(size: 88),
            const SizedBox(height: 16),
            SizedBox(
              height: 40,
              child: _Loop((t) => Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (int i = 0; i < 5; i++)
                        Container(
                          width: 9,
                          height: 12 +
                              28 * math.sin(math.pi * ((t + i * 0.15) % 1)),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: i == 2 ? DColors.blue : DColors.green,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  )),
            ),
            const SizedBox(height: 14),
            Text(text,
                style: const TextStyle(
                    color: DColors.grey, fontWeight: FontWeight.w700)),
          ],
        ),
      );
}

// ─────────────────────────────────────────────────────────────
// PAGE: the path
// ─────────────────────────────────────────────────────────────

class LearnOptionXIPage extends StatefulWidget {
  const LearnOptionXIPage({super.key});

  @override
  State<LearnOptionXIPage> createState() => _LearnOptionXIPageState();
}

class _LearnOptionXIPageState extends State<LearnOptionXIPage> {
  List<OnboardingModule>? _modules;
  bool _isPremium = false;
  bool _failed = false;
  int _version = 0;
  int? _doneCount;
  bool _scrolled = false;
  String? _unitKey;

  void _openMap(List<OnboardingModule> modules, String shownKey) {
    showModalBottomSheet<String>(
      context: context,
      backgroundColor: DColors.scaffold,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheet).size.height * 0.75),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              const Text('Choose a unit', style: _h2),
              const SizedBox(height: 12),
              for (int i = 0; i < modules.length; i++)
                Card(
                  elevation: 0,
                  color: modules[i].key == shownKey
                      ? DColors.cardBlue
                      : Colors.white,
                  child: ListTile(
                    onTap: () => Navigator.pop(sheet, modules[i].key),
                    leading: CircularProgressIndicator(
                      value: modules[i].progress,
                      strokeWidth: 5,
                      backgroundColor: DColors.border,
                      color: _unitColors[i % _unitColors.length],
                    ),
                    title: Text(modules[i].title,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                            '${modules[i].lessons.where((l) => l.completed).length} of ${modules[i].lessons.length} lessons'),
                        if (_premiumLabel(modules[i]) != null)
                          _PremiumTag(_premiumLabel(modules[i])!),
                      ],
                    ),
                    trailing: modules[i].progress == 1
                        ? const Icon(Icons.emoji_events_rounded,
                            color: DColors.gold)
                        : const Icon(Icons.chevron_right_rounded),
                  ),
                ),
            ],
          ),
        ),
      ),
    ).then((key) {
      if (key == null || !mounted) return;
      setState(() {
        _unitKey = key;
        _scrolled = false;
      });
      _afterLoad(_modules!);
    });
  }

  final _currentKey = GlobalKey();

  void _afterLoad(List<OnboardingModule> modules) {
    final done =
        modules.expand((m) => m.lessons).where((l) => l.completed).length;
    final improved = _doneCount != null && done > _doneCount!;
    _doneCount = done;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (improved) _celebrate(context);
      final target = _currentKey.currentContext;
      if (target != null && (!_scrolled || improved)) {
        _scrolled = true;
        Scrollable.ensureVisible(target,
            alignment: 0.4, duration: const Duration(milliseconds: 600));
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the path. If data is already on screen it stays there while
  /// the refresh runs — the skeleton only shows on the very first load.
  Future<void> _load() async {
    try {
      final (modules, isPremium) = await OnboardingClient.fetchLessons();
      if (!mounted) return;
      setState(() {
        _modules = modules;
        _isPremium = isPremium;
        _failed = false;
        _version++;
      });
      _afterLoad(_modules!);
    } catch (_) {
      if (!mounted) return;
      if (_modules == null) setState(() => _failed = true);
    }
  }

  void _retry() {
    setState(() => _failed = false);
    _load();
  }

  /// The single lesson that gets the START bubble: the first one that is
  /// unlocked and not yet completed, across the whole course.
  String? _currentLessonId(List<OnboardingModule> modules) {
    for (final m in modules) {
      for (final l in m.lessons) {
        if (!l.completed && !l.locked) return l.id;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DColors.scaffold,
      appBar: AppBar(
        backgroundColor: DColors.scaffold,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded,
              color: DColors.ink, size: 26),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: const Text(
          'Learn',
          style: TextStyle(
            color: DColors.ink,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Leaderboard',
            icon: const Icon(Icons.emoji_events_rounded, color: DColors.gold),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const LeaderboardPage())),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final modules = _modules;
    if (modules == null) {
      return _failed
          ? _ErrorState(onRetry: _retry)
          : const _Loader('Mapping your path...');
    }

    final allLessons = modules.expand((m) => m.lessons).toList();
    if (modules.isEmpty) {
      return _ErrorState(onRetry: _retry, message: 'No lessons yet.');
    }
    // stay on the chosen unit; first visit opens the one in progress
    final nextId = _currentLessonId(modules);
    var index = modules.indexWhere((m) => m.key == _unitKey);
    if (index < 0) {
      index = modules.indexWhere((m) => m.lessons.any((l) => l.id == nextId));
      if (index < 0) index = 0;
      _unitKey = modules[index].key;
    }
    final shown = modules[index];
    final currentId = _currentLessonId([shown]);

    return Column(
      children: [
        _TodayPanel(version: _version),
        _UnitHeader(
          index: index,
          count: modules.length,
          module: shown,
          onTap: () => _openMap(modules, shown.key),
        ),
        Expanded(
          child: RefreshIndicator(
            color: DColors.blue,
            onRefresh: _load,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 60),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Unit(
                    index: index,
                    module: shown,
                    currentId: currentId,
                    currentKey: _currentKey,
                    onOpen: (l) => _openLesson(context, l, _load),
                  ),
                  if (shown.progress == 1 && index + 1 < modules.length)
                    DButton(
                      text: 'Next unit: ${modules[index + 1].title}',
                      onPressed: () => setState(() {
                        _unitKey = modules[index + 1].key;
                      }),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  final VoidCallback onRetry;
  final String message;
  const _ErrorState({
    required this.onRetry,
    this.message = "Couldn't load your lessons.",
  });

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _Fox(size: 80),
              const SizedBox(height: 14),
              Text(message, textAlign: TextAlign.center, style: _h2),
              const SizedBox(height: 6),
              const Text('Check your connection and try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: DColors.grey)),
              const SizedBox(height: 18),
              SizedBox(
                width: 180,
                child: DButton(text: 'Try again', onPressed: onRetry),
              ),
            ],
          ),
        ),
      );
}

const _h2 =
    TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: DColors.ink);

BoxDecoration _card([Color color = Colors.white]) =>
    BoxDecoration(color: color, borderRadius: BorderRadius.circular(20));

// ─────────────────────────────────────────────────────────────
// Today: streak, next lesson, daily quests
// ─────────────────────────────────────────────────────────────

class _TodayPanel extends StatefulWidget {
  final int version;
  const _TodayPanel({
    required this.version,
  });

  @override
  State<_TodayPanel> createState() => _TodayPanelState();
}

class _TodayPanelState extends State<_TodayPanel> {
  ({bool locked, List<DailyQuest> quests, int streak, int xp})? _day;
  bool _expanded = false;
  bool _failed = false;
  String? _activeQuest;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_TodayPanel old) {
    super.didUpdateWidget(old);
    if (old.version != widget.version) _load();
  }

  Future<void> _load() async {
    try {
      final day = await OnboardingClient.fetchToday();
      if (mounted)
        setState(() {
          _day = day;
          _failed = false;
        });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Opens the quiz. The user looks the answer up on the linked page.
  Future<void> _act(DailyQuest quest) async {
    // one quiz flow at a time: the reload after returning takes a moment
    if (_activeQuest != null) return;
    setState(() => _activeQuest = quest.id);
    try {
      await _runQuest(quest);
    } finally {
      if (mounted) setState(() => _activeQuest = null);
    }
  }

  Future<void> _runQuest(DailyQuest quest) async {
    DailyQuest? q = quest;
    while (q != null && !q.completed && q.attemptsLeft > 0) {
      final current = q;
      final go = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.white,
        builder: (_) => QuestSheet(quest: current),
      );
      if (!mounted || go != true) break;
      final opened = await _openActionRoute(context, current.actionRoute);
      if (!mounted || !opened) break;
      await _load();
      q = null;
      for (final x in _day?.quests ?? const <DailyQuest>[]) {
        if (x.id == quest.id) q = x;
      }
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final day = _day;
    const bold = TextStyle(fontWeight: FontWeight.w800, color: DColors.ink);
    final quests = day?.quests ?? const <DailyQuest>[];
    final done = quests.where((q) => q.completed).length;

    Widget stat(IconData icon, Color color, String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 4),
            Text(text, style: bold.copyWith(fontSize: 16)),
          ],
        );

    return Material(
      color: Colors.white,
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  stat(Icons.local_fire_department_rounded, DColors.gold,
                      '${day?.streak ?? '-'}'),
                  stat(
                      Icons.bolt_rounded, DColors.blue, '${day?.xp ?? '-'} XP'),
                  stat(Icons.flag_rounded, DColors.green,
                      'Quests $done/${quests.length}'),
                  Icon(_expanded ? Icons.expand_less : Icons.expand_more,
                      color: DColors.grey),
                ],
              ),
            ),
          ),
          LinearProgressIndicator(
            value: quests.isEmpty ? 0 : done / quests.length,
            minHeight: 4,
            color: DColors.green,
            backgroundColor: DColors.border,
          ),
          if (_expanded) ...[
            if (_failed)
              TextButton(
                  onPressed: _load,
                  child: const Text("Couldn't load quests. Retry"))
            else if (day != null && day.locked)
              const Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('Daily quests come with Premium.'))
            else if (day != null && quests.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(14),
                  child: Text("Today's quizzes aren't ready yet."))
            else
              for (final q in quests)
                Container(
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  decoration:
                      _card(q.completed ? DColors.cardGreen : DColors.scaffold),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          q.completed ? DColors.gold : DColors.cardBlue,
                      child: Icon(
                        q.completed ? Icons.star_rounded : Icons.redeem_rounded,
                        color: q.completed ? Colors.white : DColors.blue,
                      ),
                    ),
                    title: Text(q.title, style: bold.copyWith(fontSize: 15)),
                    subtitle: Text(q.completed
                        ? '${q.xpReward} XP earned'
                        : q.attemptsLeft <= 0
                            ? 'No tries left. New quiz tomorrow.'
                            : 'Reward: ${q.xpReward} XP'),
                    trailing: q.completed || q.attemptsLeft <= 0
                        ? null
                        : FilledButton(
                            onPressed:
                                _activeQuest == null ? () => _act(q) : null,
                            child: _activeQuest == q.id
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Text('Solve'),
                          ),
                  ),
                ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Daily quiz sheet. Pops `true` when the user wants to open the page.
// ─────────────────────────────────────────────────────────────

class _QuestSheet extends StatefulWidget {
  final DailyQuest quest;
  const _QuestSheet({required this.quest});

  @override
  State<_QuestSheet> createState() => _QuestSheetState();
}

class _QuestSheetState extends State<_QuestSheet> {
  String? _selected;
  String? _message;
  bool _busy = false;
  bool _done = false;
  late int _left = widget.quest.attemptsLeft;

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      final r = await OnboardingClient.answerQuest(widget.quest.id, _selected!);
      if (!mounted) return;
      setState(() {
        _left = r.attemptsLeft;
        _done = r.correct || r.attemptsLeft <= 0;
        _message = r.correct
            ? 'Correct! +${r.xp} XP'
            : _done
                ? 'Not quite. Try a new quiz tomorrow.'
                : 'Not quite. Open the page and check again.';
        _selected = null;
      });
      if (r.correct) _celebrate(context);
    } catch (_) {
      if (mounted) {
        setState(() => _message = "Couldn't check that. Close and try again.");
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quest;
    const ink = TextStyle(color: DColors.ink);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(q.title,
                style: ink.copyWith(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(q.description, style: ink.copyWith(height: 1.5)),
            const SizedBox(height: 14),
            Text(q.prompt, style: ink.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final o in q.options)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: DColors.ink,
                    backgroundColor:
                        _selected == o ? DColors.cardBlue : Colors.white,
                    side: BorderSide(
                        color: _selected == o ? DColors.blue : DColors.border,
                        width: 2),
                    padding: const EdgeInsets.all(14),
                  ),
                  onPressed: _done || _busy
                      ? null
                      : () => setState(() => _selected = o),
                  child: Text(o),
                ),
              ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(_message!, textAlign: TextAlign.center, style: ink),
              ),
            if (!_done) ...[
              Text('$_left ${_left == 1 ? 'try' : 'tries'} left',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: DColors.grey)),
              TextButton.icon(
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('Open page to find it'),
              ),
              DButton(
                  text: _busy ? 'Checking...' : 'Check answer',
                  onPressed: _selected == null || _busy ? null : _submit),
            ] else
              DButton(text: 'Close', onPressed: () => Navigator.pop(context)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Premium bottom sheet
// ─────────────────────────────────────────────────────────────

class _PremiumSheet extends StatelessWidget {
  final VoidCallback onSubscribe;
  const _PremiumSheet({required this.onSubscribe});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(
                color: DColors.border, borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(height: 20),
          const Icon(Icons.diamond_rounded, size: 56, color: DColors.gold),
          const SizedBox(height: 12),
          const Text('OptionXI Premium',
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: DColors.ink)),
          const SizedBox(height: 8),
          const Text(
            'Unlock every lesson, remove the grind, get fresh daily quests.',
            textAlign: TextAlign.center,
            style: TextStyle(color: DColors.grey),
          ),
          const SizedBox(height: 20),
          DButton(
            text: 'Subscribe Now',
            color: DColors.gold,
            shadow: DColors.orange,
            onPressed: onSubscribe,
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: const Text('Maybe later',
                style: TextStyle(
                    color: DColors.blue, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// The path
// ─────────────────────────────────────────────────────────────

Future<void> _openLesson(BuildContext context, OnboardingLesson lesson,
    VoidCallback onChanged) async {
  if (lesson.requiresPremium) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheet) => _PremiumSheet(onSubscribe: () {
        Navigator.pop(sheet);
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const SubscriptionScreenRazorPay()));
      }),
    );
    return;
  }
  // every node opens a preview first, locked ones explain why
  final start = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.white,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(lesson.title, textAlign: TextAlign.center, style: _h2),
            const SizedBox(height: 6),
            Text(
                lesson.locked
                    ? 'Finish the lesson before this one to unlock it.'
                    : lesson.completed
                        ? 'Done. A quick review keeps it fresh.'
                        : 'Pass the quiz to earn ${lesson.xpReward} XP.',
                style: const TextStyle(color: DColors.grey)),
            if (!lesson.locked) ...[
              const SizedBox(height: 18),
              DButton(
                  text: lesson.completed ? 'Review' : 'Start',
                  onPressed: () => Navigator.pop(sheet, true)),
            ],
          ],
        ),
      ),
    ),
  );
  if (start != true || !context.mounted) return;
  final changed = await Navigator.push<bool>(context,
      MaterialPageRoute(builder: (_) => LessonDetailPage(lesson: lesson)));
  if (changed == true) onChanged();
}

const _unitColors = [
  Color(0xFF2F5BFF),
  Color(0xFF0F9D6E),
  Color(0xFF7C4DFF),
  Color(0xFFE8710A),
];
const _sway = [0.0, 0.55, 0.8, 0.35, -0.35, -0.8, -0.55];

const _rowH = 172.0;

String? _premiumLabel(OnboardingModule m) {
  final paid = m.lessons.where((l) => l.requiresPremium).length;
  if (paid == 0) return null;
  final free = m.lessons.length - paid;
  return free == 0 ? 'Premium' : '$free free';
}

class _PremiumTag extends StatelessWidget {
  final String label;
  const _PremiumTag(this.label);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
            color: const Color(0xFFFFF1CC),
            borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.workspace_premium_rounded,
              size: 14, color: Color(0xFF8A5A00)),
          const SizedBox(width: 3),
          Text(label,
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF8A5A00))),
        ]),
      );
}

class _UnitHeader extends StatelessWidget {
  final int index, count;
  final OnboardingModule module;
  final VoidCallback onTap;
  const _UnitHeader({
    required this.index,
    required this.count,
    required this.module,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const white = TextStyle(color: Colors.white, fontWeight: FontWeight.w800);
    final done = module.lessons.where((l) => l.completed).length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Material(
        color: _unitColors[index % _unitColors.length],
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text('Unit ${index + 1} of $count',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12)),
                      if (_premiumLabel(module) != null) ...[
                        const SizedBox(width: 8),
                        _PremiumTag(_premiumLabel(module)!),
                      ],
                    ]),
                    Text(module.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: white.copyWith(fontSize: 19)),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: module.progress,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(6),
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                    const SizedBox(height: 4),
                    Text('$done of ${module.lessons.length} lessons done',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(12)),
                child: const Row(children: [
                  Text('Change', style: white),
                  Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Unit extends StatelessWidget {
  final int index;
  final OnboardingModule module;
  final String? currentId;
  final Key currentKey;
  final void Function(OnboardingLesson) onOpen;
  const _Unit({
    required this.index,
    required this.module,
    required this.currentId,
    required this.currentKey,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final color = _unitColors[index % _unitColors.length];
    final lessons = module.lessons;
    final done = lessons.where((l) => l.completed).length;
    final finished = lessons.isNotEmpty && done == lessons.length;

    return Column(
      children: [
        const SizedBox(height: 24), // was 40
        LayoutBuilder(builder: (context, box) {
          final mid = box.maxWidth / 2;
          final swing = mid - 75;
          // the last point is the trophy
          final points = [
            for (int i = 0; i <= lessons.length; i++)
              Offset(mid + swing * _sway[i % _sway.length], i * _rowH + 34),
          ];
          return SizedBox(
            height: points.length * _rowH,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _Trail(
                        points, [for (final l in lessons) l.completed], color),
                  ),
                ),
                for (int i = 0; i < lessons.length; i++) ...[
                  Positioned(
                    left: points[i].dx - 75,
                    top: points[i].dy - 34,
                    width: 150,
                    child: _Node(
                      key: lessons[i].id == currentId ? currentKey : null,
                      lesson: lessons[i],
                      current: lessons[i].id == currentId,
                      color: color,
                      onTap: () => onOpen(lessons[i]),
                    ),
                  ),
                  // fox sits beside the current node, label underneath
                  if (lessons[i].id == currentId)
                    Positioned(
                      left: points[i].dx > mid
                          ? points[i].dx - 128
                          : points[i].dx + 52,
                      top: points[i].dy - 46,
                      width: 76,
                      child: const IgnorePointer(
                        child: Column(children: [
                          _Fox(size: 72),
                          Text('Your turn!',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: DColors.ink)),
                        ]),
                      ),
                    ),
                ],
                Positioned(
                  left: points.last.dx - 60,
                  top: points.last.dy - 34,
                  width: 120,
                  child: Column(children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: finished ? DColors.gold : DColors.border,
                      child: const Icon(Icons.emoji_events_rounded,
                          size: 36, color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    Text(finished ? 'Unit mastered' : 'Unit trophy',
                        style: const TextStyle(
                            color: DColors.grey, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

/// Solid line for ground covered, dashed for what's ahead.
class _Trail extends CustomPainter {
  final List<Offset> points;
  final List<bool> done;
  final Color color;
  _Trail(this.points, this.done, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    for (int i = 0; i < points.length - 1; i++) {
      final a = points[i], b = points[i + 1];
      final half = (b.dy - a.dy) / 2;
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(a.dx, a.dy + half, b.dx, b.dy - half, b.dx, b.dy);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..color = done[i] ? color : const Color(0xFFCDD3DF);
      if (done[i]) {
        canvas.drawPath(path, paint);
        continue;
      }
      for (final m in path.computeMetrics()) {
        for (double s = 0; s < m.length; s += 20) {
          canvas.drawPath(m.extractPath(s, s + 7), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Trail old) => true;
}

class _Node extends StatefulWidget {
  final OnboardingLesson lesson;
  final bool current;
  final Color color;
  final VoidCallback onTap;
  const _Node({
    super.key,
    required this.lesson,
    required this.current,
    required this.color,
    required this.onTap,
  });

  @override
  State<_Node> createState() => _NodeState();
}

class _NodeState extends State<_Node> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final l = widget.lesson;
    final face = l.completed
        ? DColors.gold
        : widget.current
            ? widget.color
            : const Color(0xFFDDE1EA);
    final edge = Color.lerp(face, Colors.black, 0.22)!;
    final score = l.quizScore ?? 0;
    final stars = score >= 100 ? 3 : (score >= 80 ? 2 : 1);

    return Column(
      children: [
        Semantics(
          button: true,
          label: l.title,
          child: GestureDetector(
            onTapDown: (_) => setState(() => _down = true),
            onTapCancel: () => setState(() => _down = false),
            onTapUp: (_) {
              setState(() => _down = false);
              HapticFeedback.lightImpact();
              widget.onTap();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              width: 76,
              height: 68,
              margin:
                  EdgeInsets.only(top: _down ? 6 : 0, bottom: _down ? 0 : 6),
              decoration: BoxDecoration(
                color: face,
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: const BorderRadius.all(Radius.elliptical(38, 34)),
                boxShadow: [
                  BoxShadow(color: edge, offset: Offset(0, _down ? 1 : 7)),
                ],
              ),
              child: Icon(
                l.requiresPremium
                    ? Icons.workspace_premium_rounded
                    : l.completed
                        ? Icons.menu_book_rounded
                        : widget.current
                            ? Icons.play_arrow_rounded
                            : Icons.lock_rounded,
                size: 36,
                color:
                    l.completed || widget.current ? Colors.white : DColors.grey,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: DColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (l.completed)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (int i = 0; i < 3; i++)
                      Icon(Icons.star_rounded,
                          size: 16,
                          color: i < stars ? DColors.gold : DColors.border),
                  ],
                ),
              Text(l.title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: l.locked ? DColors.grey : DColors.ink)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Short confetti burst when a new lesson is completed.
void _celebrate(BuildContext context) {
  if (MediaQuery.of(context).disableAnimations) return;
  HapticFeedback.heavyImpact();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1500),
        onEnd: () => entry.remove(),
        builder: (_, t, __) =>
            CustomPaint(size: Size.infinite, painter: _Confetti(t)),
      ),
    ),
  );
  Overlay.of(context).insert(entry);
}

class _Confetti extends CustomPainter {
  final double t;
  _Confetti(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    for (int i = 0; i < 70; i++) {
      final x = size.width * ((i * 0.618) % 1) + (i.isEven ? 30 : -30) * t;
      final y = -20 + size.height * t * (0.5 + (i % 7) / 10);
      final paint = Paint()
        ..color = [..._unitColors, DColors.gold][i % 5]
            .withOpacity((1 - t).clamp(0.0, 1.0));
      canvas.drawRect(Rect.fromLTWH(x, y, 7, 11), paint);
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.t != t;
}

// ─────────────────────────────────────────────────────────────
// LESSON FLOW: read (+ video) → quiz (select only, no grading yet)
//              → Finish → server grades everything at once → result
// ─────────────────────────────────────────────────────────────

class LessonDetailPage extends StatefulWidget {
  final OnboardingLesson lesson;
  const LessonDetailPage({super.key, required this.lesson});

  @override
  State<LessonDetailPage> createState() => _LessonDetailPageState();
}

class _LessonDetailPageState extends State<LessonDetailPage> {
  bool _showQuiz = false;
  bool _submitting = false;
  LessonResult? _result;
  final Map<String, int> _answers = {};

  late Future<LessonContent> _content;

  @override
  void initState() {
    super.initState();
    _content = OnboardingClient.fetchLessonContent(widget.lesson.id);
  }

  /// Called once, when the user taps Finish on the last question.
  /// Nothing is graded before this — the client has no correct answers.
  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      final result =
          await OnboardingClient.submitLesson(widget.lesson.id, _answers);
      if (mounted) setState(() => _result = result);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// "Try again" replays the quiz from question 1.
  void _retry() {
    setState(() {
      _result = null;
      _answers.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final progress = _result != null ? 1.0 : (_showQuiz ? 0.66 : 0.33);

    return Scaffold(
      backgroundColor: DColors.scaffold,
      appBar: AppBar(
        backgroundColor: DColors.scaffold,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded,
              color: DColors.ink, size: 26),
          onPressed: () => Navigator.pop(context, false),
        ),
        titleSpacing: 0,
        title: Text(
          widget.lesson.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: DColors.ink,
            fontWeight: FontWeight.w800,
            fontSize: 17,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(14),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: progress),
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOut,
                builder: (_, v, __) => LinearProgressIndicator(
                  value: v,
                  minHeight: 14,
                  backgroundColor: DColors.border,
                  valueColor: const AlwaysStoppedAnimation(DColors.green),
                ),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: FutureBuilder<LessonContent>(
            future: _content,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const _Loader('Opening your lesson...');
              }
              if (snap.hasError || !snap.hasData) {
                return _ErrorState(
                  message: "Couldn't load this lesson.",
                  onRetry: () => setState(() {
                    _content =
                        OnboardingClient.fetchLessonContent(widget.lesson.id);
                  }),
                );
              }
              final content = snap.data!;

              if (_result != null) {
                return _ResultView(
                  result: _result!,
                  questions: content.quiz,
                  answers: _answers,
                  onContinue: () => Navigator.pop(context, _result!.passed),
                  onRetry: _retry,
                );
              }
              if (_showQuiz) {
                return _QuizView(
                  questions: content.quiz,
                  answers: _answers,
                  onAnswer: (qid, i) => setState(() => _answers[qid] = i),
                  submitting: _submitting,
                  onFinish: _submit,
                );
              }
              return _BodyView(
                body: content.body,
                videoUrl: content.videoUrl,
                lesson: widget.lesson,
                onContinue: () => setState(() => _showQuiz = true),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Reading screen (+ optional YouTube reference video)
// ─────────────────────────────────────────────────────────────

class _BodyView extends StatelessWidget {
  final String body;
  final String? videoUrl;
  final OnboardingLesson lesson;
  final VoidCallback onContinue;
  const _BodyView({
    required this.body,
    required this.onContinue,
    required this.lesson,
    this.videoUrl,
  });

  @override
  Widget build(BuildContext context) {
    final hasAction =
        lesson.actionRoute != null && lesson.actionRoute!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          lesson.title,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: DColors.ink,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (videoUrl != null && videoUrl!.isNotEmpty)
                  _YoutubeReferenceCard(videoUrl: videoUrl!),
                Text(
                  body,
                  style: const TextStyle(
                      fontSize: 17, height: 1.65, color: DColors.ink),
                ),
                // Dynamic action route button, shown right below the body
                if (hasAction) ...[
                  const SizedBox(height: 16),
                  DButton(
                    text: lesson.actionLabel ?? 'Try it now',
                    color: DColors.purple,
                    shadow: const Color(0xFFA85CE0),
                    icon: Icons.rocket_launch_rounded,
                    onPressed: () =>
                        _openActionRoute(context, lesson.actionRoute),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        DButton(
            text: 'Continue',
            icon: Icons.arrow_forward_rounded,
            onPressed: onContinue),
      ],
    );
  }
}

/// Tappable thumbnail + "Watch on YouTube" card (opens in the YouTube app
/// or browser via url_launcher — no embedded player needed).
class _YoutubeReferenceCard extends StatelessWidget {
  final String videoUrl;
  const _YoutubeReferenceCard({required this.videoUrl});

  String? get _videoId {
    final uri = Uri.tryParse(videoUrl);
    if (uri == null) return null;
    if (uri.host.contains('youtu.be')) {
      return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
    }
    if (uri.pathSegments.contains('shorts') ||
        uri.pathSegments.contains('embed')) {
      return uri.pathSegments.isNotEmpty ? uri.pathSegments.last : null;
    }
    return uri.queryParameters['v'];
  }

  Future<void> _open(BuildContext context) async {
    final uri = Uri.tryParse(videoUrl);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the video link')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = _videoId;
    final thumbnail =
        id != null ? 'https://img.youtube.com/vi/$id/hqdefault.jpg' : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GestureDetector(
        onTap: () => _open(context),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: DColors.border),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: thumbnail != null
                      ? Image.network(
                          thumbnail,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Container(color: DColors.lockedFill),
                        )
                      : Container(color: DColors.lockedFill),
                ),
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 32),
                ),
                Positioned(
                  left: 12,
                  bottom: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.ondemand_video_rounded,
                            color: Colors.white, size: 14),
                        SizedBox(width: 4),
                        Text(
                          'Watch on YouTube',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Quiz — one question at a time, selection only. Nothing is marked
// right/wrong here; grading happens server-side after Finish.
// ─────────────────────────────────────────────────────────────

class _QuizView extends StatefulWidget {
  final List<QuizQuestion> questions;
  final Map<String, int> answers;
  final void Function(String questionId, int index) onAnswer;
  final bool submitting;
  final VoidCallback onFinish;

  const _QuizView({
    required this.questions,
    required this.answers,
    required this.onAnswer,
    required this.submitting,
    required this.onFinish,
  });

  @override
  State<_QuizView> createState() => _QuizViewState();
}

class _QuizViewState extends State<_QuizView> {
  int _index = 0;

  QuizQuestion get _q => widget.questions[_index];
  bool get _isLast => _index == widget.questions.length - 1;

  int? get _selected => widget.answers[_q.id];

  void _select(int i) {
    widget.onAnswer(_q.id, i);
    setState(() {});
  }

  void _next() {
    if (_selected == null) return;
    if (_isLast) {
      widget.onFinish();
      return;
    }
    setState(() => _index++);
  }

  void _back() {
    if (_index == 0) return;
    setState(() => _index--);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            for (int i = 0; i < widget.questions.length; i++)
              Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(
                      right: i == widget.questions.length - 1 ? 0 : 5),
                  decoration: BoxDecoration(
                    color: widget.answers.containsKey(widget.questions[i].id)
                        ? DColors.green
                        : (i == _index ? DColors.blue : DColors.border),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            _q.prompt,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: DColors.ink,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              children: [
                for (int i = 0; i < _q.options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _QuizOption(
                      text: _q.options[i],
                      index: i,
                      selected: _selected == i,
                      onTap: () => _select(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Row(
          children: [
            if (_index > 0) ...[
              SizedBox(
                width: 96,
                child: DButton(
                  text: 'Back',
                  color: Colors.white,
                  shadow: DColors.border,
                  textColor: DColors.ink,
                  onPressed: widget.submitting ? null : _back,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: DButton(
                text: _isLast ? 'Finish' : 'Continue',
                color: DColors.green,
                shadow: DColors.greenDark,
                icon:
                    _isLast ? Icons.flag_rounded : Icons.arrow_forward_rounded,
                onPressed:
                    (_selected == null || widget.submitting) ? null : _next,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _QuizOption extends StatelessWidget {
  final String text;
  final int index;
  final bool selected;
  final VoidCallback onTap;

  const _QuizOption({
    required this.text,
    required this.index,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final border = selected ? DColors.blue : DColors.border;
    final bg = selected ? DColors.cardBlue : Colors.white;
    final edge = selected ? DColors.blueDark : DColors.border;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border, width: 2),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? Colors.white : const Color(0xFFF1F1F1),
                borderRadius: BorderRadius.circular(8),
                border: Border(bottom: BorderSide(color: edge, width: 2)),
              ),
              child: Text(
                String.fromCharCode(65 + index),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: selected ? DColors.blue : DColors.grey,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: DColors.ink),
              ),
            ),
            if (selected)
              const Icon(Icons.check_circle_rounded, color: DColors.blue),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Result — celebration screen + per-question right/wrong breakdown
// ─────────────────────────────────────────────────────────────

class _ResultView extends StatelessWidget {
  final LessonResult result;
  final List<QuizQuestion> questions;
  final Map<String, int> answers;

  final VoidCallback onContinue;
  final VoidCallback onRetry;

  const _ResultView({
    required this.result,
    required this.questions,
    required this.answers,
    required this.onContinue,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 8),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.3, end: 1.0),
                duration: const Duration(milliseconds: 600),
                curve: Curves.elasticOut,
                builder: (_, v, child) =>
                    Transform.scale(scale: v, child: child),
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    color: result.passed
                        ? DColors.cardGreen
                        : const Color(0xFFFFF1DC),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: result.passed ? DColors.green : DColors.orange,
                      width: 4,
                    ),
                  ),
                  child: Icon(
                    result.passed
                        ? Icons.emoji_events_rounded
                        : Icons.refresh_rounded,
                    size: 56,
                    color: result.passed ? DColors.green : DColors.orange,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                result.passed ? 'Lesson complete!' : 'So close!',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: DColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                result.passed
                    ? 'You scored ${result.score}%'
                    : 'You scored ${result.score}% — try once more',
                style: const TextStyle(color: DColors.grey, fontSize: 15),
              ),
              if (result.passed) ...[
                const SizedBox(height: 16),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: DColors.cardBlue,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: DColors.blue.withOpacity(0.5)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.bolt_rounded,
                          color: DColors.gold, size: 22),
                      const SizedBox(width: 6),
                      Text(
                        '+${result.xpAwarded} XP',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: DColors.blue,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (result.breakdown.isNotEmpty) ...[
                const SizedBox(height: 24),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Answer review',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: DColors.ink),
                  ),
                ),
                const SizedBox(height: 10),
                for (final q in questions)
                  _ReviewRow(question: q, result: result),
              ],
              const SizedBox(height: 28),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: DButton(
                  text: result.passed ? 'Continue' : 'Try again',
                  color: result.passed ? DColors.green : DColors.orange,
                  shadow: result.passed
                      ? DColors.greenDark
                      : const Color(0xFFD97B00),
                  onPressed: result.passed ? onContinue : onRetry,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      );
    });
  }
}

/// One row of the "Answer review" list, sourced entirely from the
/// server's [QuestionResult] for that question id.
class _ReviewRow extends StatelessWidget {
  final QuizQuestion question;
  final LessonResult result;

  const _ReviewRow({required this.question, required this.result});

  @override
  Widget build(BuildContext context) {
    QuestionResult? qr;
    for (final r in result.breakdown) {
      if (r.questionId == question.id) {
        qr = r;
        break;
      }
    }
    if (qr == null) return const SizedBox.shrink();

    final pickedText =
        (qr.selectedIndex >= 0 && qr.selectedIndex < question.options.length)
            ? question.options[qr.selectedIndex]
            : '—';
    final correctText =
        (qr.correctIndex != null && qr.correctIndex! < question.options.length)
            ? question.options[qr.correctIndex!]
            : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: qr.correct ? DColors.cardGreen : const Color(0xFFFFE5E5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: qr.correct ? DColors.green : DColors.red,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            qr.correct ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: qr.correct ? DColors.green : DColors.red,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  question.prompt,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: DColors.ink),
                ),
                const SizedBox(height: 4),
                Text(
                  'Your answer: $pickedText',
                  style: const TextStyle(fontSize: 13, color: DColors.grey),
                ),
                if (!qr.correct && correctText != null)
                  Text(
                    'Correct answer: $correctText',
                    style: const TextStyle(
                        fontSize: 13,
                        color: DColors.greenDark,
                        fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
