import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:optionxi/DataModels/dm_converter.dart';
import 'package:optionxi/Helpers/constants.dart';
import 'package:optionxi/Helpers/volume_formater.dart';
import 'package:optionxi/Main_Pages/StockPages/act_set_alert.dart';
import 'package:optionxi/Main_Pages/AISummary/act_stock_ai_summary.dart';
import 'package:optionxi/Main_Pages/StockPages/sec_stock_alert.dart';
import 'package:optionxi/Main_Pages/StockPages/sec_stock_screener.dart';
import 'package:optionxi/VirtualTradeJournal/add_basket_page.dart';
import 'package:optionxi/Helpers/browser_lite.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:intl/intl.dart';
import 'package:optionxi/DataModels/dm_stock_details.dart';
import 'package:optionxi/DataModels/sample_stock_symbols.dart';
import 'package:optionxi/Theme/theme_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ─── Design tokens ────────────────────────────────────────────────────────────

class _C {
  final bool dark;
  const _C(this.dark);

  Color get bg => dark ? const Color(0xFF0A0C10) : const Color(0xFFF5F6FA);
  Color get surface => dark ? const Color(0xFF111318) : Colors.white;
  Color get subtle => dark ? const Color(0xFF181B22) : const Color(0xFFF5F6FA);
  Color get border => dark ? const Color(0xFF1E2128) : const Color(0xFFE8EAF0);
  Color get text => dark ? const Color(0xFFEEF0F5) : const Color(0xFF0D0F14);
  Color get sub => dark ? const Color(0xFF8B92A5) : const Color(0xFF6B7280);
  Color get muted => dark ? const Color(0xFF5A6070) : const Color(0xFF9AA1AF);
  Color get accent => dark ? const Color(0xFF3B82F6) : const Color(0xFF2563EB);
  Color get pos => dark ? const Color(0xFF22C55E) : const Color(0xFF16A34A);
  Color get neg => dark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);
  Color get posBg => dark ? const Color(0xFF0B2A18) : const Color(0xFFDCFCE7);
  Color get negBg => dark ? const Color(0xFF331212) : const Color(0xFFFEE2E2);
  Color get amber => const Color(0xFFF59E0B);
  Color get skeleton =>
      dark ? const Color(0xFF1A1D24) : const Color(0xFFEAECF2);
  Color get skeletonHi =>
      dark ? const Color(0xFF262B36) : const Color(0xFFF7F8FC);
}

String _rs(double v) => '₹${NumberFormat('#,##,##0.00').format(v)}';

// "NSE:RELIANCE-EQ" -> "RELIANCE"
String _sym(String s) => s.split(':').last.split('-').first;

// ─── Plain-English "quick read" model ─────────────────────────────────────────

enum _Mood { good, bad, caution }

class _Check {
  final _Mood mood;
  final String text;
  const _Check(this.mood, this.text);
}

class _AvgRow {
  final String label;
  final double? value;
  const _AvgRow(this.label, this.value);
}

class _Read {
  final String headline;
  final String blurb;
  final Color color;
  final List<_Check> checks;
  const _Read(this.headline, this.blurb, this.color, this.checks);
}

// ─── Moving-average helpers ───────────────────────────────────────────────────

class AvgPoint {
  final DateTime date;
  final double value;
  const AvgPoint(this.date, this.value);
}

List<AvgPoint> _smaSeries(List<ChartData> d, int n) {
  final out = <AvgPoint>[];
  double sum = 0;
  for (var i = 0; i < d.length; i++) {
    sum += d[i].close;
    if (i >= n) sum -= d[i - n].close;
    if (i >= n - 1) out.add(AvgPoint(d[i].date, sum / n));
  }
  return out;
}

List<AvgPoint> _emaSeries(List<ChartData> d, int n) {
  if (d.length < n) return [];
  final k = 2 / (n + 1);
  double e = d.take(n).map((x) => x.close).reduce((a, b) => a + b) / n;
  final out = <AvgPoint>[AvgPoint(d[n - 1].date, e)];
  for (var i = n; i < d.length; i++) {
    e = d[i].close * k + e * (1 - k);
    out.add(AvgPoint(d[i].date, e));
  }
  return out;
}

// ─── Controller (logic unchanged) ─────────────────────────────────────────────

class StockController extends GetxController {
  final supabase = Supabase.instance.client;
  final isLoading = true.obs;
  final isChartLoading = false.obs;
  final hasError = false.obs;
  final errorMessage = ''.obs;
  final stock = Rx<StockModel?>(null);
  final showVolume = false.obs;
  final showSma = false.obs;
  final showEma = false.obs;
  final chartData = <ChartData>[].obs;
  final selectedTimeframe = '3M'.obs;
  final indicators = Rx<IndicatorModel?>(null);

  void toggleVolume() => showVolume.value = !showVolume.value;

  String formatStockSymbol(String symbol) {
    if (symbol.startsWith('NSE:')) symbol = symbol.substring(4);
    if (symbol.endsWith('-EQ')) symbol = symbol.substring(0, symbol.length - 3);
    if (symbol.endsWith('-BE')) symbol = symbol.substring(0, symbol.length - 3);
    if (!symbol.endsWith('.NS')) symbol = '$symbol.NS';
    return symbol;
  }

  void setTimeframe(String timeframe) async {
    selectedTimeframe.value = timeframe;
    isChartLoading.value = true;
    await fetchChartData(stock.value!.symbol, timeframe);
    isChartLoading.value = false;
  }

  Future<void> fetchStockData(String symbol) async {
    isLoading.value = true;
    hasError.value = false;
    errorMessage.value = '';

    try {
      final liveStockResponse = await supabase
          .from('live_5000_stocks')
          .select()
          .eq('symbol', symbol.replaceAll('-BE', '-EQ'))
          .single();
      stock.value = StockModel.fromJson(liveStockResponse);
    } catch (e) {
      hasError.value = true;
      errorMessage.value = 'Error fetching stock data: ${e.toString()}';
      isLoading.value = false;
      return;
    }

    try {
      final indicatorsResponse = await supabase
          .from('generated_values')
          .select()
          .eq('stckname', symbol)
          .single();
      indicators.value = IndicatorModel.fromJson(indicatorsResponse);
    } catch (e) {
      String? alt = symbol.endsWith('-BE')
          ? symbol.replaceAll('-BE', '-EQ')
          : symbol.endsWith('-EQ')
              ? symbol.replaceAll('-EQ', '-BE')
              : null;
      if (alt != null) {
        try {
          final r = await supabase
              .from('generated_values')
              .select()
              .eq('stckname', alt)
              .single();
          indicators.value = IndicatorModel.fromJson(r);
        } catch (_) {}
      }
    } finally {
      isLoading.value = false;
    }

    try {
      await fetchChartData(symbol, selectedTimeframe.value);
    } catch (e) {
      hasError.value = true;
      errorMessage.value = 'Chart/RSI error: ${e.toString()}';
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> fetchChartData(String symbol, String timeframe) async {
    final fullSymbol = formatStockSymbol(symbol);
    try {
      final now = DateTime.now();
      final startTime = _startTimeFor(timeframe, now);
      final response = await supabase
          .from('stock_data')
          .select()
          .eq('Stock Symbol', fullSymbol)
          .gte('Timestamp', startTime.millisecondsSinceEpoch)
          .order('Timestamp', ascending: true);

      if (response.isEmpty) {
        chartData.value = [];
        return;
      }
      List<ChartData> raw = [];
      for (var item in response) {
        try {
          raw.add(ChartData.fromJson(item));
        } catch (_) {}
      }
      chartData.value = raw;
      hasError.value = false;
    } catch (e) {
      chartData.value = [];
      hasError.value = true;
      errorMessage.value = 'Failed to load chart: ${e.toString()}';
    }
  }

  DateTime _startTimeFor(String tf, DateTime now) {
    switch (tf) {
      case '1D':
        return now.subtract(const Duration(days: 1));
      case '1W':
        return now.subtract(const Duration(days: 7));
      case '1M':
        return now.subtract(const Duration(days: 30));
      case '3M':
        return now.subtract(const Duration(days: 90));
      case '6M':
        return now.subtract(const Duration(days: 180));
      case '1Y':
        return now.subtract(const Duration(days: 365));
      case '3Y':
        return now.subtract(const Duration(days: 365 * 3));
      case '5Y':
        return now.subtract(const Duration(days: 365 * 5));
      case 'MAX':
        return DateTime(1970);
      default:
        return now.subtract(const Duration(days: 90));
    }
  }
}

// ─── Page ─────────────────────────────────────────────────────────────────────

class StockDetailPage extends StatefulWidget {
  final String stockname;
  const StockDetailPage({Key? key, required this.stockname}) : super(key: key);

  @override
  State<StockDetailPage> createState() => _StockDetailPageState();
}

class _StockDetailPageState extends State<StockDetailPage> {
  final StockController _ctrl = Get.put(StockController());
  final ThemeController _theme = Get.put(ThemeController());
  final ScrollController _scroll = ScrollController();
  bool _showTitle = false;

  static const _smaColor = Color(0xFFF59E0B);
  static const _emaColor = Color(0xFF8B5CF6);

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
    ));
    _scroll.addListener(() {
      final show = _scroll.hasClients && _scroll.offset > 120;
      if (show != _showTitle) setState(() => _showTitle = show);
    });
    _ctrl.fetchStockData(widget.stockname);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = _C(dark);

    return Scaffold(
      backgroundColor: c.bg,
      appBar: _appBar(c),
      body: SafeArea(
        bottom: false,
        child: Obx(() {
          if (_ctrl.isLoading.value) return _loading(c);
          if (_ctrl.hasError.value && _ctrl.stock.value == null) {
            return _error(c);
          }

          final stock = _ctrl.stock.value!;
          return ListView(
            controller: _scroll,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(top: 4, bottom: 24),
            children: [
              _hero(stock, c),
              _quickRead(stock, c),
              _aiTile(stock, c),
              _chartCard(c),
              StockScannersWidget(stockName: stock.symbol),
              StockAlertsSectionSub(symbol: stock.symbol),
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 16, 32, 0),
                child: Text(
                  'For information and learning only. This is not investment advice.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.muted, fontSize: 11, height: 1.4),
                ),
              ),
            ],
          );
        }),
      ),
      bottomNavigationBar: Obx(() {
        final s = _ctrl.stock.value;
        if (_ctrl.isLoading.value || s == null) return const SizedBox.shrink();
        return _bottomBar(s, c);
      }),
    );
  }

  // ── App bar ───────────────────────────────────────────────────────────────

  PreferredSizeWidget _appBar(_C c) {
    return AppBar(
      backgroundColor: c.bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      iconTheme: IconThemeData(color: c.text),
      title: Obx(() {
        final s = _ctrl.stock.value;
        final symbolPart = s != null ? _sym(s.symbol) : _sym(widget.stockname);

        if (_ctrl.isLoading.value && s == null) {
          return Column(
            key: const ValueKey('title-loading'),
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                symbolPart,
                style: TextStyle(
                  color: c.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              Text(
                'Loading details…',
                style: TextStyle(
                  color: c.sub,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          );
        }

        if (s == null) {
          return Column(
            key: const ValueKey('title-symbol-only'),
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                symbolPart,
                style: TextStyle(
                  color: c.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Stock details',
                style: TextStyle(
                  color: c.sub,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          );
        }

        final fullName =
            (totalStocks[s.symbol]?['full_stock_name'] ?? s.stckname)
                .toString();

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.center,
            children: [
              ...previous,
              if (current != null) current,
            ],
          ),
          child: _showTitle
              ? Column(
                  key: const ValueKey('title-price'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      symbolPart,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _rs(s.close),
                      style: TextStyle(
                        color: s.isUp ? c.pos : c.neg,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                )
              : Column(
                  key: const ValueKey('title-context'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      symbolPart,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.sub,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 3,
                          height: 3,
                          decoration: BoxDecoration(
                            color: c.muted,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'NSE',
                          style: TextStyle(
                            color: c.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        );
      }),
      actions: [
        Obx(() => IconButton(
              tooltip: 'Switch theme',
              icon: Icon(
                _theme.isDarkMode
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                color: c.sub,
                size: 22,
              ),
              onPressed: _theme.toggleTheme,
            )),
      ],
    );
  }

  // ── Hero ──────────────────────────────────────────────────────────────────

  Widget _hero(StockModel stock, _C c) {
    final up = stock.isUp;
    final tone = up ? c.pos : c.neg;
    final symbolPart = _sym(stock.symbol);
    final fullName =
        (totalStocks[stock.symbol]?['full_stock_name'] ?? stock.stckname)
            .toString();

    final low = stock.low;
    final high = stock.high;
    final span = (high - low).abs();
    final progress =
        span > 0 ? ((stock.close - low) / span).clamp(0.0, 1.0) : 0.5;

    final Color zone;
    final String zoneText;
    if (progress < 0.33) {
      zone = c.neg;
      zoneText = "Near today's low";
    } else if (progress > 0.66) {
      zone = c.pos;
      zoneText = "Near today's high";
    } else {
      zone = c.amber;
      zoneText = 'Mid-range today';
    }

    return Semantics(
      container: true,
      label: '$fullName, ${_rs(stock.close)}, '
          '${up ? "up" : "down"} ${stock.percentChangeFormatted} today. $zoneText.',
      child: _Card(
        c: c,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.subtle,
                    border: Border.all(color: c.border),
                  ),
                  child: ClipOval(
                    child: CachedNetworkImage(
                      imageUrl: Constants.OptionXiS3Loc + symbolPart + '.png',
                      fit: BoxFit.cover,
                      errorListener: (_) {},
                      placeholder: (_, __) => Center(
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: c.accent),
                        ),
                      ),
                      errorWidget: (_, __, ___) => Image.asset(
                        'assets/images/stockdefault.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        symbolPart,
                        style: TextStyle(
                          color: c.sub,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _rs(stock.close),
                      style: TextStyle(
                        color: c.text,
                        fontSize: 38,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.4,
                        height: 1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: up ? c.posBg : c.negBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        up
                            ? Icons.trending_up_rounded
                            : Icons.trending_down_rounded,
                        size: 15,
                        color: tone,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        stock.percentChangeFormatted,
                        style: TextStyle(
                          color: tone,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              up ? 'Higher than yesterday' : 'Lower than yesterday',
              style: TextStyle(color: c.sub, fontSize: 12.5),
            ),
            const SizedBox(height: 26),
            Row(
              children: [
                Text(
                  "Today's range",
                  style: TextStyle(
                      color: c.sub, fontSize: 12, fontWeight: FontWeight.w500),
                ),
                const SizedBox(width: 4),
                InkResponse(
                  radius: 14,
                  onTap: () => _heroSheet(
                    c,
                    "Today's range",
                    "The lowest and highest prices this stock has traded at "
                        "today. The dot shows where the price is right now.\n\n"
                        "Close to the high means buyers are strong. Close to "
                        "the low means sellers are strong.",
                  ),
                  child:
                      Icon(Icons.help_outline_rounded, size: 14, color: c.sub),
                ),
                const Spacer(),
                Container(
                  width: 6,
                  height: 6,
                  decoration:
                      BoxDecoration(color: zone, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(
                  zoneText,
                  style: TextStyle(
                      color: c.text, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LayoutBuilder(
                builder: (_, box) {
                  const dot = 14.0;
                  final w = box.maxWidth;
                  final x = (w - dot) * v;
                  return SizedBox(
                    height: dot,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: c.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        Container(
                          height: 4,
                          width: x + dot / 2,
                          decoration: BoxDecoration(
                            color: zone.withOpacity(0.45),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        Positioned(
                          left: x,
                          child: Container(
                            width: dot,
                            height: dot,
                            decoration: BoxDecoration(
                              color: zone,
                              shape: BoxShape.circle,
                              border: Border.all(color: c.subtle, width: 3),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _heroEnd('Low', _rs(low), c, CrossAxisAlignment.start),
                _heroEnd('High', _rs(high), c, CrossAxisAlignment.end),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: c.subtle,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.border),
              ),
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(
                      child: _heroFact('Started today at', _rs(stock.open), c),
                    ),
                    VerticalDivider(width: 1, thickness: 1, color: c.border),
                    Expanded(
                      child: _heroFact('Shares traded',
                          formatVolume(stock.volume).toString(), c),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroEnd(String label, String value, _C c, CrossAxisAlignment a) {
    return Column(
      crossAxisAlignment: a,
      children: [
        Text(label, style: TextStyle(color: c.sub, fontSize: 11.5)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: c.text,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _heroFact(String label, String value, _C c) {
    return Column(
      children: [
        Text(label, style: TextStyle(color: c.sub, fontSize: 11.5)),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            color: c.text,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  void _heroSheet(_C c, String title, String body) {
    Get.bottomSheet(
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
        decoration: BoxDecoration(
          color: c.subtle,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(title,
                  style: TextStyle(
                      color: c.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Text(body,
                  style: TextStyle(color: c.sub, fontSize: 14, height: 1.5)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoDot(_C c, {required String title, required String body}) {
    return InkResponse(
      radius: 16,
      onTap: () => Get.bottomSheet(
        Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          decoration: BoxDecoration(
            color: c.subtle,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: c.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(title,
                    style: TextStyle(
                        color: c.text,
                        fontSize: 17,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Text(body,
                    style: TextStyle(color: c.sub, fontSize: 14, height: 1.45)),
              ],
            ),
          ),
        ),
      ),
      child: Icon(Icons.help_outline_rounded, size: 16, color: c.sub),
    );
  }

  Widget _miniStat(String label, String value, _C c, {bool end = false}) {
    return Column(
      crossAxisAlignment:
          end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: c.muted, fontSize: 11.5)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: c.text,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  // ── Quick read ────────────────────────────────────────────────────────────

  _Read _buildRead(StockModel s, IndicatorModel? ind, _C c) {
    final checks = <_Check>[];

    checks.add(s.isUp
        ? const _Check(_Mood.good, 'Price is up today')
        : const _Check(_Mood.bad, 'Price is down today'));

    final rsi = ind?.rsi14;
    if (rsi != null) {
      if (rsi > 70) {
        checks.add(const _Check(
            _Mood.caution, 'Buying has run hot — it could cool off soon'));
      } else if (rsi < 30) {
        checks.add(const _Check(
            _Mood.caution, 'Heavily sold lately — a bounce is possible'));
      } else if (rsi >= 50) {
        checks.add(
            const _Check(_Mood.good, 'Buyers currently have the upper hand'));
      } else {
        checks.add(
            const _Check(_Mood.bad, 'Sellers currently have the upper hand'));
      }
    }

    final sma20 = ind?.sma20;
    if (sma20 != null) {
      checks.add(s.close > sma20
          ? const _Check(_Mood.good,
              'Trading above its 20-day average — a short-term uptrend')
          : const _Check(_Mood.bad,
              'Trading below its 20-day average — a short-term dip'));
    }

    final e20 = ind?.ema20;
    final e50 = ind?.ema50;
    if (e20 != null && e50 != null) {
      checks.add(e20 > e50
          ? const _Check(_Mood.good,
              'Recent momentum is stronger than the longer-term trend')
          : const _Check(_Mood.bad,
              'Recent momentum is weaker than the longer-term trend'));
    }

    if (checks.length < 2) {
      return _Read(
        'Not enough data',
        "We don't have enough indicator data for this stock yet.",
        c.amber,
        checks,
      );
    }

    double score = 0;
    for (final k in checks) {
      score += k.mood == _Mood.good ? 1 : (k.mood == _Mood.caution ? 0.5 : 0);
    }
    final r = score / checks.length;

    if (r >= 0.99) {
      return _Read(
          'Looks strong', 'Most signs point upward right now.', c.pos, checks);
    } else if (r >= 0.65) {
      return _Read(
          'Leaning positive', 'More signs point up than down.', c.pos, checks);
    } else if (r > 0.35) {
      return _Read('Mixed signals', 'Signs are split — no clear direction.',
          c.amber, checks);
    } else if (r > 0.01) {
      return _Read(
          'Leaning weak', 'More signs point down than up.', c.neg, checks);
    }
    return _Read(
        'Looks weak', 'Most signs point downward right now.', c.neg, checks);
  }

  Widget _quickRead(StockModel stock, _C c) {
    return Obx(() {
      final ind = _ctrl.indicators.value;
      final read = _buildRead(stock, ind, c);

      return _Card(
        c: c,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Quick read',
                    style: TextStyle(
                      color: c.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: read.color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    read.headline,
                    style: TextStyle(
                      color: read.color,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(read.blurb, style: TextStyle(color: c.sub, fontSize: 13)),
            const SizedBox(height: 12),
            for (final k in read.checks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      k.mood == _Mood.good
                          ? Icons.check_circle_rounded
                          : k.mood == _Mood.bad
                              ? Icons.cancel_rounded
                              : Icons.error_rounded,
                      size: 18,
                      color: k.mood == _Mood.good
                          ? c.pos
                          : k.mood == _Mood.bad
                              ? c.neg
                              : c.amber,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        k.text,
                        style: TextStyle(
                          color: c.text,
                          fontSize: 13.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            _avgPreview(stock, ind, c),
            const SizedBox(height: 10),
            InkWell(
              onTap: () => _showIndicators(stock, c),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'See the numbers behind this',
                      style: TextStyle(
                        color: c.accent,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded,
                        size: 18, color: c.accent),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Based on price trends. For learning, not advice.',
              style: TextStyle(color: c.muted, fontSize: 11),
            ),
          ],
        ),
      );
    });
  }

  // Compact preview of the averages that live in the indicators sheet.
  // Shows the 20-day simple and 20-day exponential averages side by side,
  // each tagged with whether price sits above or below it.
  Widget _avgPreview(StockModel s, IndicatorModel? ind, _C c) {
    final rows = <_AvgRow>[
      _AvgRow('20-day avg', ind?.sma20),
      _AvgRow('Recent-weighted', ind?.ema20),
    ];
    // Nothing to preview until the indicator payload lands.
    if (rows.every((r) => r.value == null)) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          _ctrl.showSma.value = true;
          _ctrl.showEma.value = true;
          _showIndicators(s, c);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: c.subtle,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Icon(Icons.show_chart_rounded, size: 15, color: c.muted),
              const SizedBox(width: 8),
              // Text(
              //   'Averages',
              //   style: TextStyle(
              //     color: c.sub,
              //     fontSize: 12,
              //     fontWeight: FontWeight.w600,
              //   ),
              // ),
              const SizedBox(width: 12),
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Container(
                    width: 1,
                    height: 16,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    color: c.border,
                  ),
                Expanded(child: _avgMini(rows[i], s.close, c)),
              ],
              Icon(Icons.chevron_right_rounded, size: 16, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _avgMini(_AvgRow r, double price, _C c) {
    final v = r.value;
    final above = v != null && price > v;
    final tone = v == null ? c.muted : (above ? c.pos : c.neg);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          r.label,
          style: TextStyle(color: c.muted, fontSize: 10.5),
        ),
        const SizedBox(height: 1),
        Row(
          children: [
            Text(
              v == null ? '—' : _rs(v),
              style: TextStyle(
                color: c.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (v != null) ...[
              const SizedBox(width: 4),
              Icon(
                above
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
                size: 11,
                color: tone,
              ),
            ],
          ],
        ),
      ],
    );
  }

  // ── Indicators sheet ──────────────────────────────────────────────────────

  void _showIndicators(StockModel s, _C c) {
    final ind = _ctrl.indicators.value;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      enableDrag: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final maxH = MediaQuery.of(ctx).size.height * 0.85;
        final scrollCtrl = ScrollController();

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxH),
            child: NotificationListener<ScrollNotification>(
              onNotification: (notif) {
                if (notif is OverscrollNotification &&
                    notif.overscroll < 0 &&
                    (notif.metrics.pixels <= 0)) {
                  Navigator.of(ctx).maybePop();
                  return true;
                }
                return false;
              },
              child: SingleChildScrollView(
                controller: scrollCtrl,
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: GestureDetector(
                        onVerticalDragUpdate: (d) {
                          if (d.delta.dy > 0) Navigator.of(ctx).maybePop();
                        },
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: c.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'The numbers behind it',
                      style: TextStyle(
                        color: c.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Simple explanations, in case you want to dig in.',
                      style: TextStyle(color: c.sub, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    if (ind == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          "Indicator data isn't available for this stock yet.",
                          style: TextStyle(color: c.sub, fontSize: 13.5),
                        ),
                      )
                    else ...[
                      _sheetMomentum(ind.rsi14, c),
                      _sheetAverages(
                        title: 'Average price (SMA)',
                        hint:
                            'The average of recent closing prices. Trading above an average is generally a sign of strength.',
                        rows: [
                          _AvgRow('Last 10 days', ind.sma10),
                          _AvgRow('Last 20 days', ind.sma20),
                          _AvgRow('Last 50 days', ind.sma50),
                        ],
                        price: s.close,
                        c: c,
                      ),
                      _sheetAverages(
                        title: 'Recent-weighted average (EMA) ',
                        hint:
                            'Similar, but gives more weight to the latest days so it reacts faster.',
                        rows: [
                          _AvgRow('Last 10 days', ind.ema10),
                          _AvgRow('Last 20 days', ind.ema20),
                          _AvgRow('Last 50 days', ind.ema50),
                        ],
                        price: s.close,
                        c: c,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sheetSection(String title, String hint, List<Widget> body, _C c) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  color: c.text, fontSize: 14.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(hint,
              style: TextStyle(color: c.sub, fontSize: 12.5, height: 1.4)),
          const SizedBox(height: 10),
          ...body,
        ],
      ),
    );
  }

  Widget _sheetMomentum(double? rsi, _C c) {
    String tag = 'N/A';
    Color tagColor = c.sub;
    if (rsi != null) {
      if (rsi > 70) {
        tag = 'Overheated';
        tagColor = c.amber;
      } else if (rsi < 30) {
        tag = 'Oversold';
        tagColor = c.amber;
      } else if (rsi >= 50) {
        tag = 'Buyers ahead';
        tagColor = c.pos;
      } else {
        tag = 'Sellers ahead';
        tagColor = c.neg;
      }
    }

    return _sheetSection(
      'Momentum score (RSI)',
      'A score from 0 to 100. Above 70 can mean a stock ran up too fast; below 30 can mean it was sold too hard.',
      [
        _sheetRow('Score', rsi?.toStringAsFixed(1) ?? 'N/A', tag, tagColor, c),
        if (rsi != null) ...[
          const SizedBox(height: 8),
          _RsiBar(rsi: rsi, color: tagColor, c: c),
        ],
      ],
      c,
    );
  }

  Widget _sheetAverages({
    required String title,
    required String hint,
    required List<_AvgRow> rows,
    required double price,
    required _C c,
  }) {
    return _sheetSection(
      title,
      hint,
      [
        for (final r in rows)
          _sheetRow(
            r.label,
            r.value == null ? 'N/A' : _rs(r.value!),
            r.value == null
                ? ''
                : (price > r.value! ? 'Price is above' : 'Price is below'),
            r.value == null ? c.sub : (price > r.value! ? c.pos : c.neg),
            c,
          ),
      ],
      c,
    );
  }

  Widget _sheetRow(
      String label, String value, String tag, Color tagColor, _C c) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: c.sub, fontSize: 13.5)),
          ),
          Text(
            value,
            style: TextStyle(
              color: c.text,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (tag.isNotEmpty) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: tagColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                tag,
                style: TextStyle(
                  color: tagColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── AI tile ───────────────────────────────────────────────────────────────

  Widget _aiTile(StockModel stock, _C c) {
    return _Card(
      c: c,
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.push(
            context,
            PageRouteBuilder(
              pageBuilder: (_, a, __) =>
                  StockAiAnalysisPage(symbol: widget.stockname),
              transitionsBuilder: (_, anim, __, child) => SlideTransition(
                position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                    .animate(CurvedAnimation(
                        parent: anim, curve: Curves.easeOutCubic)),
                child: FadeTransition(opacity: anim, child: child),
              ),
              transitionDuration: const Duration(milliseconds: 400),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.accent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child:
                    Icon(Icons.auto_awesome_rounded, size: 20, color: c.accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Get a simple AI breakdown',
                      style: TextStyle(
                        color: c.text,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "What's moving ${_sym(stock.symbol)}, in plain English",
                      style: TextStyle(color: c.sub, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }

  // ── Chart ─────────────────────────────────────────────────────────────────

  static const _frames = ['1M', '3M', '6M', '1Y', '3Y', '5Y'];

  String _periodWords(String tf) {
    switch (tf) {
      case '1D':
        return 'today';
      case '1W':
        return 'past week';
      case '1M':
        return 'past month';
      case '3M':
        return 'past 3 months';
      case '6M':
        return 'past 6 months';
      case '1Y':
        return 'past year';
      case '3Y':
        return 'past 3 years';
      case '5Y':
        return 'past 5 years';
      default:
        return 'all time';
    }
  }

  Widget _chartCard(_C c) {
    return _Card(
      c: c,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Price history',
                      style: TextStyle(
                        color: c.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Obx(() {
                      final data = _ctrl.chartData;
                      final tf = _ctrl.selectedTimeframe.value;
                      if (_ctrl.isChartLoading.value || data.length < 2) {
                        return Text(' ',
                            style: TextStyle(color: c.sub, fontSize: 12.5));
                      }
                      final first = data.first.close;
                      final last = data.last.close;
                      final change =
                          first == 0 ? 0.0 : (last - first) / first * 100;
                      final up = change >= 0;
                      return Text(
                        '${up ? '+' : ''}${change.toStringAsFixed(2)}% ${_periodWords(tf)}',
                        style: TextStyle(
                          color: up ? c.pos : c.neg,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    }),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BrowserLite_V(
                      'https://in.tradingview.com/chart/?symbol=NSE%3A'
                      '${widget.stockname.split('-').first.split(':').last}',
                    ),
                  ),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: c.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text(
                  'Live chart',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _timeframeRow(c),
          const SizedBox(height: 12),
          _overlayChips(c),
          const SizedBox(height: 16),
          Obx(() {
            final loading = _ctrl.isChartLoading.value;
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: loading
                  ? SizedBox(
                      key: const ValueKey('chart-skeleton'),
                      height: 220,
                      child: _Shimmer(
                        baseColor: c.skeleton,
                        highlightColor: c.skeletonHi,
                        child: Container(
                          decoration: BoxDecoration(
                            color: c.skeleton,
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    )
                  : KeyedSubtree(
                      key: ValueKey(_ctrl.selectedTimeframe.value),
                      child: _chart(c),
                    ),
            );
          }),
        ],
      ),
    );
  }

  Widget _overlayChips(_C c) {
    return Obx(() {
      Widget chip(String label, Color col, bool on, VoidCallback tap) {
        return GestureDetector(
          onTap: tap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: on ? col.withOpacity(0.14) : c.subtle,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: on ? col : c.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 10, height: 3, color: col),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(
                        color: on ? c.text : c.sub,
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        );
      }

      return Row(
        children: [
          chip('20-day average', _smaColor, _ctrl.showSma.value,
              () => _ctrl.showSma.toggle()),
          const SizedBox(width: 8),
          chip('Recent-weighted', _emaColor, _ctrl.showEma.value,
              () => _ctrl.showEma.toggle()),
          const SizedBox(width: 6),
          InkResponse(
            radius: 14,
            onTap: () => _heroSheet(
              c,
              'What are these lines?',
              'Both lines smooth out daily ups and downs so you can see the '
                  'trend.\n\n'
                  '20-day average (SMA): the plain average of the last 20 '
                  'closing prices. Slow and steady.\n\n'
                  'Recent-weighted (EMA): also 20 days, but newer days count '
                  'more, so it reacts faster.\n\n'
                  'Price above a line = short-term strength. Price below = '
                  'weakness. When the faster line crosses the slower one, the '
                  'trend may be changing.',
            ),
            child: Icon(Icons.help_outline_rounded, size: 16, color: c.sub),
          ),
        ],
      );
    });
  }

  Widget _timeframeRow(_C c) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.subtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final tf in _frames)
            Expanded(
              child: Obx(() {
                final sel = _ctrl.selectedTimeframe.value == tf;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (!sel) _ctrl.setTimeframe(tf);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: sel ? c.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      tf,
                      style: TextStyle(
                        color: sel ? Colors.white : c.sub,
                        fontSize: 12.5,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                );
              }),
            ),
        ],
      ),
    );
  }

  Widget _chart(_C c) {
    final data = _ctrl.chartData;
    if (data.isEmpty) {
      return SizedBox(
        height: 200,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.show_chart_rounded, color: c.muted, size: 34),
              const SizedBox(height: 8),
              Text(
                "Chart isn't available right now",
                style: TextStyle(color: c.sub, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    final tf = _ctrl.selectedTimeframe.value;
    final up = data.last.close >= data.first.close;
    final line = up ? c.pos : c.neg;

    return SizedBox(
      height: 220,
      child: SfCartesianChart(
        plotAreaBorderWidth: 0,
        margin: EdgeInsets.zero,
        primaryXAxis: DateTimeAxis(
          dateFormat: _axisFormat(tf),
          intervalType: _axisInterval(tf),
          interval: tf == '1M' ? 7 : null,
          majorGridLines: const MajorGridLines(width: 0),
          axisLine: const AxisLine(width: 0),
          majorTickLines: const MajorTickLines(size: 0),
          labelStyle: TextStyle(color: c.sub, fontSize: 10),
        ),
        primaryYAxis: NumericAxis(
          numberFormat: NumberFormat.compactCurrency(symbol: '₹'),
          majorGridLines: MajorGridLines(
            color: c.border,
            width: 1,
            dashArray: const [4, 4],
          ),
          axisLine: const AxisLine(width: 0),
          majorTickLines: const MajorTickLines(size: 0),
          labelStyle: TextStyle(color: c.sub, fontSize: 10),
          opposedPosition: true,
        ),
        series: <CartesianSeries<dynamic, DateTime>>[
          AreaSeries<ChartData, DateTime>(
            dataSource: data,
            xValueMapper: (d, _) => d.date,
            yValueMapper: (d, _) => d.close,
            color: line.withOpacity(0.18),
            borderColor: line,
            borderWidth: 2,
            animationDuration: 450,
            gradient: LinearGradient(
              colors: [line.withOpacity(0.22), line.withOpacity(0)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          if (_ctrl.showSma.value)
            LineSeries<AvgPoint, DateTime>(
              dataSource: _smaSeries(data, 20),
              xValueMapper: (p, _) => p.date,
              yValueMapper: (p, _) => p.value,
              color: _smaColor,
              width: 1.6,
              animationDuration: 300,
            ),
          if (_ctrl.showEma.value)
            LineSeries<AvgPoint, DateTime>(
              dataSource: _emaSeries(data, 20),
              xValueMapper: (p, _) => p.date,
              yValueMapper: (p, _) => p.value,
              color: _emaColor,
              width: 1.6,
              animationDuration: 300,
            ),
        ],
        tooltipBehavior: TooltipBehavior(
          enable: true,
          builder: (d, point, series, pointIndex, seriesIndex) {
            if (pointIndex < 0 || pointIndex >= data.length) {
              return const SizedBox.shrink();
            }
            final pt = data[pointIndex];
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: c.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(c.dark ? 0.4 : 0.12),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_tooltipDate(pt.date, tf),
                      style: TextStyle(color: c.sub, fontSize: 11)),
                  const SizedBox(height: 2),
                  Text(
                    _rs(pt.close),
                    style: TextStyle(
                      color: line,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  String _tooltipDate(DateTime date, String tf) {
    switch (tf) {
      case '1D':
        return DateFormat('MMM d, h:mm a').format(date);
      case '3Y':
      case '5Y':
        return DateFormat('MMM yyyy').format(date);
      case 'MAX':
        return DateFormat('yyyy').format(date);
      default:
        return DateFormat('MMM d, yyyy').format(date);
    }
  }

  DateFormat _axisFormat(String tf) {
    switch (tf) {
      case '1M':
        return DateFormat('d MMM');
      case '3M':
      case '6M':
        return DateFormat('MMM');
      case '1Y':
        return DateFormat('MMM y');
      case '3Y':
      case '5Y':
        return DateFormat('y');
      default:
        return DateFormat('MMM');
    }
  }

  DateTimeIntervalType _axisInterval(String tf) {
    switch (tf) {
      case '1M':
        return DateTimeIntervalType.days;
      case '3Y':
      case '5Y':
        return DateTimeIntervalType.years;
      default:
        return DateTimeIntervalType.months;
    }
  }

  // ── Sticky CTA bar ────────────────────────────────────────────────────────

  Widget _bottomBar(StockModel stock, _C c) {
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 50,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  SetAlertPage(stockName: stock.symbol),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.text,
                          side: BorderSide(color: c.border),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.notifications_none_rounded,
                            size: 20),
                        label: const Text(
                          'Set alert',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AddToBasketPage(
                                stock: convertDmStockToDataStockModel(stock),
                              ),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 22),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Add to virtual basket',
                            style: TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Virtual basket uses practice money — no real trades.',
                style: TextStyle(color: c.muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── States ────────────────────────────────────────────────────────────────

  Widget _loading(_C c) {
    return _SkeletonLayout(c: c);
  }

  Widget _error(_C c) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(color: c.negBg, shape: BoxShape.circle),
              child: Icon(Icons.cloud_off_rounded, color: c.neg, size: 28),
            ),
            const SizedBox(height: 16),
            Text(
              "Couldn't load this stock",
              style: TextStyle(
                color: c.text,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Check your connection and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.sub, fontSize: 13.5, height: 1.45),
            ),
            const SizedBox(height: 22),
            SizedBox(
              height: 46,
              child: ElevatedButton(
                onPressed: () => _ctrl.fetchStockData(widget.stockname),
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text(
                  'Try again',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Skeleton layout ──────────────────────────────────────────────────────────
// Cards stay solid; only the placeholder bars inside shimmer, so every
// card reads as a real card while loading.

class _SkeletonLayout extends StatefulWidget {
  final _C c;
  const _SkeletonLayout({required this.c});

  @override
  State<_SkeletonLayout> createState() => _SkeletonLayoutState();
}

class _SkeletonLayoutState extends State<_SkeletonLayout>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..repeat();

  _C get c => widget.c;

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  Widget _bar({
    required double width,
    required double height,
    double radius = 6,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: c.skeleton,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }

  Widget _circle(double d) => Container(
        width: d,
        height: d,
        decoration: BoxDecoration(color: c.skeleton, shape: BoxShape.circle),
      );

  // Solid card + shimmering content
  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: AnimatedBuilder(
        animation: _a,
        builder: (_, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            final t = _a.value;
            return LinearGradient(
              begin: Alignment(-3.0 + 4.0 * t, -0.3),
              end: Alignment(-1.0 + 4.0 * t, 0.3),
              colors: [c.skeleton, c.skeletonHi, c.skeleton],
              stops: const [0.35, 0.5, 0.65],
            ).createShader(bounds);
          },
          child: child,
        ),
        child: child,
      ),
    );
  }

  Widget _stat() => Column(
        children: [
          _bar(width: 70, height: 10),
          const SizedBox(height: 6),
          _bar(width: 50, height: 13),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      children: [
        // ── Hero ──
        _card(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _circle(40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _bar(width: 150, height: 13),
                        const SizedBox(height: 6),
                        _bar(width: 80, height: 11),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _bar(width: 160, height: 38, radius: 8),
                  const Spacer(),
                  _bar(width: 78, height: 28, radius: 14),
                ],
              ),
              const SizedBox(height: 10),
              _bar(width: 120, height: 11),
              const SizedBox(height: 26),
              Row(
                children: [
                  _bar(width: 90, height: 11),
                  const Spacer(),
                  _bar(width: 110, height: 11),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                      child:
                          _bar(width: double.infinity, height: 4, radius: 2)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _bar(width: 30, height: 10),
                      const SizedBox(height: 4),
                      _bar(width: 60, height: 12),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _bar(width: 30, height: 10),
                      const SizedBox(height: 4),
                      _bar(width: 60, height: 12),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // facts strip as one block (no nested filled container)
              Stack(
                alignment: Alignment.center,
                children: [
                  _bar(width: double.infinity, height: 62, radius: 14),
                  Row(
                    children: [
                      Expanded(child: Center(child: _InvertStat(c: c))),
                      Container(width: 1, height: 28, color: c.surface),
                      Expanded(child: Center(child: _InvertStat(c: c))),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),

        // ── Quick read ──
        _card(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _bar(width: 90, height: 14),
                  const Spacer(),
                  _bar(width: 100, height: 26, radius: 13),
                ],
              ),
              const SizedBox(height: 10),
              _bar(width: 220, height: 11),
              const SizedBox(height: 16),
              for (int i = 0; i < 4; i++) ...[
                Row(
                  children: [
                    _circle(18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: [0.85, 0.7, 0.9, 0.6][i],
                          child: _bar(width: double.infinity, height: 11),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              // averages strip placeholder
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: c.subtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    _bar(width: 80, height: 11),
                    const SizedBox(width: 12),
                    _bar(width: 60, height: 22, radius: 4),
                    const SizedBox(width: 12),
                    _bar(width: 60, height: 22, radius: 4),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _bar(width: 170, height: 12),
            ],
          ),
        ),

        // ── AI tile ──
        _card(
          child: Row(
            children: [
              _bar(width: 40, height: 40, radius: 12),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _bar(width: 180, height: 13),
                    const SizedBox(height: 7),
                    _bar(width: 130, height: 11),
                  ],
                ),
              ),
              _bar(width: 20, height: 20, radius: 6),
            ],
          ),
        ),

        // ── Chart ──
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _bar(width: 110, height: 14),
                      const SizedBox(height: 6),
                      _bar(width: 90, height: 11),
                    ],
                  ),
                  const Spacer(),
                  _bar(width: 90, height: 30, radius: 15),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: List.generate(6, (i) {
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(left: i == 0 ? 0 : 3),
                      child:
                          _bar(width: double.infinity, height: 34, radius: 9),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 16),
              _bar(width: double.infinity, height: 220, radius: 12),
            ],
          ),
        ),

        // ── Scanners ──
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _bar(width: 130, height: 14),
              const SizedBox(height: 14),
              for (int i = 0; i < 2; i++) ...[
                Row(
                  children: [
                    _bar(width: 36, height: 36, radius: 10),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _bar(width: 160, height: 12),
                          const SizedBox(height: 6),
                          _bar(width: 100, height: 10),
                        ],
                      ),
                    ),
                  ],
                ),
                if (i == 0) const SizedBox(height: 14),
              ],
            ],
          ),
        ),

        // ── Alerts ──
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _bar(width: 100, height: 14),
              const SizedBox(height: 12),
              _bar(width: double.infinity, height: 48, radius: 12),
            ],
          ),
        ),

        const SizedBox(height: 80),
      ],
    );
  }
}

// Two-line stat drawn in surface colour so it looks "punched out" of the strip.
class _InvertStat extends StatelessWidget {
  final _C c;
  const _InvertStat({required this.c});

  @override
  Widget build(BuildContext context) {
    Widget b(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: c.surface.withOpacity(0.55),
            borderRadius: BorderRadius.circular(5),
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [b(70, 10), const SizedBox(height: 6), b(50, 13)],
    );
  }
}

// ─── Shimmer (highlight sweep over a subtree) ─────────────────────────────────

class _Shimmer extends StatefulWidget {
  final Widget child;
  final Color baseColor;
  final Color highlightColor;
  const _Shimmer({
    required this.child,
    required this.baseColor,
    required this.highlightColor,
  });

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _a,
      builder: (context, _) {
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            final t = _a.value;
            return LinearGradient(
              begin: Alignment(-1.0 - 2.0 + 4.0 * t, -0.3),
              end: Alignment(-1.0 + 0.0 + 4.0 * t, 0.3),
              colors: [
                widget.baseColor,
                widget.highlightColor,
                widget.baseColor,
              ],
              stops: const [0.35, 0.5, 0.65],
            ).createShader(bounds);
          },
          child: widget.child,
        );
      },
    );
  }
}

// ─── Shared widgets ───────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final _C c;
  final Widget child;
  final EdgeInsets padding;

  const _Card({
    required this.c,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      padding: padding,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
  }
}

class _RangeBar extends StatelessWidget {
  final double progress;
  final Color color;
  final _C c;

  const _RangeBar({
    required this.progress,
    required this.color,
    required this.c,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 16,
      child: LayoutBuilder(builder: (_, cs) {
        final w = cs.maxWidth;
        final x = (progress * w).clamp(7.0, w - 7.0).toDouble();
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 5,
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: 5,
              width: x,
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.45),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Positioned(
              left: x - 7,
              top: 1,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.surface, width: 2.5),
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _RsiBar extends StatelessWidget {
  final double rsi;
  final Color color;
  final _C c;

  const _RsiBar({required this.rsi, required this.color, required this.c});

  @override
  Widget build(BuildContext context) {
    Widget zone(int flex, Color col, {bool first = false, bool last = false}) {
      return Expanded(
        flex: flex,
        child: Container(
          height: 8,
          decoration: BoxDecoration(
            color: col,
            borderRadius: BorderRadius.horizontal(
              left: Radius.circular(first ? 4 : 0),
              right: Radius.circular(last ? 4 : 0),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 18,
          child: LayoutBuilder(builder: (_, cs) {
            final w = cs.maxWidth;
            final x =
                (rsi.clamp(0, 100) / 100 * w).clamp(7.0, w - 7.0).toDouble();
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 5,
                  child: Row(
                    children: [
                      zone(30, c.amber.withOpacity(0.3), first: true),
                      const SizedBox(width: 2),
                      zone(40, c.border),
                      const SizedBox(width: 2),
                      zone(30, c.amber.withOpacity(0.3), last: true),
                    ],
                  ),
                ),
                Positioned(
                  left: x - 7,
                  top: 2,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.surface, width: 2.5),
                    ),
                  ),
                ),
              ],
            );
          }),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Oversold', style: TextStyle(color: c.muted, fontSize: 10.5)),
            Text('Balanced', style: TextStyle(color: c.muted, fontSize: 10.5)),
            Text('Overheated',
                style: TextStyle(color: c.muted, fontSize: 10.5)),
          ],
        ),
      ],
    );
  }
}

class _Pulse extends StatefulWidget {
  final Widget child;
  const _Pulse({required this.child});

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1.0)
          .animate(CurvedAnimation(parent: _a, curve: Curves.easeInOut)),
      child: widget.child,
    );
  }
}
