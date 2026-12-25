import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timeago/timeago.dart' as timeago;

const String _kLogoBase =
    'https://s3.optionxi.com/optionxi-stockimages/stockimages';

// ───────────── Controller ─────────────

class LatestVolumeJumpsController extends GetxController
    with WidgetsBindingObserver {
  static const int limit = 3;

  final items = <Map<String, dynamic>>[].obs;
  final isLoading = true.obs;
  final error = RxnString();
  Timer? _timer;
  bool _busy = false;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    load();
    _start();
  }

  void _start() {
    _timer?.cancel();
    _timer =
        Timer.periodic(const Duration(seconds: 60), (_) => load(silent: true));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      load(silent: true);
      _start();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.onClose();
  }

  Future<void> load({bool silent = false}) async {
    if (_busy) return;
    _busy = true;
    if (!silent) isLoading.value = true;
    try {
      final res = await Supabase.instance.client
          .rpc('latest_volume_jumps', params: {'p_limit': limit});

      final rows = List<Map<String, dynamic>>.from(res as List);

      DateTime ts(Map<String, dynamic> r) =>
          DateTime.tryParse('${r['alert_ts']}') ??
          DateTime.fromMillisecondsSinceEpoch(0);

      rows.sort((a, b) => ts(b).compareTo(ts(a))); // newest on top
      items.assignAll(rows.take(limit).toList());
      error.value = null;
    } catch (e) {
      if (!silent) error.value = e.toString();
    } finally {
      _busy = false;
      isLoading.value = false;
    }
  }
}

// ───────────── Card ─────────────

class LatestVolumeJumpsCard extends StatefulWidget {
  const LatestVolumeJumpsCard({super.key});

  static const double height = 290; // fixed

  @override
  State<LatestVolumeJumpsCard> createState() => _LatestVolumeJumpsCardState();
}

class _LatestVolumeJumpsCardState extends State<LatestVolumeJumpsCard> {
  late final LatestVolumeJumpsController c;

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];

  @override
  void initState() {
    super.initState();
    c = Get.put(LatestVolumeJumpsController());
  }

  @override
  void dispose() {
    Get.delete<LatestVolumeJumpsController>();
    super.dispose();
  }

  String _clean(String raw) => raw
      .replaceFirst(RegExp(r'^[A-Za-z]+:'), '')
      .replaceAll(RegExp(r'-(EQ|BE)$'), '');

  String _num(dynamic v) => v is num ? v.toStringAsFixed(2) : '–';

  String _when(Map<String, dynamic> s) {
    final raw = (s['alert_time_ist'] ?? '').toString();
    final m = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(raw);
    if (m == null) return raw.isEmpty ? '--' : raw;

    var h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    final lower = raw.toLowerCase();
    if (lower.contains('pm') && h < 12) h += 12;
    if (lower.contains('am') && h == 12) h = 0;

    final d = DateTime.tryParse(s['alert_date']?.toString() ?? '') ??
        DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));

    final at = DateTime.utc(d.year, d.month, d.day, h, min)
        .subtract(const Duration(hours: 5, minutes: 30));

    final h12 = h % 12 == 0 ? 12 : h % 12;
    final label =
        '$h12:${min.toString().padLeft(2, '0')} ${h >= 12 ? 'PM' : 'AM'}';

    return '$label · ${timeago.format(at)}';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final surface = dark ? const Color(0xFF131A26) : Colors.white;
    final border = dark ? const Color(0xFF1F2937) : const Color(0xFFE5E7EB);
    final muted = dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final green = dark ? const Color(0xFF22C55E) : const Color(0xFF16A34A);
    final red = dark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);

    return SizedBox(
      height: LatestVolumeJumpsCard.height,
      child: Material(
        color: surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border),
        ),
        child: Column(children: [
          VolumeJumpHeader(
            muted: muted,
            onViewAll: () => Get.toNamed('/volume-jump-history'),
          ),
          Divider(height: 1, color: border),
          Expanded(
            child: Obx(() {
              if (c.isLoading.value) {
                return const Center(
                    child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2)));
              }
              if (c.error.value != null) {
                return _state(Icons.cloud_off_rounded, 'Couldn\'t load', muted,
                    action: TextButton(
                        onPressed: c.load, child: const Text('Retry')));
              }
              if (c.items.isEmpty) {
                return _state(
                    Icons.search_off_rounded, 'No volume jumps yet', muted);
              }
              final list = c.items;
              return Column(children: [
                for (var i = 0; i < list.length; i++) ...[
                  Expanded(child: _row(list[i], muted, green, red)),
                  if (i != list.length - 1)
                    Divider(
                        height: 1, indent: 16, endIndent: 16, color: border),
                ],
              ]);
            }),
          ),
        ]),
      ),
    );
  }

  Widget _state(IconData i, String msg, Color muted, {Widget? action}) =>
      Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 32, color: muted),
          const SizedBox(height: 8),
          Text(msg, style: TextStyle(color: muted, fontSize: 13)),
          if (action != null) action,
        ]),
      );

  Widget _row(Map<String, dynamic> s, Color muted, Color green, Color red) {
    final raw = (s['stckname'] ?? '').toString();
    final name = _clean(raw);
    final rising = s['side'] == 'BULLISH';
    final sideColor = rising ? green : red;

    final ltp = s['ltp'];
    final pct = s['ltp_chg_pct'];
    final p = pct is num ? pct : 0;
    final pctColor = p >= 0 ? green : red;

    final dr = s['delta_ratio'];
    final ratio = dr is num ? dr.toDouble() : null;

    return InkWell(
      onTap: () => Get.toNamed('/stocks/$raw'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          _Logo(symbol: name, tint: sideColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(
                      child: Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                    ),
                    if (ratio != null) ...[
                      const SizedBox(width: 8),
                      _RatioPill(
                          ratio: ratio, rising: rising, color: sideColor),
                    ],
                  ]),
                  const SizedBox(height: 3),
                  Text(_when(s), style: TextStyle(color: muted, fontSize: 12)),
                ]),
          ),
          Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(ltp is num ? '₹${_num(ltp)}' : '–',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('${p >= 0 ? '+' : ''}${_num(p)}%',
                    style: TextStyle(
                        color: pctColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
              ]),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, size: 20, color: muted),
        ]),
      ),
    );
  }
}

/// "↑ 6.2×" / "↓ 6.2×" pill
class _RatioPill extends StatelessWidget {
  final double ratio;
  final bool rising;
  final Color color;
  const _RatioPill(
      {required this.ratio, required this.rising, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color.withOpacity(0.14),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(
              rising
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 12,
              color: color),
          const SizedBox(width: 2),
          Text('${ratio.toStringAsFixed(1)}×',
              style: TextStyle(
                  color: color, fontSize: 11.5, fontWeight: FontWeight.w800)),
        ]),
      );
}

/// Animated meter: full bar = 12× normal volume
class _RatioBar extends StatelessWidget {
  final double ratio;
  final Color color;
  const _RatioBar({required this.ratio, required this.color});

  @override
  Widget build(BuildContext context) {
    final f = (ratio / 12).clamp(0.08, 1.0);
    return SizedBox(
      width: 96,
      height: 4,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Stack(children: [
          Container(color: color.withOpacity(0.15)),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: f),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => FractionallySizedBox(
              widthFactor: v,
              alignment: Alignment.centerLeft,
              child: Container(color: color),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  final String symbol;
  final Color tint;
  const _Logo({required this.symbol, required this.tint});

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint.withOpacity(0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(symbol.isEmpty ? '?' : symbol[0],
          style: TextStyle(
              color: tint, fontWeight: FontWeight.w800, fontSize: 15)),
    );
    return SizedBox(
      width: 38,
      height: 38,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          '$_kLogoBase/${Uri.encodeComponent(symbol)}.png',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
          loadingBuilder: (_, child, p) => p == null ? child : fallback,
        ),
      ),
    );
  }
}

const _green = Color(0xFF16A34A);

double _ph(double t, double a, double b, [Curve c = Curves.linear]) =>
    c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

class _Loop extends StatefulWidget {
  final Duration duration;
  final Widget Function(BuildContext, double) builder;
  const _Loop({required this.duration, required this.builder});
  @override
  State<_Loop> createState() => _LoopState();
}

class _LoopState extends State<_Loop> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.duration)..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _c, builder: (c, _) => widget.builder(c, _c.value));
}

// ───────────── Header ─────────────

class VolumeJumpHeader extends StatelessWidget {
  final Color muted;
  final VoidCallback onViewAll;
  const VolumeJumpHeader(
      {super.key, required this.muted, required this.onViewAll});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
      child: Row(children: [
        const _MiniSpikeIcon(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Volume Jumps',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Row(children: [
                _Loop(
                  duration: const Duration(milliseconds: 1600),
                  builder: (_, v) {
                    final pulse = 0.4 + 0.6 * (1 - (v * 2 - 1).abs());
                    return Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _green,
                        boxShadow: [
                          BoxShadow(
                              color: _green.withOpacity(0.5 * pulse),
                              blurRadius: 6 * pulse,
                              spreadRadius: 2 * pulse)
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(width: 6),
                Text('Sudden volume stocks',
                    style: TextStyle(color: muted, fontSize: 12)),
              ]),
            ],
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'What is this?',
          icon: Icon(Icons.info_outline_rounded, size: 20, color: muted),
          onPressed: () => showVolumeJumpInfo(context),
        ),
        TextButton(
          style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
              foregroundColor: t.colorScheme.primary),
          onPressed: onViewAll,
          child: const Text('View all'),
        ),
      ]),
    );
  }
}

/// 40×40 tile: quiet bars → one spikes green → "6×" badge pops.
class _MiniSpikeIcon extends StatelessWidget {
  const _MiniSpikeIcon();
  static const _bars = [0.35, 0.5, 0.4, 0.45, 0.38];
  static const _spike = 2;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return _Loop(
      duration: const Duration(milliseconds: 3200),
      builder: (_, t) {
        final up = _ph(t, 0.10, 0.35, Curves.easeOutBack);
        final badge = _ph(t, 0.38, 0.50, Curves.easeOutBack);
        final out = 1 - _ph(t, 0.90, 1.0);
        return SizedBox(
          width: 40,
          height: 40,
          child: Stack(clipBehavior: Clip.none, children: [
            Container(
              padding: const EdgeInsets.fromLTRB(7, 8, 7, 7),
              decoration: BoxDecoration(
                color: s.primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Opacity(
                opacity: out,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < _bars.length; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1),
                          child: FractionallySizedBox(
                            heightFactor: i == _spike
                                ? (_bars[i] + (1 - _bars[i]) * up)
                                    .clamp(0.0, 1.0)
                                : _bars[i],
                            alignment: Alignment.bottomCenter,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: i == _spike
                                    ? Color.lerp(
                                        s.primary.withOpacity(0.45), _green, up)
                                    : s.primary.withOpacity(0.45),
                                borderRadius: BorderRadius.circular(1.5),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: -5,
              right: -7,
              child: Transform.scale(
                scale: badge * out,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                      color: _green, borderRadius: BorderRadius.circular(6)),
                  child: const Text('6×',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}

// ───────────── "Something to know" sheet ─────────────

void showVolumeJumpInfo(BuildContext context) {
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _InfoSheet(),
  );
}

class _InfoSheet extends StatelessWidget {
  const _InfoSheet();

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    Widget point(IconData i, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 18, color: s.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: '$title  ',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    TextSpan(
                        text: body,
                        style: TextStyle(color: s.onSurfaceVariant)),
                  ]),
                  style: const TextStyle(fontSize: 13.5, height: 1.35)),
            ),
          ]),
        );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('What\'s a volume jump?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 14),
          const _ExplainerAnim(),
          const SizedBox(height: 16),
          point(Icons.bar_chart_rounded, 'Vs normal.',
              'Traded volume is compared with the stock\'s usual volume for that time.'),
          point(Icons.bolt_rounded, 'The × ratio.',
              '6.2× means 6.2 times the normal volume — a rush of buyers or sellers.'),
          point(Icons.swap_vert_rounded, 'Rising / Falling.',
              'Shows which way the price moved during the rush.'),
          point(Icons.refresh_rounded, 'Auto-refresh.',
              'Updates every minute while this screen is open.'),
        ]),
      ),
    );
  }
}

class _ExplainerAnim extends StatelessWidget {
  const _ExplainerAnim();
  static const _bars = [
    0.22,
    0.30,
    0.24,
    0.32,
    0.26,
    0.28,
    0.22,
    0.30,
    0.24,
    0.27
  ];
  static const _spikeIdx = 6;
  static const double _h = 96;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return _Loop(
      duration: const Duration(milliseconds: 4600),
      builder: (_, t) {
        final spike = _ph(t, 0.15, 0.42, Curves.easeOutCubic);
        final row = _ph(t, 0.50, 0.66, Curves.easeOut);
        final out = 1 - _ph(t, 0.94, 1.0);
        final ratio = 1 + 5.2 * spike;
        return Opacity(
          opacity: out,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: s.surfaceContainerHighest.withOpacity(0.4),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(children: [
              SizedBox(
                height: _h,
                child: Stack(children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: _h * 0.34,
                    child: Row(children: [
                      Expanded(
                          child: Container(
                              height: 1, color: s.outline.withOpacity(0.5))),
                      const SizedBox(width: 6),
                      Text('normal',
                          style: TextStyle(
                              fontSize: 10, color: s.onSurfaceVariant)),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 44),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < _bars.length; i++)
                          Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 2),
                              child: Stack(
                                clipBehavior: Clip.none,
                                alignment: Alignment.bottomCenter,
                                children: [
                                  Container(
                                    height: _h *
                                        (i == _spikeIdx
                                            ? _bars[i] +
                                                (0.92 - _bars[i]) * spike
                                            : _bars[i]),
                                    decoration: BoxDecoration(
                                      color: i == _spikeIdx
                                          ? Color.lerp(
                                              s.outlineVariant, _green, spike)
                                          : s.outlineVariant,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                  if (i == _spikeIdx)
                                    Positioned(
                                      bottom: _h *
                                              (_bars[i] +
                                                  (0.92 - _bars[i]) * spike) +
                                          4,
                                      child: Opacity(
                                        opacity: spike,
                                        child: Text(
                                            '${ratio.toStringAsFixed(1)}×',
                                            maxLines: 1,
                                            softWrap: false,
                                            style: const TextStyle(
                                                color: _green,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800)),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 10),
              Opacity(
                opacity: row,
                child: Transform.translate(
                  offset: Offset(0, (1 - row) * 10),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: s.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _green),
                    ),
                    child: Row(children: [
                      const Icon(Icons.arrow_upward_rounded,
                          size: 14, color: _green),
                      const SizedBox(width: 6),
                      const Expanded(
                          child: Text('RELIANCE',
                              style: TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w800))),
                      const Text('6.2×  +2.4%',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: _green)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        );
      },
    );
  }
}
