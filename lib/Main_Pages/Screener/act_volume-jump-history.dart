import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _kStockLogoBaseUrl =
    'https://s3.optionxi.com/optionxi-stockimages/stockimages';

// ───────────────────────── Model ─────────────────────────

class StockGroup {
  final String name; // clean, for display + logo, e.g. COCHINSHIP
  final String fullName; // raw stckname, for routing, e.g. NSE:COCHINSHIP
  final String sector;
  final List<Map<String, dynamic>> signals; // sorted by time
  StockGroup(this.name, this.fullName, this.sector, this.signals);

  String get symbol => name;
  Map<String, dynamic> get first => signals.first;
  Map<String, dynamic> get last => signals.last;
  bool get hasRising => signals.any((s) => s['side'] == 'BULLISH');
  bool get hasFalling => signals.any((s) => s['side'] == 'BEARISH');
  // RISING | FALLING | MIXED
  String get side =>
      hasRising && hasFalling ? 'MIXED' : (hasRising ? 'RISING' : 'FALLING');

  /// Current price (LTP). Falls back to the latest alert price.
  num? get ltp {
    final v = last['ltp'] ?? last['price'];
    return v is num ? v : null;
  }

  /// Current day change % of the stock. Falls back to alert-time change.
  num? get ltpChgPct {
    final v = last['ltp_chg_pct'] ?? last['price_chg_pct'];
    return v is num ? v : null;
  }

  /// Peak rush ratio across all alerts (the strongest volume jump).
  double? get peakRatio {
    double? best;
    for (final s in signals) {
      final v = s['delta_ratio'];
      if (v is num && (best == null || v > best)) best = v.toDouble();
    }
    return best;
  }

  /// Whether the peak-ratio signal was rising (for the pill arrow).
  bool get peakRising {
    double? best;
    bool rising = hasRising;
    for (final s in signals) {
      final v = s['delta_ratio'];
      if (v is num && (best == null || v > best)) {
        best = v.toDouble();
        rising = s['side'] == 'BULLISH';
      }
    }
    return rising;
  }
}

// ───────────────────────── Controller ─────────────────────────

class VolumeJumpBacktestController extends GetxController {
  final selectedDate = DateTime.now().obs;
  final isLoading = true.obs; // first run starts right away
  final error = RxnString();
  final results = <Map<String, dynamic>>[].obs;
  final sideFilter = 'ALL'.obs; // ALL | RISING | FALLING
  final sortBy = 'LATEST'.obs; // LATEST | EARLIEST | ALERTS
  final showRepeats = true.obs; // false = first alert per stock only
  final expanded = <String>{}.obs;
  final paramsVersion = 0.obs;

  int _reqId = 0; // ignores stale responses when inputs change quickly

  static const Map<String, num> standard = {
    'p_slot_min': 112,
    'p_slot_max': 188,
    'p_delta_ratio_min': 5,
    'p_cum_ratio_min': 1.5,
    'p_min_sma5_vol': 200000,
    'p_bull_chg_min': 0.5,
    'p_bull_pcnt_min': 1.5,
    'p_bull_close_pos': 0.8,
    'p_bear_chg_max': -0.5,
    'p_bear_pcnt_max': -1.5,
    'p_bear_close_pos': 0.2,
  };

  static const Map<String, num> strict = {
    'p_slot_min': 112,
    'p_slot_max': 188,
    'p_delta_ratio_min': 8,
    'p_cum_ratio_min': 2,
    'p_min_sma5_vol': 500000,
    'p_bull_chg_min': 1,
    'p_bull_pcnt_min': 2,
    'p_bull_close_pos': 0.85,
    'p_bear_chg_max': -1,
    'p_bear_pcnt_max': -2,
    'p_bear_close_pos': 0.15,
  };

  static const Map<String, num> relaxed = {
    'p_slot_min': 112,
    'p_slot_max': 188,
    'p_delta_ratio_min': 3,
    'p_cum_ratio_min': 1.2,
    'p_min_sma5_vol': 100000,
    'p_bull_chg_min': 0.3,
    'p_bull_pcnt_min': 1,
    'p_bull_close_pos': 0.7,
    'p_bear_chg_max': -0.3,
    'p_bear_pcnt_max': -1,
    'p_bear_close_pos': 0.3,
  };

  static const presets = <String, Map<String, num>>{
    'Relaxed': relaxed,
    'Standard': standard,
    'Strict': strict,
  };

  static const sortLabels = <String, String>{
    'LATEST': 'Latest first',
    'EARLIEST': 'Earliest first',
    'ALERTS': 'Most alerts first',
  };

  // IMPORTANT: always a mutable copy (const maps are unmodifiable).
  final params = Map<String, num>.from(standard).obs;

  String? get activePreset {
    for (final p in presets.entries) {
      if (p.value.entries.every((e) => params[e.key] == e.value)) return p.key;
    }
    return null;
  }

  /// Used to detect whether the advanced sheet changed anything.
  String get signature =>
      '${params.entries.map((e) => '${e.key}:${e.value}').join(',')}|${showRepeats.value}';

  void applyPreset(String name) {
    // Copy! assignAll() keeps the reference you pass, which is a const map.
    params.assignAll(Map<String, num>.from(presets[name]!));
    paramsVersion.value++;
  }

  /// Tapping a sensitivity chip: apply + auto-run.
  void selectPreset(String name) {
    applyPreset(name);
    run();
  }

  // Groups every alert by stock.
  List<StockGroup> _group(List<Map<String, dynamic>> rows) {
    final map = <String, List<Map<String, dynamic>>>{};
    final sectors = <String, String>{};
    final fullNames = <String, String>{};
    for (final r in rows) {
      final raw = (r['stckname'] ?? '').toString();
      final name = raw
          .replaceFirst(RegExp(r'^[A-Za-z]+:'), '') // NSE:
          .replaceAll(RegExp(r'-(EQ|BE)$'), '');
      map.putIfAbsent(name, () => []).add(r);
      sectors[name] = (r['sec'] ?? '').toString();
      fullNames.putIfAbsent(name, () => raw);
    }
    return map.entries.map((e) {
      e.value.sort((a, b) => (a['snap_time_ist'] ?? '')
          .toString()
          .compareTo((b['snap_time_ist'] ?? '').toString()));
      return StockGroup(
          e.key, fullNames[e.key] ?? e.key, sectors[e.key] ?? '', e.value);
    }).toList();
  }

  List<StockGroup> get allGroups => _group(results.toList());

  int stocksWhere(bool Function(StockGroup) test) =>
      allGroups.where(test).length;

  String _t(Map<String, dynamic> r) => (r['snap_time_ist'] ?? '').toString();

  List<StockGroup> get groups {
    final rows = results.where((r) {
      if (sideFilter.value == 'RISING') return r['side'] == 'BULLISH';
      if (sideFilter.value == 'FALLING') return r['side'] == 'BEARISH';
      return true;
    }).toList();
    final g = _group(rows);
    switch (sortBy.value) {
      case 'ALERTS':
        g.sort((a, b) {
          final byCount = b.signals.length.compareTo(a.signals.length);
          if (byCount != 0) return byCount;
          return _t(b.last).compareTo(_t(a.last)); // tie → latest first
        });
        break;
      case 'EARLIEST':
        g.sort((a, b) => _t(a.first).compareTo(_t(b.first)));
        break;
      case 'LATEST':
      default:
        g.sort((a, b) => _t(b.last).compareTo(_t(a.last)));
    }
    return g;
  }

  @override
  void onInit() {
    super.onInit();
    // Auto-run whenever the date changes (debounced for rapid ‹ › taps).
    debounce(selectedDate, (_) => run(),
        time: const Duration(milliseconds: 300));
  }

  @override
  void onReady() {
    super.onReady();
    run(); // auto-run for today when the page opens
  }

  void toggleExpanded(String name) {
    if (!expanded.remove(name)) expanded.add(name);
  }

  void shiftDay(int days) {
    final next = selectedDate.value.add(Duration(days: days));
    final t = DateTime.now();
    if (next.isAfter(DateTime(t.year, t.month, t.day, 23, 59))) return;
    selectedDate.value = next;
  }

  Future<void> run() async {
    final id = ++_reqId;
    isLoading.value = true;
    error.value = null;
    try {
      final d = selectedDate.value;
      final dateStr =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final res = await Supabase.instance.client.rpc(
        'backtest_volume_jump',
        params: {
          'p_date': dateStr,
          ...params,
          'p_first_only': !showRepeats.value,
        },
      );
      if (id != _reqId) return; // a newer request is in flight
      results.assignAll(List<Map<String, dynamic>>.from(res as List));
      sideFilter.value = 'ALL';
      expanded.clear();
    } catch (e) {
      if (id != _reqId) return;
      error.value = e.toString();
      results.clear();
    } finally {
      if (id == _reqId) isLoading.value = false;
    }
  }
}

// ───────────────────────── Theme colours (light + dark) ─────────────────────────

class _C {
  final bool dark;
  final Color surface, subtle, border, muted, text, green, red, accent;
  const _C._(this.dark, this.surface, this.subtle, this.border, this.muted,
      this.text, this.green, this.red, this.accent);

  factory _C.of(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    return _C._(
      dark,
      dark ? const Color(0xFF131A26) : Colors.white,
      dark ? const Color(0xFF0B0F17) : const Color(0xFFF3F4F6),
      dark ? const Color(0xFF1F2937) : const Color(0xFFE5E7EB),
      dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
      t.colorScheme.onSurface,
      dark ? const Color(0xFF22C55E) : const Color(0xFF16A34A),
      dark ? const Color(0xFFEF4444) : const Color(0xFFDC2626),
      t.colorScheme.primary,
    );
  }

  Color sideColor(String side) =>
      side == 'RISING' ? green : (side == 'FALLING' ? red : accent);
}

// ───────────────────────── Page ─────────────────────────

class VolumeJumpBacktestPage extends StatelessWidget {
  VolumeJumpBacktestPage({super.key});
  final c = Get.put(VolumeJumpBacktestController());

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
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  static String _fmtDate(DateTime d) =>
      '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';

  static const _fields = <String, Map<String, List<String>>>{
    'Activity': {
      'p_delta_ratio_min': [
        'Sudden rush (× normal)',
        'How much busier than normal it got'
      ],
      'p_cum_ratio_min': [
        'Busy day (× normal)',
        'Today\'s total activity vs normal'
      ],
      'p_min_sma5_vol': ['Minimum daily trading', 'Skips rarely-traded stocks'],
    },
    'Time of day': {
      'p_slot_min': ['From slot', 'Slot numbers count up from market open'],
      'p_slot_max': ['To slot', ''],
    },
    'Rising stocks': {
      'p_bull_chg_min': ['Price up at least (%)', ''],
      'p_bull_pcnt_min': ['Move size at least (%)', ''],
      'p_bull_close_pos': [
        'Strong finish (0–1)',
        'Closer to 1 = closed near its high'
      ],
    },
    'Falling stocks': {
      'p_bear_chg_max': ['Price down at least (%)', 'Use a negative number'],
      'p_bear_pcnt_max': ['Move size at least (%)', 'Use a negative number'],
      'p_bear_close_pos': [
        'Weak finish (0–1)',
        'Closer to 0 = closed near its low'
      ],
    },
  };

  @override
  Widget build(BuildContext context) {
    final k = _C.of(context);
    return Scaffold(
      backgroundColor: k.subtle,
      appBar: AppBar(
        backgroundColor: k.subtle,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Volume Jump',
            style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'What is this?',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () => _openHelp(context),
          ),
        ],
      ),
      bottomNavigationBar: _sensitivityBar(context),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _datePicker(context)),
          SliverToBoxAdapter(child: _header(context)),
          _results(context),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  // ───────── Shared bits ─────────

  Widget _card(BuildContext context,
      {required Widget child, EdgeInsets? padding, VoidCallback? onTap}) {
    final k = _C.of(context);
    final inner = Padding(
      padding: padding ?? const EdgeInsets.all(14),
      child: child,
    );
    return Material(
      color: k.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: k.border),
      ),
      child: onTap == null ? inner : InkWell(onTap: onTap, child: inner),
    );
  }

  // ───────── Date ─────────

  Widget _datePicker(BuildContext context) {
    final k = _C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Obx(() {
        final d = c.selectedDate.value;
        final now = DateTime.now();
        final isToday =
            d.year == now.year && d.month == now.month && d.day == now.day;
        return _card(
          context,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(children: [
            Row(children: [
              IconButton(
                tooltip: 'Previous day',
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => c.shiftDay(-1),
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: d,
                      firstDate: DateTime(2023),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) c.selectedDate.value = picked;
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.calendar_today_rounded,
                              size: 16, color: k.accent),
                          const SizedBox(width: 8),
                          Text(_fmtDate(d),
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
                        ]),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next day',
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: isToday ? null : () => c.shiftDay(1),
              ),
            ]),
            if (d.weekday >= 6)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('Markets are closed on weekends',
                    style: TextStyle(color: k.muted, fontSize: 12)),
              ),
          ]),
        );
      }),
    );
  }

  // ───────── Advanced settings (opens from the bottom bar) ─────────

  void _openSettings(BuildContext context) {
    final k = _C.of(context);
    final before = c.signature;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: k.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Center(
              child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: k.border, borderRadius: BorderRadius.circular(4))),
            ),
            const SizedBox(height: 16),
            const Text('Fine-tune',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Results refresh automatically when you tap Done.',
                style: TextStyle(color: k.muted, fontSize: 13)),
            const SizedBox(height: 8),
            Obx(() => SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Show repeat alerts'),
                  subtitle: Text('Off = only the first alert for each stock',
                      style: TextStyle(color: k.muted, fontSize: 12)),
                  value: c.showRepeats.value,
                  onChanged: (v) => c.showRepeats.value = v,
                )),
            Obx(() {
              final ver = c.paramsVersion.value;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final g in _fields.entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 8),
                      child: Text(g.key.toUpperCase(),
                          style: TextStyle(
                              color: k.muted,
                              fontSize: 11,
                              letterSpacing: 1,
                              fontWeight: FontWeight.w600)),
                    ),
                    for (final e in g.value.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextFormField(
                          key: ValueKey('${e.key}-$ver'),
                          initialValue: c.params[e.key].toString(),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true, signed: true),
                          decoration: InputDecoration(
                            labelText: e.value[0],
                            helperText: e.value[1].isEmpty ? null : e.value[1],
                            isDense: true,
                            filled: true,
                            fillColor: k.subtle,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: k.border),
                            ),
                          ),
                          onChanged: (v) {
                            final n = num.tryParse(v);
                            if (n != null) c.params[e.key] = n;
                          },
                        ),
                      ),
                  ],
                ],
              );
            }),
            const SizedBox(height: 8),
            Row(children: [
              TextButton(
                onPressed: () => c.selectPreset('Standard'),
                child: const Text('Reset'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  c.run(); // always run on Done
                },
                child: const Text('Done'),
              ),
            ]),
          ],
        ),
      ),
    ).whenComplete(() {
      // Swipe-dismiss path only. Done already ran above; guard against a
      // double run while that request is in flight.
      if (c.signature != before && !c.isLoading.value) c.run();
    });
  }

  // ───────── Help ─────────

  void _openHelp(BuildContext context) {
    final k = _C.of(context);
    Widget row(IconData i, String t, String s) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 22, color: k.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(s,
                        style: TextStyle(
                            color: k.muted, fontSize: 13, height: 1.4)),
                  ]),
            ),
          ]),
        );
    showModalBottomSheet(
      context: context,
      backgroundColor: k.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('What is this?',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 16),
            row(Icons.bolt_rounded, 'A volume jump',
                'A sudden rush of buying or selling in a stock, often a sign that big players are active.'),
            row(Icons.history_rounded, 'A backtest',
                'Replays a past day to show which stocks had a rush, and when.'),
            row(Icons.swap_vert_rounded, 'Rising or falling',
                'Whether the price was going up or down during the rush.'),
            row(Icons.show_chart_rounded, 'LTP',
                'The stock\'s latest price and how much it is up or down today.'),
          ]),
        ),
      ),
    );
  }

  // ───────── Bottom bar: sensitivity (replaces "Find stocks") ─────────

  Widget _sensitivityBar(BuildContext context) {
    final k = _C.of(context);
    return Container(
      decoration: BoxDecoration(
        color: k.surface,
        border: Border(top: BorderSide(color: k.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          child: Row(children: [
            Expanded(
              child: Obx(() {
                final active = c.activePreset;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6, left: 2),
                      child: Text(
                          active == null
                              ? 'SENSITIVITY · CUSTOM'
                              : 'SENSITIVITY',
                          style: TextStyle(
                              color: k.muted,
                              fontSize: 11,
                              letterSpacing: 1,
                              fontWeight: FontWeight.w600)),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        showSelectedIcon: false,
                        emptySelectionAllowed: true,
                        segments: [
                          for (final n
                              in VolumeJumpBacktestController.presets.keys)
                            ButtonSegment(value: n, label: Text(n)),
                        ],
                        selected: {if (active != null) active},
                        onSelectionChanged: (s) {
                          if (s.isNotEmpty) c.selectPreset(s.first);
                        },
                      ),
                    ),
                  ],
                );
              }),
            ),
            IconButton(
              tooltip: 'Fine-tune',
              icon: Icon(Icons.tune_rounded, color: k.accent),
              onPressed: () => _openSettings(context),
            ),
          ]),
        ),
      ),
    );
  }

  // ───────── Header: count + filter + sort ─────────

  Widget _header(BuildContext context) {
    final k = _C.of(context);
    return Obx(() {
      if (c.isLoading.value) {
        return const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: _Shimmer(child: _Bone(w: double.infinity, h: 40, r: 20)),
        );
      }
      if (c.error.value != null || c.results.isEmpty) {
        return const SizedBox.shrink();
      }
      final total = c.allGroups.length;
      final up = c.stocksWhere((g) => g.hasRising);
      final down = c.stocksWhere((g) => g.hasFalling);
      final sortShort = const {
        'LATEST': 'Latest',
        'EARLIEST': 'Earliest',
        'ALERTS': 'Most alerts',
      }[c.sortBy.value]!;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(
                  '$total ${total == 1 ? 'stock' : 'stocks'} had a rush',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            PopupMenuButton<String>(
              tooltip: 'Sort',
              initialValue: c.sortBy.value,
              onSelected: (v) => c.sortBy.value = v,
              itemBuilder: (_) => [
                for (final e in VolumeJumpBacktestController.sortLabels.entries)
                  PopupMenuItem(value: e.key, child: Text(e.value)),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Icon(Icons.sort_rounded, size: 18, color: k.muted),
                  const SizedBox(width: 4),
                  Text(sortShort,
                      style: TextStyle(color: k.muted, fontSize: 12.5)),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 'ALL', label: Text('All $total')),
                ButtonSegment(value: 'RISING', label: Text('Rising $up')),
                ButtonSegment(value: 'FALLING', label: Text('Falling $down')),
              ],
              selected: {c.sideFilter.value},
              onSelectionChanged: (s) => c.sideFilter.value = s.first,
            ),
          ),
        ]),
      );
    });
  }

  // ───────── Results ─────────

  Widget _message(BuildContext context,
      {required IconData icon,
      required String title,
      required String body,
      Color? iconColor,
      Widget? action}) {
    final k = _C.of(context);
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 44, color: iconColor ?? k.muted),
          const SizedBox(height: 14),
          Text(title,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(body,
              textAlign: TextAlign.center,
              style: TextStyle(color: k.muted, fontSize: 13, height: 1.4)),
          if (action != null) ...[const SizedBox(height: 16), action],
        ]),
      ),
    );
  }

  Widget _results(BuildContext context) {
    final k = _C.of(context);
    return Obx(() {
      if (c.isLoading.value) {
        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.separated(
            itemCount: 6,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, __) => _skeletonCard(context),
          ),
        );
      }
      if (c.error.value != null) {
        return _message(
          context,
          icon: Icons.cloud_off_rounded,
          iconColor: k.red,
          title: 'Couldn\'t load results',
          body: 'Check your internet connection and try again.',
          action: OutlinedButton.icon(
            onPressed: c.run,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Try again'),
          ),
        );
      }
      final list = c.groups;
      if (list.isEmpty) {
        return _message(
          context,
          icon: Icons.search_off_rounded,
          title: 'No stocks found',
          body: 'Try another day, or switch to Relaxed sensitivity.',
          action: OutlinedButton(
            onPressed: () => c.selectPreset('Relaxed'),
            child: const Text('Try Relaxed'),
          ),
        );
      }
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _stockCard(context, list[i]),
        ),
      );
    });
  }

  Widget _skeletonCard(BuildContext context) => _card(
        context,
        child: const _Shimmer(
          child: Row(children: [
            _Bone(w: 40, h: 40, r: 10),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Bone(w: 110, h: 16),
                    SizedBox(height: 8),
                    _Bone(w: 160, h: 11),
                  ]),
            ),
            SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              _Bone(w: 56, h: 16),
              SizedBox(height: 8),
              _Bone(w: 40, h: 12),
            ]),
          ]),
        ),
      );

  String _num(dynamic v, [int d = 2]) => v is num ? v.toStringAsFixed(d) : '–';

  /// One card per stock.
  /// Tap the card  → stock detail page.
  /// Tap "N×" pill → expand / collapse the list of times it triggered.
  Widget _stockCard(BuildContext context, StockGroup g) {
    final k = _C.of(context);
    final color = k.sideColor(g.side);
    final n = g.signals.length;
    final firstTime = '${g.first['snap_time_ist'] ?? '--'}';
    final lastTime = '${g.last['snap_time_ist'] ?? '--'}';

    // Current price + today's change (green/red with arrow) — LTP first,
    // then the change %. Falls back to the latest alert price/change if the
    // LTP columns aren't present in the payload.
    final ltp = g.ltp ?? (g.first['price'] as num?);
    final pct = g.ltpChgPct ??
        (g.first['price_chg_pct'] is num ? g.first['price_chg_pct'] as num : 0);
    final isUp = pct >= 0;
    final pctColor = isUp ? k.green : k.red;

    // Peak rush ratio pill (same look as the home-page card).
    final peakRatio = g.peakRatio;
    final peakRising = g.peakRising;
    final peakColor = peakRising ? k.green : k.red;

    return Obx(() {
      final open = c.expanded.contains(g.name);
      return _card(
        context,
        padding: EdgeInsets.zero,
        child: Column(children: [
          Row(children: [
            // Left + middle + price → navigates
            Expanded(
              child: InkWell(
                onTap: () => Get.toNamed('/stocks/${g.fullName}'),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
                  child: Row(children: [
                    _StockLogo(symbol: g.symbol, tint: color),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Symbol + rush-ratio pill (matches home card).
                            Row(children: [
                              Flexible(
                                child: Text(g.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700)),
                              ),
                              if (peakRatio != null) ...[
                                const SizedBox(width: 8),
                                _RatioPill(
                                    ratio: peakRatio,
                                    rising: peakRising,
                                    color: peakColor),
                              ],
                            ]),
                            const SizedBox(height: 2),
                            Text(
                              n == 1
                                  ? 'Spotted at $firstTime'
                                  : 'First $firstTime · Last $lastTime',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: k.muted, fontSize: 12.5),
                            ),
                          ]),
                    ),
                    const SizedBox(width: 8),
                    // LTP, then the change % right after it (arrow + %).
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(ltp == null ? '–' : '₹${_num(ltp)}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('${isUp ? '+' : ''}${_num(pct)}%',
                                style: TextStyle(
                                    color: pctColor,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)),
                          ]),
                        ]),
                  ]),
                ),
              ),
            ),
            // Alert count pill → expands
            InkWell(
              onTap: () => c.toggleExpanded(g.name),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 14, 14, 14),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: k.subtle,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: k.border),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('$n×',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13)),
                    Icon(
                        open
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                        color: k.muted),
                  ]),
                ),
              ),
            ),
          ]),
          if (open) ...[
            Divider(height: 1, color: k.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              child: Column(children: [
                for (final s in g.signals) _signalRow(context, s),
              ]),
            ),
          ],
        ]),
      );
    });
  }

  /// One alert: time, arrow (side), rush size, and price + % at that moment.
  Widget _signalRow(BuildContext context, Map<String, dynamic> s) {
    final k = _C.of(context);
    final up = s['side'] == 'BULLISH';
    final color = up ? k.green : k.red;

    final price = s['price'];
    final pctRaw = s['pcnt']; // day change % at alert time
    final pct = pctRaw is num ? pctRaw : null;
    final pctColor = (pct ?? 0) >= 0 ? k.green : k.red;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        SizedBox(
          width: 56,
          child: Text('${s['snap_time_ist'] ?? '--'}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
            size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text('${_num(s['delta_ratio'], 1)}× normal activity',
              style: TextStyle(color: k.muted, fontSize: 12.5)),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('₹${_num(price)}',
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            if (pct != null)
              Text('${pct >= 0 ? '+' : ''}${_num(pct)}%',
                  style: TextStyle(
                      color: pctColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
          ],
        ),
      ]),
    );
  }
}

// ───────────────────────── Ratio pill (same as home card) ─────────────────────────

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

// ───────────────────────── Stock logo ─────────────────────────

class _StockLogo extends StatelessWidget {
  final String symbol;
  final Color tint;
  final double size;
  const _StockLogo({required this.symbol, required this.tint, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint.withOpacity(0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        symbol.isEmpty ? '?' : symbol[0],
        style:
            TextStyle(color: tint, fontWeight: FontWeight.w800, fontSize: 16),
      ),
    );
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          '$_kStockLogoBaseUrl/${Uri.encodeComponent(symbol)}.png',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return fallback;
          },
        ),
      ),
    );
  }
}

// ───────────────────────── Skeleton helpers ─────────────────────────

class _Shimmer extends StatefulWidget {
  final Widget child;
  const _Shimmer({required this.child});

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF1F2937) : const Color(0xFFE5E7EB);
    final hi = dark ? const Color(0xFF334155) : const Color(0xFFF3F4F6);
    return AnimatedBuilder(
      animation: _ctrl,
      child: widget.child,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) => LinearGradient(
          colors: [base, hi, base],
          stops: const [0.1, 0.5, 0.9],
          transform: _Slide(_ctrl.value),
        ).createShader(rect),
        child: child,
      ),
    );
  }
}

class _Slide extends GradientTransform {
  final double t;
  const _Slide(this.t);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (t * 2 - 1), 0, 0);
}

class _Bone extends StatelessWidget {
  final double w, h, r;
  const _Bone({required this.w, required this.h, this.r = 6});

  @override
  Widget build(BuildContext context) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(r),
        ),
      );
}
