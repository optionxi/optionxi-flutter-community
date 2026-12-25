import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:optionxi/Main_Pages/ScreenerPro/act_saved_screeners.dart';
import 'package:optionxi/Main_Pages/ScreenerPro/premium_card.dart';
import 'package:optionxi/Main_Pages/StockPages/act_stock_detail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ═══════════════════════════════════════════════════════════════
//  STOCK SCREENER PRO — redesign
//  • Flat, warm-neutral look (no gradients, no neon "AI" colours)
//  • Rules read like sentences: "Current price · is above · 50-day trend line"
//  • First open: sheet suggests ready-made scanners with plain-English rules
//  • Tap a result → opens the real detail page (data passed directly)
//  • Models / services / theme live here and are reused by SavedScannersPage
// ═══════════════════════════════════════════════════════════════

// ─────────────────────────────────────────────
// PLAN LIMITS
// ─────────────────────────────────────────────
const int kFreeScreenerLimit = 10;
const int kBasicScreenerLimit = 30;
const int kProScreenerLimit = 50;
const int kMaxScreenerLimit = 50;

const Map<String, int> kPlanScreenerLimits = {
  'basic': kBasicScreenerLimit,
  'pro': kProScreenerLimit,
  'max': kMaxScreenerLimit,
};

int screenerLimitForPlan(String? planKey) {
  if (planKey == null) return kFreeScreenerLimit;
  return kPlanScreenerLimits[planKey.toLowerCase()] ?? kFreeScreenerLimit;
}

class SubscriptionInfo {
  final bool isPremium;
  final int limit;
  final String? planKey;

  const SubscriptionInfo({
    required this.isPremium,
    required this.limit,
    this.planKey,
  });

  bool get isTopPlan => planKey?.toLowerCase() == 'max';

  static const free =
      SubscriptionInfo(isPremium: false, limit: kFreeScreenerLimit);
}

class SubscriptionService {
  final _sb = Supabase.instance.client;
  String? get _userId => FirebaseAuth.instance.currentUser?.uid;

  Future<SubscriptionInfo> fetchSubscriptionInfo() async {
    if (_userId == null) return SubscriptionInfo.free;
    try {
      final row = await _sb
          .from('subscribed_users')
          .select('active_plan_key, expires_at')
          .eq('suid', _userId!)
          .maybeSingle();

      final planKey = row?['active_plan_key'] as String?;
      if (row == null || planKey == null) return SubscriptionInfo.free;

      final expiresAtRaw = row['expires_at'];
      if (expiresAtRaw != null) {
        final expiresAt = DateTime.tryParse(expiresAtRaw.toString());
        if (expiresAt != null && expiresAt.isBefore(DateTime.now())) {
          return SubscriptionInfo.free;
        }
      }
      return SubscriptionInfo(
        isPremium: true,
        limit: screenerLimitForPlan(planKey),
        planKey: planKey,
      );
    } catch (_) {
      return SubscriptionInfo.free;
    }
  }
}

// ─────────────────────────────────────────────
// THEME  (public — SavedScannersPage reuses it)
// Warm paper + ink, one burnt-orange accent. Flat surfaces.
// ─────────────────────────────────────────────

class Sx {
  final bool dark;
  const Sx(this.dark);
  factory Sx.of(BuildContext context) =>
      Sx(Theme.of(context).brightness == Brightness.dark);

  Color get bg => dark ? const Color(0xFF14130F) : const Color(0xFFF6F4EE);
  Color get surface => dark ? const Color(0xFF1D1C17) : Colors.white;
  Color get surface2 =>
      dark ? const Color(0xFF282721) : const Color(0xFFF0EDE4);
  Color get border => dark ? const Color(0xFF36342C) : const Color(0xFFE2DED2);
  Color get text => dark ? const Color(0xFFF1EFE8) : const Color(0xFF1C1B17);
  Color get sub => dark ? const Color(0xFFA19E92) : const Color(0xFF6A675C);
  Color get accent => dark ? const Color(0xFFE9A54E) : const Color(0xFFB04F0E);
  Color get onAccent => dark ? const Color(0xFF1C1B17) : Colors.white;
  Color get gain => dark ? const Color(0xFF3DBE81) : const Color(0xFF1C8B57);
  Color get loss => dark ? const Color(0xFFEF6A6A) : const Color(0xFFCF3F3F);
  Color get caution => dark ? const Color(0xFFE2B33C) : const Color(0xFF9A6B00);
}

void sxSnack(BuildContext context, String msg, {bool ok = true}) {
  if (!context.mounted) return;
  final c = Sx.of(context);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
            color: ok ? c.gain : c.loss, size: 18),
        const SizedBox(width: 10),
        Expanded(
            child: Text(msg,
                style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFFF1EFE8),
                    fontWeight: FontWeight.w500))),
      ]),
      backgroundColor: const Color(0xFF2A2924),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 90),
      duration: const Duration(seconds: 3),
    ));
}

String _rs(double v) => '₹${NumberFormat('#,##,##0.00').format(v)}';

String formatVolume(double v) {
  if (v >= 1e9) return '${(v / 1e9).toStringAsFixed(1)}B';
  if (v >= 1e7) return '${(v / 1e7).toStringAsFixed(1)}Cr';
  if (v >= 1e5) return '${(v / 1e5).toStringAsFixed(1)}L';
  if (v >= 1e3) return '${(v / 1e3).toStringAsFixed(1)}K';
  return v.toStringAsFixed(0);
}

// ─────────────────────────────────────────────
// SHARED UI ATOMS (public)
// ─────────────────────────────────────────────

class SxCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double radius;

  const SxCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.borderColor,
    this.radius = 16,
  });

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    final r = BorderRadius.circular(radius);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: color ?? c.surface,
        borderRadius: r,
        border: Border.all(color: borderColor ?? c.border),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: r,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

enum SxBtnKind { primary, secondary, danger }

class SxButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final SxBtnKind kind;
  final double height;
  final bool busy;
  final bool fill;

  const SxButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.kind = SxBtnKind.primary,
    this.height = 50,
    this.busy = false,
    this.fill = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    final enabled = onTap != null && !busy;
    final r = BorderRadius.circular(13);
    Color bg;
    Color fg;
    Border? border;
    switch (kind) {
      case SxBtnKind.primary:
        bg = enabled ? c.accent : c.surface2;
        fg = enabled ? c.onAccent : c.sub;
        break;
      case SxBtnKind.secondary:
        bg = Colors.transparent;
        fg = enabled ? c.text : c.sub;
        border = Border.all(color: c.border);
        break;
      case SxBtnKind.danger:
        bg = c.loss.withOpacity(0.10);
        fg = c.loss;
        break;
    }
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: BoxDecoration(color: bg, borderRadius: r, border: border),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: r,
          child: SizedBox(
            height: height,
            child: Center(
              widthFactor: fill ? null : 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: busy
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: fg))
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        if (icon != null) ...[
                          Icon(icon, size: 18, color: fg),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: fg,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SxField extends StatelessWidget {
  final TextEditingController ctrl;
  final String hint;
  final int maxLines;
  final TextInputType? keyboard;
  final ValueChanged<String>? onChanged;
  final String? errorText;

  const SxField({
    super.key,
    required this.ctrl,
    required this.hint,
    this.maxLines = 1,
    this.keyboard,
    this.onChanged,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        decoration: BoxDecoration(
            color: c.surface2,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: errorText != null ? c.loss : c.border)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        child: TextField(
          controller: ctrl,
          maxLines: maxLines,
          keyboardType: keyboard,
          onChanged: onChanged,
          style: TextStyle(fontSize: 14.5, color: c.text),
          decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(fontSize: 14, color: c.sub),
              border: InputBorder.none,
              contentPadding:
                  EdgeInsets.symmetric(vertical: maxLines > 1 ? 10 : 12)),
        ),
      ),
      if (errorText != null)
        Padding(
          padding: const EdgeInsets.only(top: 4, left: 4),
          child:
              Text(errorText!, style: TextStyle(fontSize: 11.5, color: c.loss)),
        ),
    ]);
  }
}

class SxEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;
  const SxEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: c.surface2, shape: BoxShape.circle),
          child: Icon(icon, size: 28, color: c.sub),
        ),
        const SizedBox(height: 16),
        Text(title,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: c.text)),
        const SizedBox(height: 6),
        Text(subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.45, color: c.sub)),
        if (action != null) ...[const SizedBox(height: 18), action!],
      ]),
    );
  }
}

// ─────────────────────────────────────────────
// PLAIN-ENGLISH VOCABULARY
// ─────────────────────────────────────────────

const _maPeriods = [10, 20, 50, 100, 150, 200];

final Map<String, List<String>> kColumnGroups = {
  'Price today': ['close', 'open', 'high', 'low'],
  'Averages & trend lines': [
    for (final n in _maPeriods) 'sma$n',
    for (final n in _maPeriods) 'ema$n',
  ],
  'Trading volume': [
    'vol',
    'curr_day_sma5_volume',
    'prev_day_vol',
    'curr_week_vol',
    'curr_month_vol',
  ],
  'Momentum (RSI)': ['rsi14', 'curr_week_rsi14'],
  'Past highs & lows': [
    'week_max_52_high',
    'week_min_52_low',
    'max_250_high',
    'min_250_low',
  ],
  'Previous days': [
    'prev_day_close',
    'prev_day2_close',
    'prev_day3_close',
    'prev_day_high',
    'prev_day2_high',
    'prev_day3_high',
    'prev_day_low',
    'prev_day2_low',
    'prev_day3_low',
    'prev_day2_vol',
    'prev_day3_vol',
  ],
};

/// Whitelist of columns that may ever reach SQL.
final Set<String> kColumns = {
  for (final l in kColumnGroups.values) ...l,
};

final Map<String, String> kLabels = {
  'close': 'Current price',
  'open': 'Opening price',
  'high': "Today's high",
  'low': "Today's low",
  for (final n in _maPeriods) 'sma$n': '$n-day average (SMA)',
  for (final n in _maPeriods) 'ema$n': '$n-day trend line (EMA)',
  'vol': "Today's volume",
  'curr_day_sma5_volume': 'Usual volume (5-day)',
  'prev_day_vol': "Yesterday's volume",
  'prev_day2_vol': 'Volume 2 days ago',
  'prev_day3_vol': 'Volume 3 days ago',
  'curr_week_vol': "This week's volume",
  'curr_month_vol': "This month's volume",
  'rsi14': 'RSI (momentum score)',
  'curr_week_rsi14': 'Weekly RSI',
  'week_max_52_high': '52-week high',
  'week_min_52_low': '52-week low',
  'max_250_high': '1-year high',
  'min_250_low': '1-year low',
  'prev_day_close': "Yesterday's close",
  'prev_day2_close': 'Close 2 days ago',
  'prev_day3_close': 'Close 3 days ago',
  'prev_day_high': "Yesterday's high",
  'prev_day2_high': 'High 2 days ago',
  'prev_day3_high': 'High 3 days ago',
  'prev_day_low': "Yesterday's low",
  'prev_day2_low': 'Low 2 days ago',
  'prev_day3_low': 'Low 3 days ago',
};

final Map<String, String> kHints = {
  'close': 'The latest traded price',
  'open': 'Price when the market opened today',
  'high': 'Highest price so far today',
  'low': 'Lowest price so far today',
  for (final n in _maPeriods)
    'sma$n': 'Plain average of the last $n closing prices',
  for (final n in _maPeriods)
    'ema$n': 'Like the average, but recent days count more — reacts faster',
  'vol': 'Number of shares traded today',
  'curr_day_sma5_volume': 'Average shares traded per day over 5 days',
  'prev_day_vol': 'Shares traded yesterday',
  'prev_day2_vol': 'Shares traded 2 days ago',
  'prev_day3_vol': 'Shares traded 3 days ago',
  'curr_week_vol': 'Shares traded this week',
  'curr_month_vol': 'Shares traded this month',
  'rsi14':
      'Score 0–100. Above 50: buyers ahead. Above 70: ran up fast. Below 30: sold hard',
  'curr_week_rsi14': 'Same score, measured on weekly candles',
  'week_max_52_high': 'Highest price in the last 52 weeks',
  'week_min_52_low': 'Lowest price in the last 52 weeks',
  'max_250_high': 'Highest price in about a year',
  'min_250_low': 'Lowest price in about a year',
  'prev_day_close': "Yesterday's closing price",
  'prev_day2_close': 'Closing price 2 days ago',
  'prev_day3_close': 'Closing price 3 days ago',
  'prev_day_high': "Yesterday's highest price",
  'prev_day2_high': 'Highest price 2 days ago',
  'prev_day3_high': 'Highest price 3 days ago',
  'prev_day_low': "Yesterday's lowest price",
  'prev_day2_low': 'Lowest price 2 days ago',
  'prev_day3_low': 'Lowest price 3 days ago',
};

String labelOf(String key) => kLabels[key] ?? key;
String hintOf(String key) => kHints[key] ?? '';
bool _isNum(String s) => RegExp(r'^-?\d+(\.\d+)?$').hasMatch(s.trim());

class OpDef {
  final String key;
  final String symbol;
  final String phrase;
  final String example;
  const OpDef(this.key, this.symbol, this.phrase, this.example);
}

const List<OpDef> kOps = [
  OpDef('gt', '>', 'is above', 'e.g. price is above its 50-day line'),
  OpDef('lt', '<', 'is below', 'e.g. RSI is below 35'),
  OpDef('gte', '>=', 'is at least', 'above, or exactly equal'),
  OpDef('lte', '<=', 'is at most', 'below, or exactly equal'),
  OpDef('eq', '=', 'equals', 'exactly the same value'),
];

OpDef? opFor(String key) {
  for (final o in kOps) {
    if (o.key == key) return o;
  }
  return null;
}

// ─────────────────────────────────────────────
// RULE MODEL
// ─────────────────────────────────────────────

class ColumnComparisonFilter {
  String indicatorL;
  String operator;
  String indicatorR;

  ColumnComparisonFilter({
    this.indicatorL = '',
    this.operator = '',
    this.indicatorR = '',
  });

  bool get isEmpty =>
      indicatorL.isEmpty && operator.isEmpty && indicatorR.isEmpty;

  bool get isComplete =>
      indicatorL.isNotEmpty && operator.isNotEmpty && indicatorR.isNotEmpty;

  /// Safe to put into SQL: known column, known operator, known column or number.
  bool get isValid =>
      isComplete &&
      kColumns.contains(indicatorL) &&
      opFor(operator) != null &&
      (kColumns.contains(indicatorR) || _isNum(indicatorR));

  /// "Current price is above 50-day trend line (EMA)"
  String get sentence {
    if (!isComplete) return 'Incomplete rule';
    return '${labelOf(indicatorL)} ${opFor(operator)?.phrase ?? operator} ${labelOf(indicatorR)}';
  }

  /// Compact technical form: "close > ema50"
  String get summary {
    if (!isComplete) return 'Incomplete rule';
    return '${labelOf(indicatorL)} ${opFor(operator)?.symbol ?? operator} ${labelOf(indicatorR)}';
  }

  /// Why this rule matters, in everyday words ('' when we have nothing to add).
  String get plainEnglish => explainFilter(this);

  Map<String, dynamic> toJson() => {
        'indicatorL': indicatorL,
        'operator': operator,
        'indicatorR': indicatorR,
      };

  factory ColumnComparisonFilter.fromJson(Map<String, dynamic> j) =>
      ColumnComparisonFilter(
        indicatorL: (j['indicatorL'] ?? '').toString(),
        operator: (j['operator'] ?? '').toString(),
        indicatorR: (j['indicatorR'] ?? '').toString(),
      );

  bool sameAs(ColumnComparisonFilter o) =>
      indicatorL == o.indicatorL &&
      operator == o.operator &&
      indicatorR == o.indicatorR;
}

String explainFilter(ColumnComparisonFilter f) {
  if (!f.isComplete) return '';
  const known = <String, String>{
    'ema20|gt|ema50':
        'Short-term trend is stronger than the medium-term one — upward momentum.',
    'ema10|gt|ema20': 'The fastest trend line has moved above the medium one.',
    'close|gt|ema20': 'Price is holding above its recent trend.',
    'close|gt|ema50': 'Price is holding above its medium-term trend.',
    'close|gt|sma200': 'The long-term trend is still pointing up.',
    'close|lt|sma50': 'Price has slipped under its 50-day average.',
    'vol|gt|curr_day_sma5_volume':
        'More shares are trading today than on a usual day.',
    'close|gt|prev_day_close': 'Closed higher than yesterday.',
    'close|lt|prev_day_close': 'Closed lower than yesterday.',
    'rsi14|lt|35': 'Sold off hard recently — could be due for a bounce.',
    'rsi14|gt|55': 'Buyers are in control.',
    'rsi14|gt|50': 'Momentum is on the buyers’ side.',
    'high|gte|max_250_high': 'Trading at its highest price in about a year.',
    'low|lte|min_250_low': 'Trading near its lowest price in about a year.',
  };
  return known['${f.indicatorL}|${f.operator}|${f.indicatorR}'] ?? '';
}

class _QuickRule {
  final String title;
  final ColumnComparisonFilter filter;
  _QuickRule(this.title, String l, String op, String r)
      : filter =
            ColumnComparisonFilter(indicatorL: l, operator: op, indicatorR: r);
}

final List<_QuickRule> _quickRules = [
  _QuickRule('Up from yesterday', 'close', 'gt', 'prev_day_close'),
  _QuickRule('Above 50-day trend', 'close', 'gt', 'ema50'),
  _QuickRule('Long-term uptrend', 'close', 'gt', 'sma200'),
  _QuickRule('Busier than usual', 'vol', 'gt', 'curr_day_sma5_volume'),
  _QuickRule('Buyers in control', 'rsi14', 'gt', '55'),
  _QuickRule('Pulled back hard', 'rsi14', 'lt', '35'),
  _QuickRule('At 1-year high', 'high', 'gte', 'max_250_high'),
];

// ─────────────────────────────────────────────
// SAVED SCANNER + PATTERN MODELS
// ─────────────────────────────────────────────

class SavedScanner {
  final String id;
  final String name;
  final String? description;
  final String? patternKey;
  final List<ColumnComparisonFilter> filters;
  final String searchTerm;
  final DateTime createdAt;

  SavedScanner({
    required this.id,
    required this.name,
    this.description,
    this.patternKey,
    required this.filters,
    required this.searchTerm,
    required this.createdAt,
  });

  factory SavedScanner.fromRealtimeDatabase(
      String id, Map<String, dynamic> map) {
    return SavedScanner(
      id: id,
      name: (map['name'] ?? '').toString(),
      description: map['description']?.toString(),
      patternKey: map['patternKey']?.toString(),
      filters: ((map['filters'] as List?) ?? [])
          .map((f) => ColumnComparisonFilter.fromJson(
              f is Map ? Map<String, dynamic>.from(f) : {}))
          .toList(),
      searchTerm: (map['searchTerm'] ?? '').toString(),
      createdAt: DateTime.tryParse((map['createdAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toRealtimeDatabase() => {
        'name': name,
        'description': description,
        'patternKey': patternKey,
        'filters': filters.map((f) => f.toJson()).toList(),
        'searchTerm': searchTerm,
        'createdAt': createdAt.toIso8601String(),
      };
}

class TechnicalPatternModel {
  final String key;
  final String label;
  final String iconName;
  final String description;
  final List<ColumnComparisonFilter> filters;
  final String category;
  final int sortOrder;

  TechnicalPatternModel({
    required this.key,
    required this.label,
    required this.iconName,
    required this.description,
    required this.filters,
    required this.category,
    required this.sortOrder,
  });

  factory TechnicalPatternModel.fromJson(Map<String, dynamic> j) {
    final raw = (j['filters'] as List? ?? []);
    return TechnicalPatternModel(
      key: (j['key'] ?? '').toString(),
      label: (j['label'] ?? '').toString(),
      iconName: (j['icon_name'] ?? 'auto_graph').toString(),
      description: (j['description'] ?? '').toString(),
      filters: raw
          .whereType<Map>()
          .map((f) =>
              ColumnComparisonFilter.fromJson(Map<String, dynamic>.from(f)))
          .toList(),
      category: (j['category'] ?? 'General').toString(),
      sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  IconData get icon {
    const map = {
      'rocket_launch': Icons.rocket_launch_rounded,
      'trending_up': Icons.trending_up_rounded,
      'bar_chart': Icons.bar_chart_rounded,
      'moving': Icons.moving_rounded,
      'trending_down': Icons.trending_down_rounded,
      'candlestick_chart': Icons.candlestick_chart_rounded,
      'show_chart': Icons.show_chart_rounded,
      'waterfall_chart': Icons.waterfall_chart_rounded,
      'auto_graph': Icons.auto_graph_rounded,
    };
    return map[iconName] ?? Icons.auto_graph_rounded;
  }
}

// ─────────────────────────────────────────────
// STOCK MODEL (only what the UI uses)
// ─────────────────────────────────────────────

double? _d(dynamic v) => v == null ? null : double.tryParse(v.toString());

class GeneratedDataModel {
  final int id;
  final String stckname; // exact value the detail page expects
  final String? sec;
  final double open, close, high, low, vol, pcnt;
  final double? rsi14, ema20, ema50, sma20, sma50, sma200, avgVol5;
  final List<double> performanceSeries;

  GeneratedDataModel({
    required this.id,
    required this.stckname,
    required this.sec,
    required this.open,
    required this.close,
    required this.high,
    required this.low,
    required this.vol,
    required this.pcnt,
    required this.rsi14,
    required this.ema20,
    required this.ema50,
    required this.sma20,
    required this.sma50,
    required this.sma200,
    required this.avgVol5,
    required this.performanceSeries,
  });

  factory GeneratedDataModel.fromJson(Map<String, dynamic> j) {
    final close = _d(j['close']) ?? 0;
    double p(String k) => _d(j[k]) ?? close;
    return GeneratedDataModel(
      id: (j['id'] as num?)?.toInt() ?? 0,
      stckname: (j['stckname'] ?? '').toString(),
      sec: j['sec']?.toString(),
      open: _d(j['open']) ?? 0,
      close: close,
      high: _d(j['high']) ?? 0,
      low: _d(j['low']) ?? 0,
      vol: _d(j['vol']) ?? 0,
      pcnt: _d(j['pcnt']) ?? 0,
      rsi14: _d(j['rsi14']),
      ema20: _d(j['ema20']),
      ema50: _d(j['ema50']),
      sma20: _d(j['sma20']),
      sma50: _d(j['sma50']),
      sma200: _d(j['sma200']),
      avgVol5: _d(j['curr_day_sma5_volume']),
      performanceSeries: [
        p('prev_day7_close'),
        p('prev_day6_close'),
        p('prev_day5_close'),
        p('prev_day4_close'),
        p('prev_day3_close'),
        p('prev_day2_close'),
        p('prev_day_close'),
        close,
      ],
    );
  }

  /// "NSE:RELIANCE-EQ" → "RELIANCE"
  String get symbol => stckname.split(':').last.split('-').first;

  bool get busyToday => avgVol5 != null && avgVol5! > 0 && vol > avgVol5! * 1.5;
}

// ─────────────────────────────────────────────
// SERVICES
// ─────────────────────────────────────────────

class StockScreenerService {
  final _sb = Supabase.instance.client;

  /// Letters, digits, space, & . - only; max 40 chars.
  static String _safeSearch(String s) {
    final cleaned = s.replaceAll(RegExp(r'[^A-Za-z0-9 &.\-]'), '').trim();
    return cleaned.length > 40 ? cleaned.substring(0, 40) : cleaned;
  }

  String _buildQuery({
    required String searchTerm,
    required List<ColumnComparisonFilter> filters,
    int page = 1,
    int pageSize = 10,
    bool countOnly = false,
  }) {
    final conds = <String>[];
    final term = _safeSearch(searchTerm);
    if (term.isNotEmpty) conds.add("stckname ILIKE '%$term%'");

    // Only whitelisted columns / operators / numbers ever reach SQL.
    final parts = filters
        .where((f) => f.isValid)
        .map((f) =>
            '${f.indicatorL} ${opFor(f.operator)!.symbol} ${f.indicatorR.trim()}')
        .toList();
    if (parts.isNotEmpty) conds.add('(${parts.join(' AND ')})');

    var q = countOnly
        ? 'SELECT COUNT(*) FROM generated_values'
        : 'SELECT * FROM generated_values';
    if (conds.isNotEmpty) q += ' WHERE ${conds.join(' AND ')}';
    if (!countOnly) {
      q +=
          ' ORDER BY pcnt DESC LIMIT $pageSize OFFSET ${(page - 1) * pageSize}';
    }
    return q;
  }

  Future<List<GeneratedDataModel>> fetchStocks({
    required String searchTerm,
    required List<ColumnComparisonFilter> filters,
    int page = 1,
    int pageSize = 10,
  }) async {
    final q = _buildQuery(
        searchTerm: searchTerm,
        filters: filters,
        page: page,
        pageSize: pageSize);
    final res = await _sb.rpc('execute_query', params: {'query_text': q});
    return (res as List? ?? [])
        .map((e) =>
            GeneratedDataModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<int> fetchCount({
    required String searchTerm,
    required List<ColumnComparisonFilter> filters,
  }) async {
    final q =
        _buildQuery(searchTerm: searchTerm, filters: filters, countOnly: true);
    final res = await _sb.rpc('execute_count_query', params: {'query_text': q});
    return int.tryParse(res?.toString() ?? '0') ?? 0;
  }

  Future<List<TechnicalPatternModel>> fetchPatterns() async {
    final res = await _sb
        .from('technical_patterns')
        .select()
        .order('sort_order', ascending: true);
    return (res as List)
        .map((e) =>
            TechnicalPatternModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }
}

class SaveError {
  final bool isLimitReached;
  final bool isPremium;
  final String? message;

  const SaveError._({
    required this.isLimitReached,
    required this.isPremium,
    this.message,
  });

  factory SaveError.limitReached({required bool isPremium}) =>
      SaveError._(isLimitReached: true, isPremium: isPremium);

  factory SaveError.other(String msg) =>
      SaveError._(isLimitReached: false, isPremium: false, message: msg);
}

class ScannerFirebaseService {
  final _fb = FirebaseDatabase.instance;
  final _subs = SubscriptionService();
  String? get _userId => FirebaseAuth.instance.currentUser?.uid;

  DatabaseReference get _ref =>
      _fb.ref().child('saved_scanners').child(_userId!);

  Future<SaveError?> saveScanner(SavedScanner scanner) async {
    if (_userId == null) return SaveError.other('Please log in to save');
    try {
      final snapshot = await _ref.get();
      final count = snapshot.exists ? (snapshot.value as Map?)?.length ?? 0 : 0;
      final info = await _subs.fetchSubscriptionInfo();
      if (count >= info.limit) {
        return info.isPremium
            ? SaveError.other(
                'You’ve reached your limit of ${info.limit} saved scanners.')
            : SaveError.limitReached(isPremium: false);
      }
      await _ref.push().set(scanner.toRealtimeDatabase());
      return null;
    } catch (e) {
      return SaveError.other('Couldn’t save: $e');
    }
  }

  Future<List<SavedScanner>> fetchScanners() async {
    if (_userId == null) return [];
    final snapshot = await _ref.orderByKey().get();
    if (!snapshot.exists) return [];
    final out = <SavedScanner>[];
    final data = snapshot.value as Map<dynamic, dynamic>?;
    data?.forEach((key, value) {
      out.add(SavedScanner.fromRealtimeDatabase(
          key.toString(), Map<String, dynamic>.from(value as Map)));
    });
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  Future<String?> updateScanner(
      String id, String name, String? description) async {
    if (_userId == null) return 'Please log in';
    try {
      await _ref.child(id).update({'name': name, 'description': description});
      return null;
    } catch (e) {
      return 'Couldn’t update: $e';
    }
  }

  Future<String?> updateScannerFull(SavedScanner scanner) async {
    if (_userId == null) return 'Please log in';
    try {
      await _ref.child(scanner.id).set(scanner.toRealtimeDatabase());
      return null;
    } catch (e) {
      return 'Couldn’t update: $e';
    }
  }

  Future<void> deleteScanner(String id) async {
    if (_userId == null) return;
    try {
      await _ref.child(id).remove();
    } catch (_) {}
  }
}

// ─────────────────────────────────────────────
// NAME / NOTE DIALOG (used for save + rename)
// ─────────────────────────────────────────────

class ScannerNameDialog extends StatefulWidget {
  final String title;
  final String subtitle;
  final String confirmLabel;
  final String initialName;
  final String initialNote;

  const ScannerNameDialog({
    super.key,
    required this.title,
    this.subtitle = '',
    this.confirmLabel = 'Save',
    this.initialName = '',
    this.initialNote = '',
  });

  @override
  State<ScannerNameDialog> createState() => _ScannerNameDialogState();
}

class _ScannerNameDialogState extends State<ScannerNameDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.initialName);
  late final TextEditingController _note =
      TextEditingController(text: widget.initialNote);
  bool _err = false;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) {
      setState(() => _err = true);
      return;
    }
    Navigator.pop(
        context, {'name': _name.text.trim(), 'desc': _note.text.trim()});
  }

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    return Dialog(
      backgroundColor: c.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: c.text)),
              if (widget.subtitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(widget.subtitle,
                    style: TextStyle(fontSize: 12.5, color: c.sub)),
              ],
              const SizedBox(height: 16),
              SxField(
                ctrl: _name,
                hint: 'Name, e.g. “Strong stocks I watch”',
                errorText: _err ? 'Give it a name first' : null,
                onChanged: (_) {
                  if (_err) setState(() => _err = false);
                },
              ),
              const SizedBox(height: 10),
              SxField(
                  ctrl: _note,
                  hint: 'Note to yourself (optional)',
                  maxLines: 2),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                    child: SxButton(
                        label: 'Cancel',
                        kind: SxBtnKind.secondary,
                        height: 46,
                        onTap: () => Navigator.pop(context))),
                const SizedBox(width: 10),
                Expanded(
                    child: SxButton(
                        label: widget.confirmLabel,
                        height: 46,
                        onTap: _submit)),
              ]),
            ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// SPARKLINE
// ─────────────────────────────────────────────

class _SparkPainter extends CustomPainter {
  final List<double> data;
  final Color color;
  _SparkPainter(this.data, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (data.length < 2) return;
    final lo = data.reduce((a, b) => a < b ? a : b);
    final hi = data.reduce((a, b) => a > b ? a : b);
    final range = hi - lo;
    final path = Path();
    for (var i = 0; i < data.length; i++) {
      final x = i / (data.length - 1) * size.width;
      final y = range == 0
          ? size.height / 2
          : size.height -
              ((data[i] - lo) / range) * (size.height * 0.86) -
              size.height * 0.07;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(covariant _SparkPainter o) =>
      o.data != data || o.color != color;
}

// ─────────────────────────────────────────────
// PICKER SHEETS
// ─────────────────────────────────────────────

Widget _sheetHandle(Sx c) => Center(
    child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
            color: c.border, borderRadius: BorderRadius.circular(2))));

class _ValueSheet extends StatefulWidget {
  final String title;
  final String subtitle;
  final String? current;
  final bool allowNumber;
  final ValueChanged<String> onSelect;

  const _ValueSheet({
    required this.title,
    required this.subtitle,
    required this.current,
    required this.allowNumber,
    required this.onSelect,
  });

  @override
  State<_ValueSheet> createState() => _ValueSheetState();
}

class _ValueSheetState extends State<_ValueSheet> {
  String _q = '';
  String? _numErr;
  final _search = TextEditingController();
  final _num = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    _num.dispose();
    super.dispose();
  }

  void _pick(String v) {
    Navigator.pop(context);
    widget.onSelect(v);
  }

  void _useNumber() {
    final t = _num.text.trim();
    if (!_isNum(t)) {
      setState(() => _numErr = 'Enter a number, e.g. 35');
      return;
    }
    _pick(t);
  }

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    final q = _q.toLowerCase();
    final groups = <String, List<String>>{};
    for (final e in kColumnGroups.entries) {
      final items = e.value.where((k) {
        if (q.isEmpty) return true;
        return labelOf(k).toLowerCase().contains(q) ||
            hintOf(k).toLowerCase().contains(q) ||
            k.toLowerCase().contains(q);
      }).toList();
      if (items.isNotEmpty) groups[e.key] = items;
    }

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        initialChildSize: 0.8,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scroll) => Container(
          decoration: BoxDecoration(
              color: c.surface,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24))),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sheetHandle(c),
                    const SizedBox(height: 14),
                    Text(widget.title,
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: c.text)),
                    const SizedBox(height: 3),
                    Text(widget.subtitle,
                        style: TextStyle(fontSize: 12.5, color: c.sub)),
                    const SizedBox(height: 12),
                    SxField(
                      ctrl: _search,
                      hint: 'Search — try “average”, “volume”, “high”',
                      onChanged: (v) => setState(() => _q = v),
                    ),
                    if (widget.allowNumber) ...[
                      const SizedBox(height: 10),
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                                child: SxField(
                              ctrl: _num,
                              hint: 'Or compare with a number, e.g. 35',
                              keyboard: const TextInputType.numberWithOptions(
                                  decimal: true, signed: true),
                              errorText: _numErr,
                              onChanged: (_) {
                                if (_numErr != null) {
                                  setState(() => _numErr = null);
                                }
                              },
                            )),
                            const SizedBox(width: 8),
                            SizedBox(
                                width: 84,
                                child: SxButton(
                                    label: 'Use',
                                    height: 46,
                                    onTap: _useNumber)),
                          ]),
                    ],
                  ]),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: groups.isEmpty
                  ? Center(
                      child: Text('Nothing matches “$_q”',
                          style: TextStyle(color: c.sub, fontSize: 13)))
                  : ListView(
                      controller: scroll,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                      children: [
                        for (final g in groups.entries) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                            child: Text(g.key.toUpperCase(),
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.1,
                                    color: c.sub)),
                          ),
                          for (final k in g.value) _valueTile(c, k),
                        ],
                      ],
                    ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _valueTile(Sx c, String k) {
    final sel = widget.current == k;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: SxCard(
        radius: 12,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        color: sel ? c.accent.withOpacity(0.10) : c.surface2,
        borderColor: sel ? c.accent : c.border,
        onTap: () => _pick(k),
        child: Row(children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(labelOf(k),
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: sel ? c.accent : c.text)),
              if (hintOf(k).isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(hintOf(k),
                    style:
                        TextStyle(fontSize: 11.5, height: 1.3, color: c.sub)),
              ],
            ]),
          ),
          if (sel) Icon(Icons.check_rounded, color: c.accent, size: 20),
        ]),
      ),
    );
  }
}

class _OperatorSheet extends StatelessWidget {
  final String? current;
  final ValueChanged<String> onSelect;
  const _OperatorSheet({required this.current, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    return Container(
      decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
      padding: EdgeInsets.fromLTRB(
          20, 12, 20, 24 + MediaQuery.of(context).padding.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _sheetHandle(c),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: Text('How should they compare?',
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, color: c.text)),
        ),
        const SizedBox(height: 12),
        for (final op in kOps)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SxCard(
              radius: 12,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              color:
                  current == op.key ? c.accent.withOpacity(0.10) : c.surface2,
              borderColor: current == op.key ? c.accent : c.border,
              onTap: () {
                Navigator.pop(context);
                onSelect(op.key);
              },
              child: Row(children: [
                SizedBox(
                    width: 36,
                    child: Text(op.symbol,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: current == op.key ? c.accent : c.text))),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(op.phrase,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: c.text)),
                        Text(op.example,
                            style: TextStyle(fontSize: 11.5, color: c.sub)),
                      ]),
                ),
                if (current == op.key)
                  Icon(Icons.check_rounded, color: c.accent, size: 20),
              ]),
            ),
          ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────
// RULE CARD — reads like a sentence
// ─────────────────────────────────────────────

class _Slot extends StatelessWidget {
  final String? value;
  final String placeholder;
  final VoidCallback onTap;
  const _Slot(
      {required this.value, required this.placeholder, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    final filled = value != null && value!.isNotEmpty;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: filled ? c.surface : c.accent.withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: filled ? c.border : c.accent.withOpacity(0.6)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: Text(filled ? value! : placeholder,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: filled ? c.text : c.accent)),
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded,
                size: 16, color: filled ? c.sub : c.accent),
          ]),
        ),
      ),
    );
  }
}

class _RuleCard extends StatelessWidget {
  final ColumnComparisonFilter filter;
  final int index;
  final VoidCallback onPickLeft;
  final VoidCallback onPickOp;
  final VoidCallback onPickRight;
  final VoidCallback onRemove;

  const _RuleCard({
    super.key,
    required this.filter,
    required this.index,
    required this.onPickLeft,
    required this.onPickOp,
    required this.onPickRight,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    final f = filter;
    final why = f.plainEnglish;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SxCard(
        color: c.surface2,
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('RULE ${index + 1}',
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                    color: c.sub)),
            const Spacer(),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Remove rule',
              onPressed: onRemove,
              icon: Icon(Icons.close_rounded, size: 18, color: c.sub),
            ),
          ]),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Slot(
                value: f.indicatorL.isEmpty ? null : labelOf(f.indicatorL),
                placeholder: 'Pick a value',
                onTap: onPickLeft),
            _Slot(
                value: f.operator.isEmpty
                    ? null
                    : (opFor(f.operator)?.phrase ?? f.operator),
                placeholder: 'How to compare',
                onTap: onPickOp),
            _Slot(
                value: f.indicatorR.isEmpty ? null : labelOf(f.indicatorR),
                placeholder: 'Pick a value or number',
                onTap: onPickRight),
          ]),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              f.isComplete
                  ? (why.isNotEmpty
                      ? why
                      : 'Stocks must satisfy: ${f.sentence}.')
                  : 'Tap each box to fill in the rule.',
              style: TextStyle(fontSize: 12, height: 1.4, color: c.sub),
            ),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// READY-MADE SCANNER CARD (horizontal strip)
// ─────────────────────────────────────────────

class _IdeaCard extends StatelessWidget {
  final TechnicalPatternModel pattern;
  final bool active;
  final VoidCallback onTap;
  const _IdeaCard(
      {required this.pattern, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    final n = pattern.filters.length;
    return SizedBox(
      width: 206,
      child: SxCard(
        radius: 16,
        padding: const EdgeInsets.all(14),
        color: active ? c.accent.withOpacity(0.08) : c.surface,
        borderColor: active ? c.accent : c.border,
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                  color: c.accent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10)),
              child: Icon(pattern.icon, size: 18, color: c.accent),
            ),
            const Spacer(),
            if (active)
              Icon(Icons.check_circle_rounded, size: 20, color: c.accent),
          ]),
          const SizedBox(height: 10),
          Text(pattern.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  color: c.text)),
          const SizedBox(height: 4),
          Expanded(
            child: Text(pattern.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, height: 1.35, color: c.sub)),
          ),
          Text(
              active
                  ? 'Running now'
                  : '$n rule${n == 1 ? '' : 's'} · tap to run',
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: c.accent)),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// RESULT CARD
// ─────────────────────────────────────────────

class _Tag {
  final String text;
  final Color color;
  const _Tag(this.text, this.color);
}

class _StockTile extends StatelessWidget {
  final GeneratedDataModel stock;
  final VoidCallback onOpen;
  const _StockTile({required this.stock, required this.onOpen});

  List<_Tag> _tags(Sx c) {
    final out = <_Tag>[];
    final r = stock.rsi14;
    if (r != null) {
      final v = r.toStringAsFixed(0);
      if (r > 70) {
        out.add(_Tag('RSI $v · ran up fast', c.caution));
      } else if (r < 30) {
        out.add(_Tag('RSI $v · sold hard', c.caution));
      } else if (r >= 50) {
        out.add(_Tag('RSI $v · buyers ahead', c.gain));
      } else {
        out.add(_Tag('RSI $v · sellers ahead', c.loss));
      }
    }
    final e = stock.ema50;
    if (e != null) {
      out.add(stock.close > e
          ? _Tag('Above 50-day trend', c.gain)
          : _Tag('Below 50-day trend', c.loss));
    }
    if (stock.busyToday) out.add(_Tag('Unusually busy today', c.accent));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    final up = stock.pcnt >= 0;
    final tone = up ? c.gain : c.loss;
    final initials =
        stock.symbol.length >= 2 ? stock.symbol.substring(0, 2) : stock.symbol;
    return SxCard(
      padding: EdgeInsets.zero,
      onTap: onOpen,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: c.surface2,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.border)),
                child: Text(initials,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: c.text)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(stock.symbol,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: c.text)),
                      if (stock.sec != null && stock.sec!.isNotEmpty)
                        Text(stock.sec!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: c.sub)),
                    ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(_rs(stock.close),
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: c.text)),
                const SizedBox(height: 3),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      up
                          ? Icons.arrow_drop_up_rounded
                          : Icons.arrow_drop_down_rounded,
                      size: 20,
                      color: tone),
                  Text('${stock.pcnt.abs().toStringAsFixed(2)}% today',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: tone)),
                ]),
              ]),
            ]),
            const SizedBox(height: 10),
            SizedBox(
              height: 34,
              width: double.infinity,
              child: CustomPaint(
                  painter: _SparkPainter(stock.performanceSeries, tone)),
            ),
            const SizedBox(height: 4),
            Text(
                'Last 8 days · Today ${_rs(stock.low)} – ${_rs(stock.high)} · Volume ${formatVolume(stock.vol)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: c.sub)),
            if (_tags(c).isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in _tags(c))
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                        color: t.color.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(20)),
                    child: Text(t.text,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: t.color)),
                  ),
              ]),
            ],
          ]),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration:
              BoxDecoration(border: Border(top: BorderSide(color: c.border))),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('View full details',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: c.accent)),
            const SizedBox(width: 4),
            Icon(Icons.arrow_forward_rounded, size: 14, color: c.accent),
          ]),
        ),
      ]),
    );
  }
}

class _Skeleton extends StatefulWidget {
  const _Skeleton();
  @override
  State<_Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<_Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1000))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    Widget bar(double w, double h) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
            color: c.surface2, borderRadius: BorderRadius.circular(6)));
    return FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(_a),
      child: SxCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                width: 40,
                height: 40,
                decoration:
                    BoxDecoration(color: c.surface2, shape: BoxShape.circle)),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              bar(110, 14),
              const SizedBox(height: 6),
              bar(70, 10),
            ]),
            const Spacer(),
            bar(70, 16),
          ]),
          const SizedBox(height: 16),
          bar(double.infinity, 30),
          const SizedBox(height: 12),
          Row(children: [bar(90, 22), const SizedBox(width: 6), bar(110, 22)]),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// ALL READY-MADE SCANNERS (full page)
// returns the chosen TechnicalPatternModel via Navigator.pop
// ─────────────────────────────────────────────

class AllScannersPage extends StatefulWidget {
  final List<TechnicalPatternModel> patterns;
  final String? activeKey;
  const AllScannersPage(
      {super.key, required this.patterns, required this.activeKey});

  @override
  State<AllScannersPage> createState() => _AllScannersPageState();
}

class _AllScannersPageState extends State<AllScannersPage> {
  String _cat = 'All';
  String _q = '';
  final _ctrl = TextEditingController();
  final _open = <String>{};

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<String> get _cats => [
        'All',
        ...{...widget.patterns.map((p) => p.category)}
      ];

  List<TechnicalPatternModel> get _list {
    final q = _q.toLowerCase();
    return widget.patterns.where((p) {
      final okCat = _cat == 'All' || p.category == _cat;
      final okQ = q.isEmpty ||
          p.label.toLowerCase().contains(q) ||
          p.description.toLowerCase().contains(q);
      return okCat && okQ;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    final list = _list;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: c.text),
        title: Text('Ready-made scanners',
            style: TextStyle(
                fontSize: 17, fontWeight: FontWeight.w800, color: c.text)),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: SxField(
              ctrl: _ctrl,
              hint: 'Search — e.g. “breakout”, “dip”',
              onChanged: (v) => setState(() => _q = v)),
        ),
        SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            itemCount: _cats.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final cat = _cats[i];
              final sel = cat == _cat;
              return GestureDetector(
                onTap: () => setState(() => _cat = cat),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: sel ? c.text : Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: sel ? c.text : c.border)),
                  child: Text(cat,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: sel ? c.bg : c.text)),
                ),
              );
            },
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const SxEmpty(
                  icon: Icons.search_off_rounded,
                  title: 'No scanners found',
                  subtitle: 'Try a different word or category.')
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final p = list[i];
                    final active = widget.activeKey == p.key;
                    final open = _open.contains(p.key);
                    return SxCard(
                      padding: EdgeInsets.zero,
                      borderColor: active ? c.accent : c.border,
                      child: Column(children: [
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                      color: c.accent.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(12)),
                                  child:
                                      Icon(p.icon, size: 20, color: c.accent),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(p.label,
                                            style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                                color: c.text)),
                                        const SizedBox(height: 3),
                                        Text(p.description,
                                            style: TextStyle(
                                                fontSize: 12.5,
                                                height: 1.4,
                                                color: c.sub)),
                                      ]),
                                ),
                              ]),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                          child: Row(children: [
                            InkWell(
                              onTap: () => setState(() {
                                open ? _open.remove(p.key) : _open.add(p.key);
                              }),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: Row(children: [
                                  Text(
                                      open
                                          ? 'Hide rules'
                                          : 'What it looks for (${p.filters.length})',
                                      style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: c.sub)),
                                  Icon(
                                      open
                                          ? Icons.expand_less_rounded
                                          : Icons.expand_more_rounded,
                                      size: 18,
                                      color: c.sub),
                                ]),
                              ),
                            ),
                            const Spacer(),
                            SxButton(
                                label: active ? 'Using' : 'Use',
                                height: 38,
                                fill: false,
                                onTap: () => Navigator.pop(context, p)),
                          ]),
                        ),
                        if (open)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                            child: Column(children: [
                              for (final f in p.filters)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                      color: c.surface2,
                                      borderRadius: BorderRadius.circular(10)),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(f.sentence,
                                            style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                                color: c.text)),
                                        if (f.plainEnglish.isNotEmpty)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 2),
                                            child: Text(f.plainEnglish,
                                                style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: c.sub)),
                                          ),
                                      ]),
                                ),
                            ]),
                          ),
                      ]),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────
// FIRST-OPEN SHEET
//  • picking a scanner / "build my own" → marks seen
//  • "Show me later" or swipe-away → shows again next visit
// ─────────────────────────────────────────────

const _kOnboardingKey = 'screener_pro_onboarding_shown_v3';

class _OnboardingSheet extends StatelessWidget {
  final List<TechnicalPatternModel> patterns;
  final ValueChanged<TechnicalPatternModel> onPick;
  final VoidCallback onBuildOwn;
  final VoidCallback onLater;

  const _OnboardingSheet({
    required this.patterns,
    required this.onPick,
    required this.onBuildOwn,
    required this.onLater,
  });

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    final preview = patterns.take(5).toList();
    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scroll) => Container(
        decoration: BoxDecoration(
            color: c.bg,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(26))),
        child: ListView(
          controller: scroll,
          padding: EdgeInsets.fromLTRB(
              20, 12, 20, 20 + MediaQuery.of(context).padding.bottom),
          children: [
            _sheetHandle(c),
            const SizedBox(height: 22),
            Text('Let’s find you some stocks',
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    letterSpacing: -0.5,
                    color: c.text)),
            const SizedBox(height: 8),
            Text(
                'A scanner is just a checklist. Stocks that pass every item on it show up in your results.\n\nNot sure where to begin? Try one of these — you can change anything afterwards.',
                style: TextStyle(fontSize: 14, height: 1.5, color: c.sub)),
            const SizedBox(height: 20),
            for (final p in preview)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SxCard(
                  onTap: () => onPick(p),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                                color: c.accent.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(11)),
                            child: Icon(p.icon, size: 20, color: c.accent),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Text(p.label,
                                  style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: c.text))),
                          Text('Try',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: c.accent)),
                          Icon(Icons.chevron_right_rounded,
                              size: 20, color: c.accent),
                        ]),
                        const SizedBox(height: 8),
                        Text(p.description,
                            style: TextStyle(
                                fontSize: 12.5, height: 1.4, color: c.sub)),
                        if (p.filters.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          for (final f in p.filters.take(2))
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Icon(Icons.check_rounded,
                                          size: 14, color: c.gain),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                        child: Text(f.sentence,
                                            style: TextStyle(
                                                fontSize: 12, color: c.text))),
                                  ]),
                            ),
                        ],
                      ]),
                ),
              ),
            const SizedBox(height: 6),
            SxButton(
                label: 'I’ll build my own',
                icon: Icons.tune_rounded,
                kind: SxBtnKind.secondary,
                onTap: onBuildOwn),
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                onPressed: onLater,
                child: Text('Show me later',
                    style: TextStyle(color: c.sub, fontSize: 13.5)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// SECTION HEADER
// ─────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String step;
  final String title;
  final String subtitle;
  final Widget? trailing;
  const _SectionHeader(
      {required this.step,
      required this.title,
      required this.subtitle,
      this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.text, shape: BoxShape.circle),
        child: Text(step,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w800, color: c.bg)),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(fontSize: 12.5, color: c.sub)),
        ]),
      ),
      if (trailing != null) trailing!,
    ]);
  }
}

enum _LoadState { idle, loading, error, loaded }

// ═══════════════════════════════════════════════════════════════
// MAIN SCREEN
// ═══════════════════════════════════════════════════════════════

class StockScreenerPagePro extends StatefulWidget {
  const StockScreenerPagePro({super.key});

  @override
  State<StockScreenerPagePro> createState() => _StockScreenerPageProState();
}

class _StockScreenerPageProState extends State<StockScreenerPagePro> {
  final _service = StockScreenerService();
  final _fb = ScannerFirebaseService();
  final _subs = SubscriptionService();
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _resultsKey = GlobalKey();

  List<ColumnComparisonFilter> _filters = [];
  List<GeneratedDataModel> _stocks = [];
  List<TechnicalPatternModel> _patterns = [];
  _LoadState _patternsState = _LoadState.loading;
  late final Future<void> _patternsFuture;

  String _searchTerm = '';
  String? _activePatternKey;
  String? _loadedName;
  String? _loadedId;
  String? _loadedDesc;
  DateTime? _loadedCreatedAt;

  bool _loading = false;
  bool _applied = false; // a run has completed at least once
  bool _stale = false; // rules changed since last run
  bool _isSaved = false;
  int _page = 1;
  int _total = 0;
  static const _pageSize = 10;

  SubscriptionInfo _subInfo = SubscriptionInfo.free;
  int _savedCount = 0;

  bool get _hasInput =>
      _searchTerm.trim().isNotEmpty || _filters.any((f) => f.isValid);
  int get _readyRules => _filters.where((f) => f.isValid).length;

  @override
  void initState() {
    super.initState();
    _patternsFuture = _loadPatterns();
    _refreshUsage();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final args = Get.arguments;
      if (args is SavedScanner) {
        _loadScanner(args);
      } else if (args is Map) {
        final map = Map<String, dynamic>.from(args);
        _loadScanner(SavedScanner.fromRealtimeDatabase(
            map['id']?.toString() ?? '', map));
      } else {
        _maybeShowOnboarding();
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ── data ────────────────────────────────────

  Future<void> _loadPatterns({bool retry = false}) async {
    if (retry) setState(() => _patternsState = _LoadState.loading);
    try {
      final p = await _service.fetchPatterns();
      if (!mounted) return;
      setState(() {
        _patterns = p;
        _patternsState = _LoadState.loaded;
      });
    } catch (_) {
      if (mounted) setState(() => _patternsState = _LoadState.error);
    }
  }

  Future<void> _refreshUsage() async {
    try {
      final r = await Future.wait([
        _subs.fetchSubscriptionInfo(),
        _fb.fetchScanners(),
      ]);
      if (!mounted) return;
      setState(() {
        _subInfo = r[0] as SubscriptionInfo;
        _savedCount = (r[1] as List).length;
      });
    } catch (_) {}
  }

  Future<void> _maybeShowOnboarding() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_kOnboardingKey) ?? false) return;
      try {
        await _patternsFuture.timeout(const Duration(seconds: 4));
      } catch (_) {}
      if (!mounted || _patterns.isEmpty) return;

      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (sheetCtx) => _OnboardingSheet(
          patterns: _patterns,
          onPick: (p) async {
            Navigator.pop(sheetCtx);
            await prefs.setBool(_kOnboardingKey, true);
            _applyPattern(p);
          },
          onBuildOwn: () async {
            Navigator.pop(sheetCtx);
            await prefs.setBool(_kOnboardingKey, true);
            if (!mounted) return;
            setState(() {
              if (_filters.isEmpty) _filters.add(ColumnComparisonFilter());
            });
          },
          onLater: () => Navigator.pop(sheetCtx), // not marked → shows again
        ),
      );
    } catch (_) {}
  }

  // ── actions ─────────────────────────────────

  void _markEdited() {
    _isSaved = false;
    if (_applied) _stale = true;
  }

  Future<void> _run() async {
    if (!_hasInput || _loading) return;
    HapticFeedback.lightImpact();
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _page = 1;
      _stale = false;
    });
    try {
      final r = await Future.wait([
        _service.fetchStocks(
            searchTerm: _searchTerm,
            filters: _filters,
            page: 1,
            pageSize: _pageSize),
        _service.fetchCount(searchTerm: _searchTerm, filters: _filters),
      ]);
      if (!mounted) return;
      setState(() {
        _stocks = r[0] as List<GeneratedDataModel>;
        _total = r[1] as int;
        _applied = true;
      });
      _scrollToResults();
    } catch (_) {
      sxSnack(context, 'Couldn’t fetch stocks — please try again', ok: false);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _goToPage(int p) async {
    setState(() {
      _page = p;
      _loading = true;
    });
    try {
      final s = await _service.fetchStocks(
          searchTerm: _searchTerm,
          filters: _filters,
          page: p,
          pageSize: _pageSize);
      if (!mounted) return;
      setState(() => _stocks = s);
      _scrollToResults();
    } catch (_) {
      sxSnack(context, 'Couldn’t load that page', ok: false);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _scrollToResults() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _resultsKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
            alignment: 0.0);
      }
    });
  }

  void _applyPattern(TechnicalPatternModel p) {
    HapticFeedback.selectionClick();
    setState(() {
      _activePatternKey = p.key;
      _filters = p.filters
          .map((f) => ColumnComparisonFilter.fromJson(f.toJson()))
          .toList();
      _loadedId = null;
      _loadedName = null;
      _loadedDesc = null;
      _loadedCreatedAt = null;
      _isSaved = false;
    });
    _run();
  }

  void _clearAll() {
    FocusScope.of(context).unfocus();
    setState(() {
      _filters = [];
      _searchTerm = '';
      _searchCtrl.clear();
      _activePatternKey = null;
      _loadedName = null;
      _loadedId = null;
      _loadedDesc = null;
      _loadedCreatedAt = null;
      _stocks = [];
      _total = 0;
      _applied = false;
      _stale = false;
      _page = 1;
      _isSaved = false;
    });
  }

  void _loadScanner(SavedScanner s) {
    setState(() {
      _searchTerm = s.searchTerm;
      _searchCtrl.text = s.searchTerm;
      _filters = s.filters
          .map((f) => ColumnComparisonFilter.fromJson(f.toJson()))
          .toList();
      _activePatternKey = s.patternKey;
      _loadedName = s.name;
      _loadedId = s.id;
      _loadedDesc = s.description;
      _loadedCreatedAt = s.createdAt;
      _isSaved = true;
    });
    _run();
  }

  void _addQuickRule(ColumnComparisonFilter f) {
    HapticFeedback.selectionClick();
    if (_filters.any((x) => x.sameAs(f))) {
      sxSnack(context, 'That rule is already added', ok: false);
      return;
    }
    setState(() {
      _filters.removeWhere((x) => x.isEmpty);
      _filters.add(ColumnComparisonFilter.fromJson(f.toJson()));
      _markEdited();
    });
  }

  void _addBlankRule() {
    if (_filters.any((x) => !x.isComplete)) {
      sxSnack(context, 'Finish the open rule first', ok: false);
      return;
    }
    setState(() {
      _filters.add(ColumnComparisonFilter());
      _markEdited();
    });
  }

  void _pickValue(int i, bool left) {
    final f = _filters[i];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ValueSheet(
        title: left ? 'What do you want to check?' : 'Compare it with…',
        subtitle: left
            ? 'Choose a number that exists for every stock'
            : 'Another value, or type your own number',
        current: left ? f.indicatorL : f.indicatorR,
        allowNumber: !left,
        onSelect: (v) => setState(() {
          _filters[i] = ColumnComparisonFilter(
            indicatorL: left ? v : f.indicatorL,
            operator: f.operator,
            indicatorR: left ? f.indicatorR : v,
          );
          _markEdited();
        }),
      ),
    );
  }

  void _pickOp(int i) {
    final f = _filters[i];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _OperatorSheet(
        current: f.operator,
        onSelect: (v) => setState(() {
          _filters[i] = ColumnComparisonFilter(
              indicatorL: f.indicatorL, operator: v, indicatorR: f.indicatorR);
          _markEdited();
        }),
      ),
    );
  }

  Future<void> _openAll() async {
    final picked = await Navigator.push<TechnicalPatternModel>(
      context,
      MaterialPageRoute(
          builder: (_) => AllScannersPage(
              patterns: _patterns, activeKey: _activePatternKey)),
    );
    if (picked != null) _applyPattern(picked);
  }

  Future<void> _openSaved() async {
    final picked = await Navigator.push<SavedScanner>(
      context,
      MaterialPageRoute(
          builder: (_) => const SavedScannersPage(pickMode: true)),
    );
    _refreshUsage();
    if (picked != null) _loadScanner(picked);
  }

  /// FIX: open the detail page directly with the exact stock name it expects,
  /// instead of building a '/stocks/<NSE:XYZ-EQ>' route string.
  void _openStock(GeneratedDataModel s) {
    HapticFeedback.selectionClick();
    Get.to(() => StockDetailPage(stockname: s.stckname),
        preventDuplicates: false);
  }

  Future<void> _save() async {
    if (!_hasInput) {
      sxSnack(context, 'Add a rule or a name to search first', ok: false);
      return;
    }
    final clean = _filters.where((f) => f.isComplete).map((f) => f).toList();

    // update existing
    if (_loadedId != null && _loadedName != null) {
      final err = await _fb.updateScannerFull(SavedScanner(
        id: _loadedId!,
        name: _loadedName!,
        description: _loadedDesc,
        patternKey: _activePatternKey,
        filters: clean,
        searchTerm: _searchTerm,
        createdAt: _loadedCreatedAt ?? DateTime.now(),
      ));
      if (!mounted) return;
      if (err != null) {
        sxSnack(context, err, ok: false);
      } else {
        setState(() => _isSaved = true);
        sxSnack(context, 'Scanner updated');
      }
      return;
    }

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const ScannerNameDialog(
        title: 'Save this scanner',
        subtitle: 'Give it a name so you can run it again anytime.',
      ),
    );
    if (result == null || !mounted) return;
    final err = await _fb.saveScanner(SavedScanner(
      id: '',
      name: result['name']!,
      description: (result['desc'] ?? '').isEmpty ? null : result['desc'],
      patternKey: _activePatternKey,
      filters: clean,
      searchTerm: _searchTerm,
      createdAt: DateTime.now(),
    ));
    if (!mounted) return;
    if (err != null) {
      if (err.isLimitReached) {
        showDialog(context: context, builder: (_) => const PremiumDialogCust());
      } else {
        sxSnack(context, err.message ?? 'Couldn’t save', ok: false);
      }
    } else {
      setState(() => _isSaved = true);
      _refreshUsage();
      sxSnack(context, 'Saved — find it under “Saved”');
    }
  }

  // ── build ───────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final c = Sx.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: c.bg,
        bottomNavigationBar: _actionBar(c),
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: CustomScrollView(
            controller: _scrollCtrl,
            slivers: [
              _appBar(c),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_loadedName != null) ...[
                          _loadedBanner(c),
                          const SizedBox(height: 16),
                        ] else if (!_applied && _filters.isEmpty) ...[
                          Text(
                              'Find stocks that match what you’re looking for. Start from a ready-made idea, or write your own rules.',
                              style: TextStyle(
                                  fontSize: 13.5, height: 1.45, color: c.sub)),
                          const SizedBox(height: 18),
                        ],
                        _ideasSection(c),
                        const SizedBox(height: 26),
                        _rulesSection(c),
                        const SizedBox(height: 26),
                        if (_applied || _loading) _resultsHeader(c),
                      ]),
                ),
              ),
              _resultsList(c),
              if (_applied && _total > _pageSize)
                SliverToBoxAdapter(child: _pager(c)),
              const SliverToBoxAdapter(child: SizedBox(height: 40)),
            ],
          ),
        ),
      ),
    );
  }

  SliverAppBar _appBar(Sx c) {
    return SliverAppBar(
      pinned: true,
      backgroundColor: c.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      iconTheme: IconThemeData(color: c.text),
      titleSpacing: 0,
      title: Text('Stock Screener',
          style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: c.text)),
      actions: [
        if (_filters.isNotEmpty || _applied || _searchTerm.isNotEmpty)
          TextButton(
              onPressed: _clearAll,
              child: Text('Reset',
                  style: TextStyle(
                      color: c.sub,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700))),
        Padding(
          padding: const EdgeInsets.only(right: 12, left: 2),
          child: SxButton(
            label: _savedCount > 0 ? 'Saved · $_savedCount' : 'Saved',
            icon: Icons.bookmark_border_rounded,
            kind: SxBtnKind.secondary,
            height: 38,
            fill: false,
            onTap: _openSaved,
          ),
        ),
      ],
    );
  }

  Widget _loadedBanner(Sx c) {
    return SxCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      color: c.accent.withOpacity(0.08),
      borderColor: c.accent.withOpacity(0.35),
      radius: 14,
      child: Row(children: [
        Icon(Icons.bookmark_rounded, size: 18, color: c.accent),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(TextSpan(children: [
            TextSpan(
                text: 'Saved scanner: ',
                style: TextStyle(fontSize: 13, color: c.sub)),
            TextSpan(
                text: _loadedName,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w800, color: c.text)),
          ])),
        ),
        GestureDetector(
          onTap: _clearAll,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(Icons.close_rounded, size: 18, color: c.sub),
          ),
        ),
      ]),
    );
  }

  // Section 1 ─ ready-made ideas
  Widget _ideasSection(Sx c) {
    Widget body;
    if (_patternsState == _LoadState.loading) {
      body = SizedBox(
        height: 176,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: 3,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, __) => Container(
              width: 206,
              decoration: BoxDecoration(
                  color: c.surface2, borderRadius: BorderRadius.circular(16))),
        ),
      );
    } else if (_patternsState == _LoadState.error) {
      body = SxCard(
        child: Row(children: [
          Expanded(
              child: Text('Couldn’t load the ready-made list.',
                  style: TextStyle(fontSize: 13, color: c.sub))),
          TextButton(
              onPressed: () => _loadPatterns(retry: true),
              child: Text('Retry',
                  style:
                      TextStyle(color: c.accent, fontWeight: FontWeight.w800))),
        ]),
      );
    } else if (_patterns.isEmpty) {
      body = Text('No ready-made scanners right now — build your own below.',
          style: TextStyle(fontSize: 13, color: c.sub));
    } else {
      body = SizedBox(
        height: 176,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _patterns.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => _IdeaCard(
            pattern: _patterns[i],
            active: _activePatternKey == _patterns[i].key,
            onTap: () => _applyPattern(_patterns[i]),
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _SectionHeader(
        step: '1',
        title: 'Start from an idea',
        subtitle: 'Tap one to run it instantly. You can tweak it after.',
        trailing: _patterns.isEmpty
            ? null
            : TextButton(
                onPressed: _openAll,
                child: Text('See all',
                    style: TextStyle(
                        color: c.accent,
                        fontSize: 13,
                        fontWeight: FontWeight.w800))),
      ),
      const SizedBox(height: 12),
      body,
    ]);
  }

  // Section 2 ─ rules
  Widget _rulesSection(Sx c) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _SectionHeader(
        step: '2',
        title: 'Your rules',
        subtitle: 'A stock must pass every rule to appear.',
        trailing: _readyRules > 0
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                    color: c.accent.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20)),
                child: Text('$_readyRules ready',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: c.accent)),
              )
            : null,
      ),
      const SizedBox(height: 12),
      if (_filters.isEmpty)
        SxCard(
          color: c.surface2,
          child: Column(children: [
            Text('No rules yet',
                style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: c.text)),
            const SizedBox(height: 4),
            Text('Add a quick rule below, or write your own.',
                style: TextStyle(fontSize: 12.5, color: c.sub)),
          ]),
        )
      else
        for (var i = 0; i < _filters.length; i++)
          _RuleCard(
            key: ObjectKey(_filters[i]),
            filter: _filters[i],
            index: i,
            onPickLeft: () => _pickValue(i, true),
            onPickOp: () => _pickOp(i),
            onPickRight: () => _pickValue(i, false),
            onRemove: () => setState(() {
              _filters.removeAt(i);
              _markEdited();
            }),
          ),
      const SizedBox(height: 10),
      Text('QUICK ADD',
          style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: c.sub)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final q in _quickRules)
          GestureDetector(
            onTap: () => _addQuickRule(q.filter),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: c.border)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.add_rounded, size: 15, color: c.accent),
                const SizedBox(width: 4),
                Text(q.title,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: c.text)),
              ]),
            ),
          ),
      ]),
      const SizedBox(height: 14),
      SxButton(
          label: 'Write my own rule',
          icon: Icons.edit_outlined,
          kind: SxBtnKind.secondary,
          height: 46,
          onTap: _addBlankRule),
      const SizedBox(height: 18),
      Text('COMPANY NAME (OPTIONAL)',
          style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: c.sub)),
      const SizedBox(height: 8),
      SxField(
        ctrl: _searchCtrl,
        hint: 'Only show names containing… e.g. “bank”',
        onChanged: (v) => setState(() {
          _searchTerm = v;
          _loadedName = null;
          _loadedId = null;
          _markEdited();
        }),
      ),
    ]);
  }

  Widget _resultsHeader(Sx c) {
    return Column(
        key: _resultsKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            step: '3',
            title: _loading
                ? 'Searching…'
                : _total == 0
                    ? 'No matches'
                    : '$_total stock${_total == 1 ? '' : 's'} found',
            subtitle: 'Biggest gainers today first',
          ),
          if (_stale && !_loading) ...[
            const SizedBox(height: 10),
            SxCard(
              radius: 12,
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              color: c.caution.withOpacity(0.10),
              borderColor: c.caution.withOpacity(0.4),
              child: Row(children: [
                Expanded(
                    child: Text('Your rules changed since this list was made.',
                        style: TextStyle(fontSize: 12.5, color: c.text))),
                TextButton(
                    onPressed: _run,
                    child: Text('Refresh',
                        style: TextStyle(
                            color: c.accent, fontWeight: FontWeight.w800))),
              ]),
            ),
          ],
          const SizedBox(height: 12),
        ]);
  }

  Widget _resultsList(Sx c) {
    if (_loading) {
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, __) => const Padding(
                padding: EdgeInsets.only(bottom: 12), child: _Skeleton()),
            childCount: 4,
          ),
        ),
      );
    }
    if (_stocks.isNotEmpty) {
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, i) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _StockTile(
                  stock: _stocks[i], onOpen: () => _openStock(_stocks[i])),
            ),
            childCount: _stocks.length,
          ),
        ),
      );
    }
    if (_applied) {
      return SliverToBoxAdapter(
        child: SxEmpty(
          icon: Icons.inbox_outlined,
          title: 'No stocks pass all your rules',
          subtitle:
              'Every rule has to be true at the same time, so more rules means fewer matches. Try removing one, or loosen a number (RSI below 40 instead of 35).',
          action: _filters.isEmpty
              ? null
              : SxButton(
                  label: 'Remove last rule',
                  kind: SxBtnKind.secondary,
                  height: 42,
                  fill: false,
                  onTap: () {
                    setState(() {
                      _filters.removeLast();
                      _markEdited();
                    });
                    _run();
                  }),
        ),
      );
    }
    return SliverToBoxAdapter(
      child: SxEmpty(
        icon: Icons.manage_search_rounded,
        title: 'Ready when you are',
        subtitle:
            'Pick an idea above or add a rule, then tap “Find stocks”. Matching stocks will show up here.',
      ),
    );
  }

  Widget _pager(Sx c) {
    final pages = (_total / _pageSize).ceil();
    Widget btn(IconData i, bool on, VoidCallback f) => Opacity(
          opacity: on ? 1 : 0.35,
          child: SizedBox(
              width: 46,
              child: SxButton(
                  label: '',
                  icon: i,
                  kind: SxBtnKind.secondary,
                  height: 42,
                  onTap: on ? f : null)),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        btn(Icons.chevron_left_rounded, _page > 1 && !_loading,
            () => _goToPage(_page - 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Text('Page $_page of $pages',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: c.sub)),
        ),
        btn(Icons.chevron_right_rounded, _page < pages && !_loading,
            () => _goToPage(_page + 1)),
      ]),
    );
  }

  Widget _actionBar(Sx c) {
    final n = _readyRules;
    final label = !_hasInput
        ? 'Add a rule to begin'
        : n > 0
            ? 'Find stocks · $n rule${n == 1 ? '' : 's'}'
            : 'Find stocks';
    final saveLabel = _isSaved
        ? 'Saved'
        : _loadedId != null
            ? 'Update'
            : 'Save';
    return Container(
      decoration: BoxDecoration(
          color: c.surface, border: Border(top: BorderSide(color: c.border))),
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
      child: Row(children: [
        Expanded(
          child: SxButton(
            label: label,
            icon: Icons.search_rounded,
            busy: _loading,
            onTap: _hasInput ? _run : null,
          ),
        ),
        if (_hasInput) ...[
          const SizedBox(width: 10),
          SizedBox(
            width: 104,
            child: SxButton(
              label: saveLabel,
              icon: _isSaved
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_add_outlined,
              kind: SxBtnKind.secondary,
              onTap: _isSaved ? null : _save,
            ),
          ),
        ],
      ]),
    );
  }
}
