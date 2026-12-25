import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:timeago/timeago.dart' as timeago;

// ============================================================================
// PALETTE
// ============================================================================

class _P {
  final Color surface, border, shadow, titleText, subText, mutedText;
  final Color accent, bull, bear, neutral, chip;
  final bool dark;

  const _P({
    required this.surface,
    required this.border,
    required this.shadow,
    required this.titleText,
    required this.subText,
    required this.mutedText,
    required this.accent,
    required this.bull,
    required this.bear,
    required this.neutral,
    required this.chip,
    required this.dark,
  });

  factory _P.of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const _P(
        surface: Color(0xFF151820),
        border: Color(0xFF252B3A),
        shadow: Color(0x66000000),
        titleText: Color(0xFFEDF0F7),
        subText: Color(0xFF9AA1B2),
        mutedText: Color(0xFF828A9B),
        accent: Color(0xFF6366F1),
        bull: Color(0xFF3B82F6),
        bear: Color(0xFFF43F5E),
        neutral: Color(0xFF14B8A6),
        chip: Color(0xFF1D2230),
        dark: true,
      );
    }
    return const _P(
      surface: Color(0xFFFFFFFF),
      border: Color(0xFFE2E5EE),
      shadow: Color(0x1A1A1A2E),
      titleText: Color(0xFF111827),
      subText: Color(0xFF565B6B),
      mutedText: Color(0xFF6B7280),
      accent: Color(0xFF6366F1),
      bull: Color(0xFF3B82F6),
      bear: Color(0xFFF43F5E),
      neutral: Color(0xFF14B8A6),
      chip: Color(0xFFF3F4F8),
      dark: false,
    );
  }
}

// ============================================================================
// CONFIG
// ============================================================================

const List<String> _kSymbols = ['NIFTY', 'BANKNIFTY'];
String _symLabel(String s) => s == 'NIFTY' ? 'Nifty 50' : 'Bank Nifty';

const double _kDefaultMinProb = 70.0; // default confidence filter
const double _kStrongProb = 70.0; // >= this = "Strong"
const double _kMediumProb = 60.0; // >= this = "Moderate"
const int _kMaxLookbackDays = 8;
const int _kBarMinutes = 5; // chart candle size

String _strength(double p) =>
    p >= _kStrongProb ? 'Strong' : (p >= _kMediumProb ? 'Moderate' : 'Weak');

// ============================================================================
// MODELS
// ============================================================================

class _Bar {
  final DateTime ts;
  final double open, high, low, close;
  const _Bar(this.ts, this.open, this.high, this.low, this.close);
}

class _Sig {
  final DateTime ts;
  final double prob;
  final bool isBull, entry;
  const _Sig(this.ts, this.prob, this.isBull, this.entry);
}

class _Marker {
  final DateTime ts;
  final double price;
  final _Sig sig;
  const _Marker(this.ts, this.price, this.sig);
}

/// Latest atlas row, any probability. Drives the meter.
class _Current {
  final DateTime ts;
  final String type;
  final double prob;
  final int pos, neut, neg;
  const _Current({
    required this.ts,
    required this.type,
    required this.prob,
    required this.pos,
    required this.neut,
    required this.neg,
  });

  int get dir => type == 'Bull' ? 1 : (type == 'Bear' ? -1 : 0);

  /// -100 (strong bearish) … 0 (undecided) … +100 (strong bullish)
  double get score => dir * prob.clamp(0, 100);

  String get label =>
      dir == 1 ? 'Bullish' : (dir == -1 ? 'Bearish' : 'Undecided');

  int get total => pos + neut + neg;

  String get gauges {
    if (total == 0) return '';
    final n = dir == 1 ? pos : (dir == -1 ? neg : neut);
    final w = dir == 1 ? 'up' : (dir == -1 ? 'down' : 'unsure');
    return '$n of $total gauges say $w';
  }
}

enum _Status { loading, ready, noData, error }

// ============================================================================
// DATE HELPERS
// ============================================================================

DateTime _strip(DateTime d) => DateTime(d.year, d.month, d.day);
bool _weekend(DateTime d) =>
    d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;

DateTime _latestWeekday(DateTime d) {
  var x = _strip(d);
  while (_weekend(x)) {
    x = x.subtract(const Duration(days: 1));
  }
  return x;
}

DateTime _prevWeekday(DateTime d) {
  var x = d.subtract(const Duration(days: 1));
  while (_weekend(x)) {
    x = x.subtract(const Duration(days: 1));
  }
  return _strip(x);
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

// ============================================================================
// CARD
// ============================================================================

class MarketSentimentSection_Index extends StatefulWidget {
  final EdgeInsetsGeometry margin;
  const MarketSentimentSection_Index({
    super.key,
    this.margin = EdgeInsets.zero,
  });

  @override
  State<MarketSentimentSection_Index> createState() =>
      _MarketSentimentSection_IndexState();
}

class _MarketSentimentSection_IndexState
    extends State<MarketSentimentSection_Index> {
  _Status _status = _Status.loading;
  String _symbol = _kSymbols.first;
  _Current? _current;
  List<_Bar> _bars = [];
  List<_Sig> _signals = [];
  DateTime? _day;

  double _minProb = _kDefaultMinProb;
  bool _freshOnly = false;
  _Sig? _selected;

  Timer? _timer;
  int _req = 0;

  late final ZoomPanBehavior _zoom = ZoomPanBehavior(
    enablePinching: true,
    enablePanning: true,
    enableDoubleTapZooming: true,
    zoomMode: ZoomMode.x,
  );

  @override
  void initState() {
    super.initState();
    _load();
    _timer =
        Timer.periodic(const Duration(minutes: 1), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _isToday => _day != null && _sameDay(_day!, DateTime.now());

  // ── data ────────────────────────────────────────────────────────────────

  Future<_Current?> _fetchCurrent() async {
    final rows = await Supabase.instance.client
        .from('atlas_output')
        .select(
            'created_at,probability,type,"Postive Indicators","Neutral Indicators","Negative Indicators"')
        .order('created_at', ascending: false)
        .limit(1);
    final list = rows as List;
    if (list.isEmpty) return null;
    final m = list.first as Map<String, dynamic>;
    return _Current(
      ts: DateTime.parse(m['created_at'] as String).toLocal(),
      type: (m['type'] as String?) ?? '',
      prob: ((m['probability'] as num?) ?? 0).toDouble(),
      pos: ((m['Postive Indicators'] as num?) ?? 0).toInt(),
      neut: ((m['Neutral Indicators'] as num?) ?? 0).toInt(),
      neg: ((m['Negative Indicators'] as num?) ?? 0).toInt(),
    );
  }

  Future<List<_Bar>> _fetchBars(DateTime day, String symbol) async {
    final f = DateFormat('yyyy-MM-dd');
    final ds = f.format(day);
    final next = f.format(day.add(const Duration(days: 1)));
    final data = await Supabase.instance.client
        .from('nifty_ohlcv')
        .select('ts,open,high,low,close')
        .eq('symbol', symbol)
        .gte('ts', '${ds}T00:00:00')
        .lt('ts', '${next}T00:00:00')
        .order('ts');
    final raw = (data as List).map((e) {
      final j = e as Map<String, dynamic>;
      return _Bar(
        DateTime.parse(j['ts'] as String).toLocal(),
        (j['open'] as num).toDouble(),
        (j['high'] as num).toDouble(),
        (j['low'] as num).toDouble(),
        (j['close'] as num).toDouble(),
      );
    }).toList();
    return _to5m(raw);
  }

  /// Buckets any finer bars into 5-minute candles (no-op if already 5-min).
  List<_Bar> _to5m(List<_Bar> src) {
    final out = <int, _Bar>{};
    for (final b in src) {
      final k = _bucket(b.ts);
      final key = k.millisecondsSinceEpoch;
      final prev = out[key];
      out[key] = prev == null
          ? _Bar(k, b.open, b.high, b.low, b.close)
          : _Bar(k, prev.open, math.max(prev.high, b.high),
              math.min(prev.low, b.low), b.close);
    }
    final list = out.values.toList()..sort((a, b) => a.ts.compareTo(b.ts));
    return list;
  }

  DateTime _bucket(DateTime t) => DateTime(t.year, t.month, t.day, t.hour,
      (t.minute ~/ _kBarMinutes) * _kBarMinutes);

  Future<List<_Sig>> _fetchSignals(DateTime day) async {
    // Day boundaries in IST, expressed in UTC.
    const ist = Duration(hours: 5, minutes: 30);
    final startUtc = DateTime.utc(day.year, day.month, day.day).subtract(ist);
    final endUtc = startUtc.add(const Duration(days: 1));
    final rows = await Supabase.instance.client
        .from('atlas_output')
        .select('created_at,probability,entry,type,upbreakout')
        .gte('created_at', startUtc.toIso8601String())
        .lt('created_at', endUtc.toIso8601String())
        .order('created_at', ascending: true);
    return (rows as List).map((r) {
      final m = r as Map<String, dynamic>;
      return _Sig(
        DateTime.parse(m['created_at'] as String).toLocal(),
        ((m['probability'] as num?) ?? 0).toDouble(),
        (m['type'] == 'Bull') || (m['upbreakout'] == true),
        m['entry'] == true,
      );
    }).toList();
  }

  Future<void> _load({bool silent = false}) async {
    final req = ++_req;
    if (!silent && mounted) {
      setState(() {
        _status = _Status.loading;
        _selected = null;
      });
    }
    try {
      final current = await _fetchCurrent();
      if (current == null) {
        if (mounted && req == _req) setState(() => _status = _Status.noData);
        return;
      }

      // Latest trading day that actually has candles (handles holidays).
      var day = _latestWeekday(DateTime.now());
      var bars = await _fetchBars(day, _symbol);
      var guard = 0;
      while (bars.isEmpty && guard < _kMaxLookbackDays) {
        day = _prevWeekday(day);
        bars = await _fetchBars(day, _symbol);
        guard++;
      }
      final signals = bars.isEmpty ? <_Sig>[] : await _fetchSignals(day);

      if (!mounted || req != _req) return;
      setState(() {
        _current = current;
        _bars = bars;
        _signals = signals;
        _day = day;
        _status = bars.isEmpty ? _Status.noData : _Status.ready;
      });
    } catch (e) {
      debugPrint('market sentiment card error: $e');
      if (mounted && req == _req && (!silent || _current == null)) {
        setState(() => _status = _Status.error);
      }
    }
  }

  // ── derived ─────────────────────────────────────────────────────────────

  List<_Sig> get _filtered => _signals
      .where((s) => s.prob >= _minProb && (!_freshOnly || s.entry))
      .toList();

  String get _dayLabel {
    if (_day == null) return '';
    if (_isToday) return 'Today';
    return 'Last session · ${DateFormat('EEE, d MMM').format(_day!)}';
  }

  void _openFull() => Get.toNamed('/market-sentiments-chart');

  void _openActionsSheet() {
    final p = _P.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _ActionsSheet(
        p: p,
        onChart: () {
          Navigator.of(context).maybePop();
          _openFull();
        },
        onAccuracy: () {
          Navigator.of(context).maybePop();
          Get.toNamed('/backtest/nifty');
        },
      ),
    );
  }

  // ── build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final p = _P.of(context);
    return Padding(
      padding: widget.margin,
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: p.border),
          boxShadow: [
            BoxShadow(
                color: p.shadow, blurRadius: 18, offset: const Offset(0, 8)),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 250),
          alignment: Alignment.topCenter,
          child: _body(p),
        ),
      ),
    );
  }

  Widget _body(_P p) {
    switch (_status) {
      case _Status.loading:
        return SizedBox(
          height: 220,
          child: Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child:
                  CircularProgressIndicator(strokeWidth: 2.4, color: p.accent),
            ),
          ),
        );
      case _Status.error:
        return _Message(
          p: p,
          icon: Icons.cloud_off_rounded,
          color: p.bear,
          text: "Couldn't load market sentiment",
          action: 'Retry',
          onAction: _load,
        );
      case _Status.noData:
        return _Message(
          p: p,
          icon: Icons.event_busy_rounded,
          color: p.mutedText,
          text: 'No price data found for the latest session',
          action: 'Reload',
          onAction: _load,
        );
      case _Status.ready:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _header(p),
            const SizedBox(height: 12),
            _meterRow(p),
            const SizedBox(height: 12),
            _chartBlock(p),
            const SizedBox(height: 10),
            _filters(p),
            if (_selected != null) ...[
              const SizedBox(height: 10),
              _selectedStrip(p, _selected!),
            ],
            const SizedBox(height: 10),
            Text(
              'A guide, not investment advice. Markets can surprise, and past results don\'t promise future ones.',
              style:
                  TextStyle(fontSize: 10.5, height: 1.35, color: p.mutedText),
            ),
          ],
        );
    }
  }

  // ── header ──────────────────────────────────────────────────────────────

  Widget _header(_P p) {
    final live = _isToday;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Market Sentiment',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: p.titleText)),
              const SizedBox(height: 2),
              Row(children: [
                if (live) ...[
                  _Dot(color: const Color(0xFF10B981)),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    '$_dayLabel · ${_kBarMinutes}m chart',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: p.subText),
                  ),
                ),
              ]),
            ],
          ),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _openActionsSheet,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(Icons.info_outline_rounded, size: 19, color: p.subText),
          ),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _openFull,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(Icons.open_in_full_rounded, size: 18, color: p.subText),
          ),
        ),
      ],
    );
  }

  // ── meter ───────────────────────────────────────────────────────────────

  Widget _meterRow(_P p) {
    final c = _current!;
    final col = c.dir == 1 ? p.bull : (c.dir == -1 ? p.bear : p.neutral);
    final strength = c.dir == 0 ? 'No clear winner' : _strength(c.prob);
    final icon = c.dir == 1
        ? Icons.trending_up_rounded
        : (c.dir == -1
            ? Icons.trending_down_rounded
            : Icons.trending_flat_rounded);

    return GestureDetector(
        onTap: _openActionsSheet,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
          decoration: BoxDecoration(
            color: col.withValues(alpha: p.dark ? 0.10 : 0.07),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: col.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Column(mainAxisSize: MainAxisSize.min, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: c.score),
                  duration: const Duration(milliseconds: 1100),
                  curve: Curves.easeOutBack,
                  builder: (_, v, __) => SizedBox(
                    width: 150,
                    height: 80,
                    child: CustomPaint(
                      painter: _MeterPainter(
                        score: v,
                        bear: p.bear,
                        neutral: p.neutral,
                        bull: p.bull,
                        needle: p.titleText,
                        tick: p.mutedText,
                        hub: p.surface,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: 150,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Bear',
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: p.bear)),
                        Text('Bull',
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: p.bull)),
                      ],
                    ),
                  ),
                ),
              ]),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(icon, size: 20, color: col),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(c.label,
                            style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                                color: col)),
                      ),
                    ]),
                    const SizedBox(height: 2),
                    Text(
                      c.dir == 0
                          ? strength
                          : '$strength · ${c.prob.round()}% sure',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: p.titleText),
                    ),
                    if (c.gauges.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(c.gauges,
                          style: TextStyle(fontSize: 11.5, color: p.subText)),
                    ],
                    const SizedBox(height: 2),
                    Text('Updated ${timeago.format(c.ts)}',
                        style: TextStyle(fontSize: 10.5, color: p.mutedText)),
                  ],
                ),
              ),
            ],
          ),
        ));
  }

  // ── chart ───────────────────────────────────────────────────────────────

  Widget _symbolSwitch(_P p) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: p.chip,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final s in _kSymbols)
            GestureDetector(
              onTap: () {
                if (s == _symbol) return;
                setState(() => _symbol = s);
                _load();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: s == _symbol ? p.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(_symLabel(s),
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: s == _symbol ? Colors.white : p.subText)),
              ),
            ),
        ]),
      );

  Widget _chartBlock(_P p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _symbolSwitch(p),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 2, children: [
          _Legend('▲', p.bull, 'Fresh up', p),
          _Legend('▼', p.bear, 'Fresh down', p),
          _Legend('◆', p.bull, 'Up signal', p),
          _Legend('■', p.bear, 'Down signal', p),
        ]),
        const SizedBox(height: 4),
        SizedBox(height: 260, child: _chart(p)),
      ],
    );
  }

  ScatterSeries<_Marker, DateTime> _series(
    List<_Marker> pts, {
    required Color color,
    required Color border,
    required DataMarkerType shape,
    required double size,
  }) =>
      ScatterSeries<_Marker, DateTime>(
        dataSource: pts,
        xValueMapper: (m, _) => m.ts,
        yValueMapper: (m, _) => m.price,
        color: color,
        markerSettings: MarkerSettings(
          isVisible: true,
          width: size,
          height: size,
          shape: shape,
          color: color,
          borderColor: border,
          borderWidth: 1.4,
        ),
        animationDuration: 0,
        enableTooltip: false,
        onPointTap: (args) {
          final i = args.pointIndex;
          if (i != null && i < pts.length) {
            setState(() => _selected = pts[i].sig);
          }
        },
      );

  Widget _chart(_P p) {
    final byKey = {for (final b in _bars) b.ts.millisecondsSinceEpoch: b};

    final bigUp = <_Marker>[], bigDown = <_Marker>[];
    final smallUp = <_Marker>[], smallDown = <_Marker>[];

    for (final s in _filtered) {
      final b = byKey[_bucket(s.ts).millisecondsSinceEpoch];
      if (b == null) continue;
      final range = (b.high - b.low).abs();
      final off = range > 0
          ? range * (s.entry ? 0.35 : 0.15)
          : b.close * (s.entry ? 0.001 : 0.0005);
      if (s.isBull) {
        final m = _Marker(b.ts, b.high + off, s);
        (s.entry ? bigUp : smallUp).add(m);
      } else {
        final m = _Marker(b.ts, b.low - off, s);
        (s.entry ? bigDown : smallDown).add(m);
      }
    }

    final grid = p.mutedText.withValues(alpha: 0.18);
    final lbl = p.subText;
    final border = p.dark ? Colors.white : const Color(0xFF0D0F14);
    final d = _day!;

    return SfCartesianChart(
      backgroundColor: Colors.transparent,
      plotAreaBorderWidth: 0,
      margin: const EdgeInsets.only(left: 0, right: 4, top: 4, bottom: 0),
      zoomPanBehavior: _zoom,
      legend: const Legend(isVisible: false),
      primaryXAxis: DateTimeAxis(
        minimum: DateTime(d.year, d.month, d.day, 9, 15),
        maximum: DateTime(d.year, d.month, d.day, 15, 30),
        intervalType: DateTimeIntervalType.minutes,
        interval: 60,
        dateFormat: DateFormat('h a'),
        axisLine: AxisLine(width: 0.5, color: grid),
        majorGridLines: MajorGridLines(width: 0.3, color: grid),
        majorTickLines: const MajorTickLines(size: 0),
        labelStyle: TextStyle(fontSize: 10, color: lbl),
        edgeLabelPlacement: EdgeLabelPlacement.shift,
      ),
      primaryYAxis: NumericAxis(
        opposedPosition: true,
        numberFormat: NumberFormat('#,###'),
        axisLine: const AxisLine(width: 0),
        majorTickLines: const MajorTickLines(size: 0),
        majorGridLines: MajorGridLines(width: 0.3, color: grid),
        labelStyle: TextStyle(fontSize: 10, color: lbl),
      ),
      series: <CartesianSeries>[
        CandleSeries<_Bar, DateTime>(
          dataSource: _bars,
          xValueMapper: (b, _) => b.ts,
          openValueMapper: (b, _) => b.open,
          highValueMapper: (b, _) => b.high,
          lowValueMapper: (b, _) => b.low,
          closeValueMapper: (b, _) => b.close,
          bullColor: p.bull,
          bearColor: p.bear,
          enableSolidCandles: true,
          animationDuration: 0,
        ),
        if (smallUp.isNotEmpty)
          _series(smallUp,
              color: p.bull,
              border: border,
              shape: DataMarkerType.diamond,
              size: 8),
        if (smallDown.isNotEmpty)
          _series(smallDown,
              color: p.bear,
              border: border,
              shape: DataMarkerType.rectangle,
              size: 7),
        if (bigUp.isNotEmpty)
          _series(bigUp,
              color: p.bull,
              border: border,
              shape: DataMarkerType.triangle,
              size: 15),
        if (bigDown.isNotEmpty)
          _series(bigDown,
              color: p.bear,
              border: border,
              shape: DataMarkerType.invertedTriangle,
              size: 15),
      ],
    );
  }

  // ── filters ─────────────────────────────────────────────────────────────

  Widget _filters(_P p) {
    final shown = _filtered.length;
    final accent = p.accent;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      decoration: BoxDecoration(
        color: p.chip,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text('Min confidence',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: p.titleText)),
            ),
            Text('${_minProb.round()}%',
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w800, color: accent)),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: () => setState(() => _freshOnly = !_freshOnly),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: _freshOnly
                      ? accent.withValues(alpha: 0.15)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: _freshOnly
                          ? accent.withValues(alpha: 0.6)
                          : p.border),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.flag_rounded,
                      size: 12, color: _freshOnly ? accent : p.subText),
                  const SizedBox(width: 4),
                  Text('Fresh only',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _freshOnly ? accent : p.subText)),
                ]),
              ),
            ),
          ]),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: accent,
              thumbColor: accent,
              inactiveTrackColor: p.border,
              overlayColor: accent.withValues(alpha: 0.15),
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              value: _minProb,
              min: 50,
              max: 95,
              divisions: 9,
              onChanged: (v) => setState(() {
                _minProb = v;
                if (_selected != null && _selected!.prob < v) _selected = null;
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              '$shown of ${_signals.length} signals shown · tap a marker for details',
              style: TextStyle(fontSize: 11, color: p.mutedText),
            ),
          ),
        ],
      ),
    );
  }

  Widget _selectedStrip(_P p, _Sig s) {
    final col = s.isBull ? p.bull : p.bear;
    final bar = _bars.cast<_Bar?>().firstWhere(
          (b) => b!.ts == _bucket(s.ts),
          orElse: () => null,
        );
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: col.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: col.withValues(alpha: 0.35)),
      ),
      child: Row(children: [
        Icon(s.isBull ? Icons.trending_up_rounded : Icons.trending_down_rounded,
            color: col, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${s.isBull ? 'Bullish' : 'Bearish'} · ${_strength(s.prob)}${s.entry ? ' · Fresh move' : ''}',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: p.titleText),
              ),
              Text(
                '${DateFormat('h:mm a').format(s.ts)}'
                '${bar != null ? ' · price ${NumberFormat('#,##0.0').format(bar.close)}' : ''}',
                style: TextStyle(fontSize: 11.5, color: p.subText),
              ),
            ],
          ),
        ),
        Text('${s.prob.round()}%',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w800, color: col)),
        const SizedBox(width: 4),
        InkWell(
          onTap: () => setState(() => _selected = null),
          child: Icon(Icons.close_rounded, size: 16, color: p.mutedText),
        ),
      ]),
    );
  }
}

// ============================================================================
// SMALL WIDGETS
// ============================================================================

class _Legend extends StatelessWidget {
  final String glyph, text;
  final Color color;
  final _P p;
  const _Legend(this.glyph, this.color, this.text, this.p);

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Text(glyph, style: TextStyle(fontSize: 10.5, color: color)),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: 10.5, color: p.subText)),
      ]);
}

class _Dot extends StatefulWidget {
  final Color color;
  const _Dot({required this.color});
  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween<double>(begin: 0.35, end: 1).animate(_c),
        child: Container(
          width: 6,
          height: 6,
          decoration:
              BoxDecoration(shape: BoxShape.circle, color: widget.color),
        ),
      );
}

class _Message extends StatelessWidget {
  final _P p;
  final IconData icon;
  final Color color;
  final String text, action;
  final VoidCallback onAction;
  const _Message({
    required this.p,
    required this.icon,
    required this.color,
    required this.text,
    required this.action,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.titleText)),
        ),
        GestureDetector(
          onTap: onAction,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.refresh_rounded, size: 14, color: p.accent),
            const SizedBox(width: 4),
            Text(action,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.accent)),
          ]),
        ),
      ]);
}

// ============================================================================
// METER PAINTER
//   score: -100 (strong bearish) … 0 (undecided) … +100 (strong bullish)
//   The "70" tick marks sit where confidence crosses the Strong threshold.
// ============================================================================

class _MeterPainter extends CustomPainter {
  final double score;
  final Color bear, neutral, bull, needle, tick, hub;
  const _MeterPainter({
    required this.score,
    required this.bear,
    required this.neutral,
    required this.bull,
    required this.needle,
    required this.tick,
    required this.hub,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final center = Offset(size.width / 2, size.height - 8);
    final radius = math.min(size.width / 2 - stroke, size.height - 22);
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Track: bearish → undecided → bullish
    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: math.pi,
          endAngle: 2 * math.pi,
          colors: [bear, neutral, bull],
        ).createShader(rect),
    );

    // Strong-zone ticks at ±70
    double angleFor(double sc) =>
        math.pi + ((sc.clamp(-100, 100) + 100) / 200) * math.pi;
    final tickPaint = Paint()
      ..color = tick
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final sc in const [-_kStrongProb, _kStrongProb]) {
      final a = angleFor(sc);
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(center + dir * (radius - stroke / 2 - 5),
          center + dir * (radius + stroke / 2 + 4), tickPaint);
    }

    // Needle
    final a = angleFor(score);
    final dir = Offset(math.cos(a), math.sin(a));
    canvas.drawLine(
      center,
      center + dir * (radius - stroke / 2 - 4),
      Paint()
        ..color = needle
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(center, 7, Paint()..color = needle);
    canvas.drawCircle(center, 3, Paint()..color = hub);
  }

  @override
  bool shouldRepaint(covariant _MeterPainter o) =>
      o.score != score || o.needle != needle || o.tick != tick;
}

// ============================================================================
// ACTIONS SHEET — calm info + two CTAs
// ============================================================================

class _ActionsSheet extends StatefulWidget {
  final _P p;
  final VoidCallback onChart;
  final VoidCallback onAccuracy;
  const _ActionsSheet({
    required this.p,
    required this.onChart,
    required this.onAccuracy,
  });

  @override
  State<_ActionsSheet> createState() => _ActionsSheetState();
}

class _ActionsSheetState extends State<_ActionsSheet>
    with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..forward();

  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _enter.dispose();
    _loop.dispose();
    super.dispose();
  }

  Widget _stagger(double start, double end, Widget child) {
    final anim = CurvedAnimation(
      parent: _enter,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (_, c) => Opacity(
        opacity: anim.value,
        child: Transform.translate(
          offset: Offset(0, (1 - anim.value) * 14),
          child: c,
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final maxH = MediaQuery.of(context).size.height * 0.9;

    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      padding: EdgeInsets.fromLTRB(16, 10, 16, 14 + bottomInset),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: p.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _stagger(
                    0.0,
                    0.35,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Market Sentiments',
                            style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                color: p.titleText)),
                        const SizedBox(height: 3),
                        Text(
                          'Is the market mood positive or negative right now?',
                          style: TextStyle(
                              fontSize: 13, height: 1.3, color: p.subText),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _stagger(
                    0.1,
                    0.5,
                    Row(
                      children: [
                        Expanded(
                          child: _LegendChip(
                            p: p,
                            icon: Icons.trending_up_rounded,
                            label: 'Up',
                            hint: 'More buyers',
                            color: p.bull,
                            loop: _loop,
                            phase: 0.0,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _LegendChip(
                            p: p,
                            icon: Icons.trending_flat_rounded,
                            label: 'Unsure',
                            hint: 'No clear winner',
                            color: p.neutral,
                            loop: _loop,
                            phase: 0.33,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _LegendChip(
                            p: p,
                            icon: Icons.trending_down_rounded,
                            label: 'Down',
                            hint: 'More sellers',
                            color: p.bear,
                            loop: _loop,
                            phase: 0.66,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _stagger(
                    0.18,
                    0.6,
                    Column(
                      children: [
                        _TipRow(
                          p: p,
                          icon: Icons.speed_rounded,
                          bold: 'The meter:',
                          text:
                              'Needle left is bearish, right is bullish. Past the tick marks (70%) means a strong signal.',
                        ),
                        const SizedBox(height: 8),
                        _TipRow(
                          p: p,
                          icon: Icons.flag_rounded,
                          bold: 'Fresh moves:',
                          text:
                              'Big arrows on the chart mark the first signal after a change in direction.',
                        ),
                        const SizedBox(height: 8),
                        _TipRow(
                          p: p,
                          icon: Icons.percent_rounded,
                          bold: 'Min confidence:',
                          text:
                              'The slider hides signals the engine is less sure about.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          _stagger(
            0.25,
            0.8,
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _CtaCard(
                      p: p,
                      filled: true,
                      title: 'All signals',
                      subtitle: 'See every past prediction on the price chart',
                      buttonLabel: 'View chart',
                      buttonIcon: Icons.candlestick_chart_rounded,
                      onTap: widget.onChart,
                      visual: AnimatedBuilder(
                        animation: Listenable.merge([_enter, _loop]),
                        builder: (_, __) => CustomPaint(
                          painter: _SignalsPainter(
                            progress: Curves.easeInOutCubic.transform(
                              ((_enter.value - 0.25) / 0.6).clamp(0.0, 1.0),
                            ),
                            pulse: _loop.value,
                          ),
                          size: Size.infinite,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _CtaCard(
                      p: p,
                      filled: false,
                      title: 'Accuracy',
                      subtitle:
                          'How often our past predictions turned out right',
                      buttonLabel: 'See accuracy',
                      buttonIcon: Icons.insights_rounded,
                      onTap: widget.onAccuracy,
                      visual: AnimatedBuilder(
                        animation: Listenable.merge([_enter, _loop]),
                        builder: (_, __) => CustomPaint(
                          painter: _BarsPainter(
                            progress:
                                ((_enter.value - 0.3) / 0.65).clamp(0.0, 1.0),
                            pulse: _loop.value,
                            color: p.accent,
                            track: p.border,
                          ),
                          size: Size.infinite,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _stagger(
            0.5,
            1.0,
            Text(
              'A guide, not investment advice. Markets can surprise, and past results don\'t promise future ones.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: p.mutedText.withValues(alpha: 0.9),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendChip extends StatelessWidget {
  final _P p;
  final IconData icon;
  final String label;
  final String hint;
  final Color color;
  final Animation<double> loop;
  final double phase;
  const _LegendChip({
    required this.p,
    required this.icon,
    required this.label,
    required this.hint,
    required this.color,
    required this.loop,
    required this.phase,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: p.border.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedBuilder(
                animation: loop,
                builder: (_, __) {
                  final t = (loop.value + phase) % 1.0;
                  final s = 1.0 + 0.16 * math.sin(t * math.pi);
                  return Transform.scale(
                    scale: s,
                    child: Icon(icon, size: 20, color: color),
                  );
                },
              ),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: p.titleText)),
            ],
          ),
          const SizedBox(height: 3),
          Text(hint,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: p.mutedText)),
        ],
      ),
    );
  }
}

class _TipRow extends StatelessWidget {
  final _P p;
  final IconData icon;
  final String bold;
  final String text;
  const _TipRow({
    required this.p,
    required this.icon,
    required this.bold,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 16, color: p.mutedText),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$bold ',
                  style:
                      TextStyle(fontWeight: FontWeight.w700, color: p.subText),
                ),
                TextSpan(text: text),
              ],
            ),
            style: TextStyle(fontSize: 13, height: 1.4, color: p.mutedText),
          ),
        ),
      ],
    );
  }
}

class _CtaCard extends StatefulWidget {
  final _P p;
  final bool filled;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final IconData buttonIcon;
  final Widget visual;
  final VoidCallback onTap;
  const _CtaCard({
    required this.p,
    required this.filled,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.buttonIcon,
    required this.visual,
    required this.onTap,
  });

  @override
  State<_CtaCard> createState() => _CtaCardState();
}

class _CtaCardState extends State<_CtaCard> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final f = widget.filled;
    final titleC = f ? Colors.white : p.titleText;
    final subC = f ? Colors.white.withValues(alpha: 0.85) : p.subText;
    final btnBg = f ? Colors.white : p.accent;
    final btnFg = f ? p.accent : Colors.white;

    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: f
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [p.accent, Color.lerp(p.accent, p.bull, 0.6)!],
                  )
                : null,
            color: f ? null : p.surface,
            borderRadius: BorderRadius.circular(20),
            border:
                f ? null : Border.all(color: p.accent.withValues(alpha: 0.5)),
            boxShadow: [
              BoxShadow(
                color: p.accent.withValues(alpha: f ? 0.30 : 0.12),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                  height: 62, width: double.infinity, child: widget.visual),
              const SizedBox(height: 12),
              Text(widget.title,
                  style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      color: titleC)),
              const SizedBox(height: 3),
              Expanded(
                child: Text(widget.subtitle,
                    style:
                        TextStyle(fontSize: 12.5, height: 1.35, color: subC)),
              ),
              const SizedBox(height: 10),
              Container(
                height: 42,
                decoration: BoxDecoration(
                  color: btnBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(widget.buttonIcon, size: 17, color: btnFg),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(widget.buttonLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: btnFg)),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_forward_rounded, size: 16, color: btnFg),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SignalsPainter extends CustomPainter {
  final double progress;
  final double pulse;
  _SignalsPainter({required this.progress, required this.pulse});

  static const _ys = [0.75, 0.58, 0.66, 0.38, 0.50, 0.22, 0.34, 0.10];
  static const _signalIdx = [2, 4, 7];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final n = _ys.length;
    final pts = List.generate(
      n,
      (i) => Offset(
        size.width * i / (n - 1),
        size.height * 0.12 + size.height * 0.76 * _ys[i],
      ),
    );

    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.12)
      ..strokeWidth = 1;
    for (var i = 1; i <= 2; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < n - 1; i++) {
      final a = pts[i], b = pts[i + 1];
      final mx = (a.dx + b.dx) / 2;
      path.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }

    final metric = path.computeMetrics().first;
    final drawn = metric.extractPath(0, metric.length * progress);

    canvas.drawPath(
      drawn,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    for (final idx in _signalIdx) {
      final at = idx / (n - 1);
      if (progress < at) continue;
      final pop = ((progress - at) / 0.12).clamp(0.0, 1.0);
      final c = pts[idx];
      final isLast = idx == n - 1;

      if (isLast) {
        canvas.drawCircle(
          c,
          5 + 7 * pulse,
          Paint()..color = Colors.white.withValues(alpha: 0.35 * (1 - pulse)),
        );
      }
      canvas.drawCircle(c, 5.5 * pop, Paint()..color = Colors.white);
      canvas.drawCircle(c, 2.6 * pop, Paint()..color = const Color(0xFF6366F1));
    }
  }

  @override
  bool shouldRepaint(covariant _SignalsPainter old) =>
      old.progress != progress || old.pulse != pulse;
}

class _BarsPainter extends CustomPainter {
  final double progress;
  final double pulse;
  final Color color;
  final Color track;
  _BarsPainter({
    required this.progress,
    required this.pulse,
    required this.color,
    required this.track,
  });

  static const _hs = [0.40, 0.58, 0.48, 0.72, 0.62, 0.86, 0.78];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final n = _hs.length;
    const gap = 5.0;
    final bw = (size.width - gap * (n - 1)) / n;

    for (var i = 0; i < n; i++) {
      final start = i * 0.08;
      final t = Curves.easeOutBack
          .transform(((progress - start) / 0.55).clamp(0.0, 1.0));
      final x = i * (bw + gap);
      final full = size.height * _hs[i];
      final isLast = i == n - 1;
      final h = full * t + (isLast ? 3 * pulse * t : 0);

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 0, bw, size.height),
          const Radius.circular(5),
        ),
        Paint()..color = track.withValues(alpha: 0.45),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, size.height - h, bw, h),
          const Radius.circular(5),
        ),
        Paint()
          ..color = isLast ? color : color.withValues(alpha: 0.35 + 0.05 * i),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) =>
      old.progress != progress || old.pulse != pulse;
}
