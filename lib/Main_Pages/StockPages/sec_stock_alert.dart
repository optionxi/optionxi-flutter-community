import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timeago/timeago.dart' as timeago;

// ─────────────────────────────────────────────
// Data Model (unchanged)
// ─────────────────────────────────────────────
class AlertModel {
  final int id;
  final String date;
  final String description;
  final String createdAt;
  final String updatedAt;
  final String? symbol;
  final String? sentiment;
  final double? close;
  final double? prevClose;
  final double? pcnt;
  final double? high;
  final double? low;
  final double? week52High;
  final double? week52Low;
  final double? prevDayLow;
  final double? prevDayHigh;
  final double? volume;
  final double? sma5Volume;
  final double? open;

  AlertModel({
    required this.id,
    required this.date,
    required this.description,
    required this.createdAt,
    required this.updatedAt,
    this.symbol,
    this.sentiment,
    this.close,
    this.prevClose,
    this.pcnt,
    this.high,
    this.low,
    this.week52High,
    this.week52Low,
    this.prevDayLow,
    this.prevDayHigh,
    this.volume,
    this.sma5Volume,
    this.open,
  });

  factory AlertModel.fromJson(Map<String, dynamic> json) {
    return AlertModel(
      id: json['id'] ?? 0,
      date: json['date'] ?? '',
      description: json['description'] ?? '',
      createdAt: json['created_at'] ?? DateTime.now().toIso8601String(),
      updatedAt: json['updated_at'] ?? DateTime.now().toIso8601String(),
      symbol: json['symbol'],
      sentiment: json['sentiment'],
      close: json['close']?.toDouble(),
      prevClose: json['prev_close']?.toDouble(),
      pcnt: json['pcnt']?.toDouble(),
      high: json['high']?.toDouble(),
      low: json['low']?.toDouble(),
      week52High: json['week_52_high']?.toDouble(),
      week52Low: json['week_52_low']?.toDouble(),
      prevDayLow: json['prev_day_low']?.toDouble(),
      prevDayHigh: json['prev_day_high']?.toDouble(),
      volume: json['volume']?.toDouble(),
      sma5Volume: json['sma5_volume']?.toDouble(),
      open: json['open']?.toDouble(),
    );
  }

  String get cleanSymbol => (symbol ?? '')
      .replaceAll('NSE:', '')
      .replaceAll('-EQ', '')
      .replaceAll('-BE', '')
      .replaceAll('-BZ', '');
}

// ─────────────────────────────────────────────
// Supabase Service (unchanged)
// ─────────────────────────────────────────────
class AlertsService {
  static final _supabase = Supabase.instance.client;

  static Future<Map<String, dynamic>> getAlertsBySymbol(
    String symbol, {
    int page = 1,
    int pageSize = 30,
  }) async {
    try {
      final from = (page - 1) * pageSize;
      final to = from + pageSize - 1;

      final response = await _supabase
          .from('live_scanner_v2')
          .select('*')
          .eq('symbol', symbol.toUpperCase())
          .order('created_at', ascending: false)
          .range(from, to);

      final List<AlertModel> alerts = (response as List)
          .map((item) => AlertModel.fromJson(item as Map<String, dynamic>))
          .toList();

      return {
        'data': alerts,
        'count': response.length,
        'page': page,
        'pageSize': pageSize,
      };
    } catch (error) {
      throw Exception('Error fetching alerts for $symbol: $error');
    }
  }
}

// ─────────────────────────────────────────────
// Design tokens (match the stock detail page)
// ─────────────────────────────────────────────
class _T {
  final bool dark;
  const _T(this.dark);

  factory _T.of(BuildContext context) =>
      _T(Theme.of(context).brightness == Brightness.dark);

  Color get surface => dark ? const Color(0xFF111318) : Colors.white;
  Color get subtle => dark ? const Color(0xFF181B22) : const Color(0xFFF5F6FA);
  Color get border => dark ? const Color(0xFF1E2128) : const Color(0xFFE8EAF0);
  Color get text => dark ? const Color(0xFFEEF0F5) : const Color(0xFF0D0F14);
  Color get sub => dark ? const Color(0xFF8B92A5) : const Color(0xFF6B7280);
  Color get muted => dark ? const Color(0xFF5A6070) : const Color(0xFF9AA1AF);
  Color get accent => dark ? const Color(0xFF3B82F6) : const Color(0xFF2563EB);
  Color get pos => dark ? const Color(0xFF22C55E) : const Color(0xFF16A34A);
  Color get neg => dark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);
  Color get skeleton =>
      dark ? const Color(0xFF1A1D24) : const Color(0xFFEAECF2);
}

// Plain-language sentiment (no jargon)
class _Tone {
  final Color color;
  final IconData icon;
  final String label;
  const _Tone(this.color, this.icon, this.label);
}

_Tone _toneOf(String? sentiment, _T t) {
  switch (sentiment?.toLowerCase()) {
    case 'bullish':
      return _Tone(t.pos, Icons.north_east_rounded, 'Positive');
    case 'bearish':
      return _Tone(t.neg, Icons.south_east_rounded, 'Negative');
    default:
      return _Tone(t.muted, Icons.east_rounded, 'Neutral');
  }
}

String _price(double? v) =>
    v == null ? '--' : '₹${NumberFormat('#,##,##0.00').format(v)}';

// ─────────────────────────────────────────────
// Pulse (simple skeleton animation)
// ─────────────────────────────────────────────
class _Pulse extends StatefulWidget {
  final Widget child;
  const _Pulse({required this.child});

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1.0)
          .animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: widget.child,
    );
  }
}

// ─────────────────────────────────────────────
// Loading skeleton
// ─────────────────────────────────────────────
class StockAlertsShimmerLoader extends StatelessWidget {
  const StockAlertsShimmerLoader({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final t = _T.of(context);
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: t.skeleton,
            borderRadius: BorderRadius.circular(4),
          ),
        );

    return _Pulse(
      child: Column(
        children: List.generate(
          3,
          (_) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration:
                      BoxDecoration(color: t.skeleton, shape: BoxShape.circle),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bar(double.infinity, 12),
                      const SizedBox(height: 6),
                      bar(150, 12),
                      const SizedBox(height: 8),
                      bar(80, 10),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    bar(60, 12),
                    const SizedBox(height: 6),
                    bar(40, 10)
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// One alert row (used inside the section card)
// ─────────────────────────────────────────────
class _AlertRow extends StatelessWidget {
  final AlertModel alert;
  final DateTime when;
  final bool showSymbol;

  const _AlertRow({
    required this.alert,
    required this.when,
    this.showSymbol = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = _T.of(context);
    final tone = _toneOf(alert.sentiment, t);

    final pct = alert.pcnt;
    final pctUp = (pct ?? 0) >= 0;
    final pctColor = pct == null ? t.muted : (pctUp ? t.pos : t.neg);
    final pctText =
        pct == null ? '' : '${pctUp ? '+' : ''}${pct.toStringAsFixed(2)}%';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tone.color.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(tone.icon, size: 18, color: tone.color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showSymbol) ...[
                  Text(
                    alert.cleanSymbol,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: t.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  alert.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                    color: t.text,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      tone.label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: tone.color,
                      ),
                    ),
                    Text(
                      '  ·  ${timeago.format(when.toLocal())}',
                      style: TextStyle(fontSize: 11.5, color: t.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _price(alert.close),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: t.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (pctText.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  pctText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: pctColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// Standalone card version (kept so other pages that list alerts still work)
class StockAlertSingleItem extends StatelessWidget {
  final AlertModel alert;
  final int index;
  final DateTime alertDatetime;

  const StockAlertSingleItem({
    Key? key,
    required this.alert,
    required this.index,
    required this.alertDatetime,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final t = _T.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: _AlertRow(alert: alert, when: alertDatetime, showSymbol: true),
    );
  }
}

// ─────────────────────────────────────────────
// Empty / error states
// ─────────────────────────────────────────────
class _MessageState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _MessageState({
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final t = _T.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: t.subtle, shape: BoxShape.circle),
            child: Icon(icon, size: 24, color: t.muted),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: t.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.45, color: t.sub),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                foregroundColor: t.accent,
                side: BorderSide(color: t.border),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              ),
              child: Text(
                actionLabel!,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Section
// ─────────────────────────────────────────────
class StockAlertsSectionSub extends StatefulWidget {
  final String symbol;

  const StockAlertsSectionSub({Key? key, required this.symbol})
      : super(key: key);

  @override
  State<StockAlertsSectionSub> createState() => _StockAlertsSectionSubState();
}

class _StockAlertsSectionSubState extends State<StockAlertsSectionSub> {
  static const int _pageSize = 5;

  List<AlertModel> alerts = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _fetchAlerts();
  }

  Future<void> _fetchAlerts() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await AlertsService.getAlertsBySymbol(
        widget.symbol,
        page: 1,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        alerts = result['data'] as List<AlertModel>;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  // "NSE:RELIANCE-EQ" -> "RELIANCE"
  String get _shortSymbol {
    final s = widget.symbol.toUpperCase();
    final noPrefix = s.contains(':') ? s.split(':')[1] : s;
    return noPrefix.split('-')[0];
  }

  @override
  Widget build(BuildContext context) {
    final t = _T.of(context);

    Widget body;
    if (error != null) {
      body = _MessageState(
        icon: Icons.cloud_off_rounded,
        title: "Couldn't load alerts",
        body: 'Check your connection and try again.',
        actionLabel: 'Try again',
        onAction: _fetchAlerts,
      );
    } else if (loading) {
      body = const StockAlertsShimmerLoader();
    } else if (alerts.isEmpty) {
      body = _MessageState(
        icon: Icons.notifications_none_rounded,
        title: 'No alerts yet',
        body:
            "When something notable happens with $_shortSymbol, you'll see it here.",
      );
    } else {
      body = Column(
        children: [
          for (int i = 0; i < alerts.length; i++) ...[
            _AlertRow(
              alert: alerts[i],
              when: DateTime.tryParse(alerts[i].createdAt) ?? DateTime.now(),
            ),
            if (i != alerts.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                endIndent: 16,
                color: t.border,
              ),
          ],
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Recent alerts',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: t.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Notable moves we spotted in $_shortSymbol',
                  style: TextStyle(fontSize: 12.5, color: t.sub),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: body,
          ),
          // Single clear CTA
          if (!loading && error == null && alerts.length >= _pageSize)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton(
                  onPressed: () =>
                      Navigator.pushNamed(context, '/alerts/$_shortSymbol'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: t.accent,
                    side: BorderSide(color: t.border),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Text(
                        'See all alerts',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 13.5),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded, size: 16),
                    ],
                  ),
                ),
              ),
            )
          else
            const SizedBox(height: 8),
        ],
      ),
    );
  }
}
