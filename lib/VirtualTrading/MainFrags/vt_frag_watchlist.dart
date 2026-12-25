import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'; // ScrollDirection
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:optionxi/DataModels/dm_stock_model.dart';
import 'package:optionxi/VirtualTrading/VControllers/watchlist_prev_controller.dart';
import 'package:optionxi/VirtualTrading/VDataModel/v_prev_fnodata.dart';
import 'package:optionxi/VirtualTrading/act_buyandsell_prev.dart';

const _up = Color(0xFF12B886);
const _down = Color(0xFFF0466E);
const _ease = Curves.easeOutCubic;

TextStyle _text(BuildContext c, double size,
        [FontWeight w = FontWeight.w600, Color? color]) =>
    GoogleFonts.manrope(
      fontSize: size,
      fontWeight: w,
      color: color ?? Theme.of(c).colorScheme.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

Color _muted(BuildContext c) =>
    Theme.of(c).colorScheme.onSurface.withValues(alpha: 0.55);

Color _soft(BuildContext c) =>
    Theme.of(c).colorScheme.onSurface.withValues(alpha: 0.06);

Duration _ms(BuildContext c, int ms) => MediaQuery.of(c).disableAnimations
    ? Duration.zero
    : Duration(milliseconds: ms);

class _Quote {
  final String symbol, title, subtitle, segment;
  final double price, pct;
  final double? low, high;
  const _Quote(this.symbol, this.title, this.subtitle, this.segment, this.price,
      this.pct,
      [this.low, this.high]);
}

enum _Sort { standard, gainers, losers }

class FNOPage extends StatefulWidget {
  const FNOPage({super.key});

  @override
  State<FNOPage> createState() => _FNOPageState();
}

class _FNOPageState extends State<FNOPage> {
  final FNOController c = Get.put(FNOController());
  final _search = TextEditingController();
  int _market = 0; // Nifty 50, Bank Nifty, Nifty
  int _side = 0; // Calls, Puts
  _Sort _sort = _Sort.standard;
  bool _showTop = true;

  @override
  void dispose() {
    _search.dispose();
    Get.delete<FNOController>();
    super.dispose();
  }

  bool _onScroll(UserScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    var show = _showTop;
    // Don't collapse short lists, which would cause flicker.
    if (n.direction == ScrollDirection.reverse &&
        n.metrics.maxScrollExtent > 200) {
      show = false;
    } else if (n.direction == ScrollDirection.forward) {
      show = true;
    }
    if (show != _showTop) setState(() => _showTop = show);
    return false;
  }

  void _setMarket(int i) {
    if (i < 0 || i > 2 || i == _market) return;
    HapticFeedback.selectionClick();
    setState(() {
      _market = i;
      _showTop = true;
    });
    c.setActiveTab(i);
    if (i > 0) c.setOptionSubTab(_side);
  }

  void _setSide(int i) {
    HapticFeedback.selectionClick();
    setState(() {
      _side = i;
      _showTop = true;
    });
    c.setOptionSubTab(i);
  }

  List<_Quote> _quotes() {
    final List<_Quote> out;
    if (_market == 0) {
      out = List<DataStockModel>.from(c.filteredNifty50Stocks)
          .map((s) => _Quote(
              s.symbol,
              s.symbol,
              s.stckname.isEmpty ? s.symbol : s.stckname,
              'EQ',
              s.close.toDouble(),
              s.pcnt.toDouble()))
          .toList();
    } else {
      final source = _market == 1
          ? (_side == 0
              ? c.filteredBankNiftyCallOptions
              : c.filteredBankNiftyPutOptions)
          : (_side == 0
              ? c.filteredNiftyCallOptions
              : c.filteredNiftyPutOptions);
      out = List<DataFNOModel>.from(source)
          .map((o) => _Quote(
              o.symbol,
              '${o.strikePrice.toInt()} ${o.optionType}',
              '${o.underlying} ${o.expiry}',
              'FNO',
              o.ltp,
              o.pcnt,
              o.l,
              o.h))
          .toList();
    }
    if (_sort == _Sort.gainers) out.sort((a, b) => b.pct.compareTo(a.pct));
    if (_sort == _Sort.losers) out.sort((a, b) => a.pct.compareTo(b.pct));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            ClipRect(
              child: AnimatedAlign(
                duration: _ms(context, 250),
                curve: _ease,
                alignment: Alignment.bottomCenter,
                heightFactor: _showTop ? 1 : 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: _Segmented(
                        labels: const ['Nifty 50', 'Bank Nifty', 'Nifty'],
                        index: _market,
                        onChanged: _setMarket,
                        color: primary,
                      ),
                    ),
                    AnimatedSize(
                      duration: _ms(context, 300),
                      curve: _ease,
                      child: _market == 0
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                              child: _Segmented(
                                labels: const ['Calls', 'Puts'],
                                index: _side,
                                onChanged: _setSide,
                                color: _side == 0 ? _up : _down,
                              ),
                            ),
                    ),
                    _buildSearch(context),
                  ],
                ),
              ),
            ),
            Expanded(
              child: NotificationListener<UserScrollNotification>(
                onNotification: _onScroll,
                child: GestureDetector(
                  onHorizontalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v.abs() > 250) _setMarket(_market + (v < 0 ? 1 : -1));
                  },
                  child: Obx(_buildBody),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: Text(
                'Previous day data. Virtual trading for education only, no real money. As per SEBI and NSE regulations.',
                textAlign: TextAlign.center,
                style: _text(context, 10.5, FontWeight.w500, _muted(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearch(BuildContext context) {
    const names = {
      _Sort.standard: 'Default order',
      _Sort.gainers: 'Top gainers',
      _Sort.losers: 'Top losers',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: _search,
            onChanged: c.updateSearchQuery,
            style: _text(context, 14),
            decoration: InputDecoration(
              isDense: true,
              hintText: _market == 0 ? 'Search stocks' : 'Search strikes',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              filled: true,
              fillColor: _soft(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        PopupMenuButton<_Sort>(
          tooltip: 'Sort',
          initialValue: _sort,
          onSelected: (s) => setState(() => _sort = s),
          icon: Icon(Icons.swap_vert_rounded,
              color: _sort == _Sort.standard
                  ? _muted(context)
                  : Theme.of(context).colorScheme.primary),
          itemBuilder: (_) => [
            for (final e in names.entries)
              PopupMenuItem(value: e.key, child: Text(e.value)),
          ],
        ),
      ]),
    );
  }

  Widget _buildBody() {
    final loading = c.isLoading.value;
    final error = c.errorMessage.value;
    final quotes = loading ? <_Quote>[] : _quotes();

    final Widget child;
    if (loading) {
      child = const _Skeleton(key: ValueKey('loading'));
    } else if (error.isNotEmpty) {
      child = _message(Icons.cloud_off_rounded, 'Couldn’t load prices', error);
    } else if (quotes.isEmpty) {
      child = _message(Icons.search_off_rounded, 'Nothing to show',
          'Clear your search or refresh.');
    } else {
      child = _QuoteList(
        key: ValueKey('$_market-${_market == 0 ? 0 : _side}-${_sort.name}'),
        quotes: quotes,
        onRefresh: c.refreshData,
      );
    }

    return AnimatedSwitcher(
      duration: _ms(context, 280),
      switchInCurve: _ease,
      child: child,
    );
  }

  Widget _message(IconData icon, String title, String body) {
    return Center(
      key: ValueKey(title),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(children: [
          Icon(icon, size: 48, color: _muted(context)),
          const SizedBox(height: 12),
          Text(title, style: _text(context, 17, FontWeight.w800)),
          const SizedBox(height: 4),
          Text(body,
              textAlign: TextAlign.center,
              style: _text(context, 13, FontWeight.w500, _muted(context))),
          const SizedBox(height: 16),
          FilledButton(onPressed: c.refreshData, child: const Text('Refresh')),
        ]),
      ),
    );
  }
}

/// Segmented control with a sliding pill.
class _Segmented extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final Color color;
  const _Segmented(
      {required this.labels,
      required this.index,
      required this.onChanged,
      required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
          color: _soft(context), borderRadius: BorderRadius.circular(14)),
      child: Stack(children: [
        AnimatedAlign(
          duration: _ms(context, 350),
          curve: Curves.easeOutBack,
          alignment: Alignment(-1 + 2 * index / (labels.length - 1), 0),
          child: FractionallySizedBox(
            widthFactor: 1 / labels.length,
            heightFactor: 1,
            child: AnimatedContainer(
              duration: _ms(context, 250),
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
        Row(children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == index,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onChanged(i),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: _ms(context, 200),
                      style: _text(context, 13.5, FontWeight.w800,
                          i == index ? Colors.white : _muted(context)),
                      child: Text(labels[i]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _QuoteList extends StatefulWidget {
  final List<_Quote> quotes;
  final Future<void> Function() onRefresh;
  const _QuoteList({super.key, required this.quotes, required this.onRefresh});

  @override
  State<_QuoteList> createState() => _QuoteListState();
}

class _QuoteListState extends State<_QuoteList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 600))
    ..forward();

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quotes = widget.quotes;
    final gainers = quotes.where((q) => q.pct >= 0).length;
    final maxMove =
        quotes.fold<double>(0.01, (m, q) => q.pct.abs() > m ? q.pct.abs() : m);
    final still = MediaQuery.of(context).disableAnimations;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        itemCount: quotes.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) return _Breadth(gainers, quotes.length - gainers);
          final q = quotes[i - 1];
          final row = _QuoteRow(
              key: ValueKey(q.symbol),
              quote: q,
              strength: q.pct.abs() / maxMove);
          if (still || i > 8) return row;
          final anim = CurvedAnimation(
              parent: _intro,
              curve: Interval((i - 1) * 0.07, 0.5 + i * 0.06, curve: _ease));
          return FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween(begin: const Offset(0.08, 0), end: Offset.zero)
                  .animate(anim),
              child: row,
            ),
          );
        },
      ),
    );
  }
}

/// How many in the list are up versus down.
class _Breadth extends StatelessWidget {
  final int up, down;
  const _Breadth(this.up, this.down);

  @override
  Widget build(BuildContext context) {
    final share = up / (up + down);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('$up up', style: _text(context, 13, FontWeight.w800, _up)),
          Text('$down down', style: _text(context, 13, FontWeight.w800, _down)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.5, end: share),
            duration: _ms(context, 800),
            curve: _ease,
            builder: (_, v, __) => LinearProgressIndicator(
              value: v,
              minHeight: 8,
              color: _up,
              backgroundColor: _down,
            ),
          ),
        ),
      ]),
    );
  }
}

class _QuoteRow extends StatefulWidget {
  final _Quote quote;
  final double strength;
  const _QuoteRow({super.key, required this.quote, required this.strength});

  @override
  State<_QuoteRow> createState() => _QuoteRowState();
}

class _QuoteRowState extends State<_QuoteRow> {
  bool _pressed = false;
  Color _flash = Colors.transparent;

  @override
  void didUpdateWidget(_QuoteRow old) {
    super.didUpdateWidget(old);
    final diff = widget.quote.price - old.quote.price;
    if (diff == 0) return;
    _flash = (diff > 0 ? _up : _down).withValues(alpha: 0.16);
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted) setState(() => _flash = Colors.transparent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quote;
    final color = q.pct >= 0 ? _up : _down;
    final hasRange = q.low != null && q.high != null && q.high! > q.low!;

    return AnimatedScale(
      scale: _pressed ? 0.97 : 1,
      duration: _ms(context, 120),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onHighlightChanged: (v) => setState(() => _pressed = v),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => BuyandSellPagePrev(q.symbol, q.segment, false)),
        ),
        child: AnimatedContainer(
          duration: _ms(context, 400),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          decoration: BoxDecoration(
              color: _flash, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(q.title, style: _text(context, 15.5, FontWeight.w800)),
                    Text(q.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _text(
                            context, 11.5, FontWeight.w500, _muted(context))),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: q.price),
                  duration: _ms(context, 500),
                  curve: _ease,
                  builder: (_, v, __) => Text('₹${v.toStringAsFixed(2)}',
                      style: _text(context, 16, FontWeight.w800)),
                ),
                Text(
                    '${q.pct >= 0 ? '▲' : '▼'} ${q.pct.abs().toStringAsFixed(2)}%',
                    style: _text(context, 12, FontWeight.w700, color)),
              ]),
            ]),
            const SizedBox(height: 8),
            // Options: where LTP sits in the day's range. Stocks: size of move.
            hasRange ? _rangeBar(context, q, color) : _moveBar(context, color),
          ]),
        ),
      ),
    );
  }

  Widget _moveBar(BuildContext context, Color color) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: widget.strength),
      duration: _ms(context, 700),
      curve: _ease,
      builder: (_, v, __) => Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: v.clamp(0.02, 1.0),
          child: Container(
            height: 3,
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(3)),
          ),
        ),
      ),
    );
  }

  Widget _rangeBar(BuildContext context, _Quote q, Color color) {
    final at = ((q.price - q.low!) / (q.high! - q.low!)).clamp(0.0, 1.0);
    final label = _text(context, 10.5, FontWeight.w600, _muted(context));
    return Row(children: [
      Text('L ${q.low!.toStringAsFixed(1)}', style: label),
      const SizedBox(width: 8),
      Expanded(
        child: SizedBox(
          height: 10,
          child: Stack(alignment: Alignment.center, children: [
            Container(height: 3, color: _soft(context)),
            AnimatedAlign(
              duration: _ms(context, 600),
              curve: _ease,
              alignment: Alignment(at * 2 - 1, 0),
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(width: 8),
      Text('H ${q.high!.toStringAsFixed(1)}', style: label),
    ]);
  }
}

class _Skeleton extends StatefulWidget {
  const _Skeleton({super.key});

  @override
  State<_Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<_Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 800))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.4, end: 1.0).animate(_pulse),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 7,
        itemBuilder: (_, __) => Container(
          height: 60,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
              color: _soft(context), borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}
