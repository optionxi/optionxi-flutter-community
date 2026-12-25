import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:optionxi/Helpers/constants.dart';

/* ════════════════════════════════════════════════════════════
   SHARED STOCK ACTION SHEET
   Used by: Search (Meili) page + Watchlist item.

   Layout (top → bottom):
     Header   → logo · symbol · company · watchlist pill · close
                hint strip (explains / confirms watchlist action)
     Scroll   → price + today's mood + range bar
                quick chips (Chart · Ask AI · Alert me)
                "Today's numbers, explained" (collapsed)
     Footer   → [ Add to virtual basket ]   ← main CTA
                [ See company details    ]   ← second CTA

   Every action is an optional callback — pass null to hide it.
   Navigation callbacks run AFTER the sheet has closed, so the
   caller can safely push routes with its own context.
   ════════════════════════════════════════════════════════════ */

class StockSheetData {
  /// Clean symbol, e.g. RELIANCE (no "NSE:" / "-EQ")
  final String symbol;

  /// Company name. Hidden if empty or same as symbol.
  final String company;
  final double price;
  final double changePct;
  final double? prevClose, open, high, low, volume;

  const StockSheetData({
    required this.symbol,
    required this.price,
    required this.changePct,
    this.company = '',
    this.prevClose,
    this.open,
    this.high,
    this.low,
    this.volume,
  });
}

Future<void> showStockActionSheet(
  BuildContext context, {
  required StockSheetData data,
  required VoidCallback onAddToBasket,
  VoidCallback? onChart,
  VoidCallback? onDetails,
  VoidCallback? onAskAi,
  VoidCallback? onAlert,
  VoidCallback? onToggleWatchlist,
  bool isWatchlisted = false,

  /// Watchlist page: removing an item makes the row vanish, so close the sheet.
  bool closeAfterWatchlistToggle = false,
  bool inBasket = false,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _StockActionSheet(
      data: data,
      onAddToBasket: onAddToBasket,
      onChart: onChart,
      onDetails: onDetails,
      onAskAi: onAskAi,
      onAlert: onAlert,
      onToggleWatchlist: onToggleWatchlist,
      isWatchlisted: isWatchlisted,
      closeAfterWatchlistToggle: closeAfterWatchlistToggle,
      inBasket: inBasket,
    ),
  );
}

// ───────────────────────── palette (matches Search page) ─────────────────────────
class _P {
  static bool _dk(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  static Color bg(BuildContext c) =>
      _dk(c) ? const Color(0xFF0C0E14) : const Color(0xFFF4F5F9);
  static Color card(BuildContext c) =>
      _dk(c) ? const Color(0xFF161A24) : Colors.white;
  static Color soft(BuildContext c) =>
      _dk(c) ? const Color(0xFF1D2230) : const Color(0xFFEEF0F6);
  static Color line(BuildContext c) =>
      _dk(c) ? const Color(0xFF262C3E) : const Color(0xFFE3E6EF);
  static Color ink(BuildContext c) =>
      _dk(c) ? const Color(0xFFF1F3FF) : const Color(0xFF12141F);
  static Color ink2(BuildContext c) =>
      _dk(c) ? const Color(0xFF8D97B5) : const Color(0xFF666F8C);
  static Color ink3(BuildContext c) =>
      _dk(c) ? const Color(0xFF4C5576) : const Color(0xFF9CA4BE);

  static const accent = Color(0xFF3B72F6);
  static const up = Color(0xFF00C896);
  static const down = Color(0xFFEF4565);
  static const bell = Color(0xFF4EA8DE);
  static const mark = Color(0xFFFF6B35);
  static const ai = Color(0xFF8B5CF6);

  static Color tint(Color c, BuildContext ctx) =>
      c.withOpacity(_dk(ctx) ? 0.14 : 0.10);
}

// ───────────────────────── formatting ─────────────────────────
/// ₹1,23,456.70 (Indian grouping)
String _money(double v) {
  final neg = v < 0;
  final p = v.abs().toStringAsFixed(2).split('.');
  var i = p[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}₹$i.${p[1]}';
}

String _moneyOrDash(double? v) => v == null || v <= 0 ? '–' : _money(v);

String _shares(double? v) {
  if (v == null || v <= 0) return '–';
  if (v >= 10000000) return '${(v / 10000000).toStringAsFixed(2)} Cr';
  if (v >= 100000) return '${(v / 100000).toStringAsFixed(2)} L';
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)} K';
  return v.toStringAsFixed(0);
}

// ───────────────────────── sheet ─────────────────────────
class _StockActionSheet extends StatefulWidget {
  final StockSheetData data;
  final VoidCallback onAddToBasket;
  final VoidCallback? onChart, onDetails, onAskAi, onAlert, onToggleWatchlist;
  final bool isWatchlisted, closeAfterWatchlistToggle, inBasket;

  const _StockActionSheet({
    required this.data,
    required this.onAddToBasket,
    required this.onChart,
    required this.onDetails,
    required this.onAskAi,
    required this.onAlert,
    required this.onToggleWatchlist,
    required this.isWatchlisted,
    required this.closeAfterWatchlistToggle,
    required this.inBasket,
  });

  @override
  State<_StockActionSheet> createState() => _StockActionSheetState();
}

class _StockActionSheetState extends State<_StockActionSheet> {
  late bool _fav = widget.isWatchlisted;
  bool _factsOpen = false;

  /// Close the sheet, then run the action with the caller's context.
  void _go(VoidCallback? cb) {
    if (cb == null) return;
    HapticFeedback.selectionClick();
    Navigator.pop(context);
    cb();
  }

  void _toggleWatch() {
    HapticFeedback.selectionClick();
    widget.onToggleWatchlist?.call();
    if (widget.closeAfterWatchlistToggle) {
      Navigator.pop(context);
    } else {
      setState(() => _fav = !_fav);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final pct = d.changePct;
    final pos = pct >= 0;
    final color = pct == 0 ? _P.ink2(context) : (pos ? _P.up : _P.down);
    final mood =
        pct > 0 ? 'Rising today' : (pct < 0 ? 'Falling today' : 'Flat today');
    final prev = d.prevClose;
    final change = (prev != null && prev > 0)
        ? '${d.price >= prev ? 'Up' : 'Down'} ${_money((d.price - prev).abs())} (${pct.abs().toStringAsFixed(2)}%) since yesterday’s close'
        : '${pct >= 0 ? 'Up' : 'Down'} ${pct.abs().toStringAsFixed(2)}% since yesterday’s close';
    final showCompany = d.company.trim().isNotEmpty &&
        d.company.trim().toUpperCase() != d.symbol.toUpperCase();
    final hasRange =
        d.low != null && d.high != null && d.high! > 0 && d.low! > 0;

    final chips = <Widget>[
      if (widget.onChart != null)
        _Chip(
          icon: Icons.candlestick_chart_rounded,
          label: 'Live Chart',
          color: _P.accent,
          onTap: () => _go(widget.onChart),
        ),
      if (widget.onAskAi != null)
        _Chip(
          icon: Icons.auto_awesome_rounded,
          label: 'Ask AI',
          color: _P.ai,
          onTap: () => _go(widget.onAskAi),
        ),
      if (widget.onAlert != null)
        _Chip(
          icon: Icons.notifications_active_outlined,
          label: 'Alert me',
          color: _P.bell,
          onTap: () => _go(widget.onAlert),
        ),
    ];

    return Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      decoration: BoxDecoration(
        color: _P.bg(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: _P.line(context))),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // drag handle
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
                color: _P.line(context),
                borderRadius: BorderRadius.circular(2)),
          ),
        ),

        // ── Header (fixed) ──
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 14, 0),
          child: Column(children: [
            Row(children: [
              _SheetLogo(symbol: d.symbol, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d.symbol,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: _P.ink(context),
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5)),
                    if (showCompany)
                      Text(d.company,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: _P.ink2(context), fontSize: 12.5)),
                  ],
                ),
              ),
              if (widget.onToggleWatchlist != null) ...[
                _WatchPill(active: _fav, onTap: _toggleWatch),
                const SizedBox(width: 8),
              ],
              _IconBtn(
                icon: Icons.close_rounded,
                color: _P.ink(context),
                tooltip: 'Close',
                onTap: () => Navigator.pop(context),
              ),
            ]),
            if (widget.onToggleWatchlist != null) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _WatchHint(active: _fav),
              ),
            ],
          ]),
        ),

        // ── Scrollable body ──
        Flexible(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Price card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _P.card(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: _P.line(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Text('Price right now',
                            style: TextStyle(
                                color: _P.ink2(context),
                                fontSize: 12,
                                fontWeight: FontWeight.w600)),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: pct == 0
                                ? _P.soft(context)
                                : _P.tint(color, context),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(
                                pct == 0
                                    ? Icons.remove_rounded
                                    : (pos
                                        ? Icons.trending_up_rounded
                                        : Icons.trending_down_rounded),
                                size: 14,
                                color: color),
                            const SizedBox(width: 4),
                            Text(mood,
                                style: TextStyle(
                                    color: color,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800)),
                          ]),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: d.price * 0.97, end: d.price),
                        duration: const Duration(milliseconds: 650),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, __) => Text(_money(v),
                            style: TextStyle(
                                color: _P.ink(context),
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -1,
                                height: 1.1)),
                      ),
                      const SizedBox(height: 6),
                      Text(change,
                          style: TextStyle(
                              color: color,
                              fontSize: 12.5,
                              height: 1.35,
                              fontWeight: FontWeight.w600)),
                      if (hasRange) ...[
                        const SizedBox(height: 18),
                        _DayRange(low: d.low!, high: d.high!, price: d.price),
                      ],
                    ],
                  ),
                ),

                // Quick tools (small, clearly secondary)
                if (chips.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: chips),
                ],

                // Numbers explained (collapsed by default)
                const SizedBox(height: 12),
                _numbers(context),
              ],
            ),
          ),
        ),

        // ── Footer: the two CTAs (always visible) ──
        Container(
          padding: EdgeInsets.fromLTRB(
              18, 12, 18, MediaQuery.of(context).padding.bottom + 14),
          decoration: BoxDecoration(
            color: _P.bg(context),
            border: Border(top: BorderSide(color: _P.line(context))),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _MainCta(
              inBasket: widget.inBasket,
              onTap: () => _go(widget.onAddToBasket),
            ),
            if (widget.onDetails != null) ...[
              const SizedBox(height: 10),
              _DetailsCta(onTap: () => _go(widget.onDetails)),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _numbers(BuildContext context) {
    final d = widget.data;
    return Container(
      decoration: BoxDecoration(
        color: _P.card(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _P.line(context)),
      ),
      child: Column(children: [
        _Press(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _factsOpen = !_factsOpen);
          },
          scale: 0.99,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Icon(Icons.info_outline_rounded,
                  size: 18, color: _P.ink2(context)),
              const SizedBox(width: 10),
              Expanded(
                child: Text("Today's numbers, explained",
                    style: TextStyle(
                        color: _P.ink(context),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700)),
              ),
              AnimatedRotation(
                turns: _factsOpen ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(Icons.keyboard_arrow_down_rounded,
                    color: _P.ink2(context)),
              ),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _factsOpen
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                  child: Column(children: [
                    if (d.open != null)
                      _Fact('Opened at', 'Price when the market opened today',
                          _moneyOrDash(d.open)),
                    if (d.prevClose != null)
                      _Fact(
                          'Yesterday closed at',
                          'Price at the end of the last trading day',
                          _moneyOrDash(d.prevClose)),
                    _Fact("Today's lowest", 'Cheapest price so far today',
                        _moneyOrDash(d.low),
                        color: _P.down),
                    _Fact(
                        "Today's highest",
                        'Most expensive price so far today',
                        _moneyOrDash(d.high),
                        color: _P.up),
                    _Fact(
                        'Shares traded',
                        'How many shares changed hands today (L = lakh, Cr = crore)',
                        _shares(d.volume),
                        last: true),
                  ]),
                )
              : const SizedBox(width: double.infinity),
        ),
      ]),
    );
  }
}

// ───────────────────────── press feedback ─────────────────────────
/// Subtle scale-down on touch so every tappable thing feels responsive.
class _Press extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double scale;
  const _Press({required this.child, required this.onTap, this.scale = 0.97});

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? widget.scale : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

// ───────────────────────── CTAs ─────────────────────────
/// CTA #1 — the one thing we want most people to do.
class _MainCta extends StatelessWidget {
  final bool inBasket;
  final VoidCallback onTap;
  const _MainCta({required this.inBasket, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _Press(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: _P.accent,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: _P.accent.withOpacity(0.30),
                blurRadius: 16,
                offset: const Offset(0, 5)),
          ],
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
                inBasket ? Icons.sync_rounded : Icons.add_shopping_cart_rounded,
                size: 20,
                color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    inBasket
                        ? 'Update in virtual basket'
                        : 'Add to virtual basket',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w800)),
                Text('Practice only · no real money',
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.8), fontSize: 11.5)),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_rounded,
              size: 18, color: Colors.white),
        ]),
      ),
    );
  }
}

/// CTA #2 — "know the business first". Full width, own icon, hint line and
/// arrow, so it reads as a real action rather than a footer link.
class _DetailsCta extends StatelessWidget {
  final VoidCallback onTap;
  const _DetailsCta({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _Press(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: _P.tint(_P.accent, context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _P.accent.withOpacity(0.35)),
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _P.accent.withOpacity(0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child:
                const Icon(Icons.analytics_rounded, size: 20, color: _P.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('See company details',
                    style: TextStyle(
                        color: _P.accent,
                        fontSize: 15,
                        fontWeight: FontWeight.w800)),
                Text('Know the business before you trade',
                    style: TextStyle(color: _P.ink2(context), fontSize: 11.5)),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_rounded, size: 18, color: _P.accent),
        ]),
      ),
    );
  }
}

// ───────────────────────── small pieces ─────────────────────────
/// Secondary quick tool (Chart / Ask AI / Alert me).
class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _Chip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => _Press(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: color.withOpacity(0.28)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    color: color, fontSize: 12.5, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
}

/// Labeled watchlist toggle: outlined when off, filled when on.
class _WatchPill extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;
  const _WatchPill({required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : _P.mark;
    return Semantics(
      button: true,
      label: active ? 'Remove from watchlist' : 'Add to watchlist',
      child: _Press(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: active ? _P.mark : _P.mark.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: active ? _P.mark : _P.mark.withOpacity(0.45)),
          ),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (c, a) =>
                    ScaleTransition(scale: a, child: c),
                child: Icon(
                  active ? Icons.bookmark_rounded : Icons.bookmark_add_outlined,
                  key: ValueKey(active),
                  size: 18,
                  color: fg,
                ),
              ),
              const SizedBox(width: 6),
              Text(active ? 'Watchlisted' : 'Watchlist',
                  style: TextStyle(
                      color: fg, fontSize: 12.5, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One-line helper under the header. Explains the watchlist button,
/// then confirms once the stock is saved.
class _WatchHint extends StatelessWidget {
  final bool active;
  const _WatchHint({required this.active});

  @override
  Widget build(BuildContext context) {
    final color = active ? _P.mark : _P.ink2(context);
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (c, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position:
                Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero)
                    .animate(a),
            child: c,
          ),
        ),
        child: Container(
          key: ValueKey(active),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: active ? _P.tint(_P.mark, context) : _P.soft(context),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(children: [
            Icon(
              active ? Icons.check_circle_rounded : Icons.info_outline_rounded,
              size: 16,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                active
                    ? 'Added to your watchlist. Tap the button above to remove it.'
                    : 'Add to your watchlist to keep this stock handy and check its price quickly.',
                style: TextStyle(
                    color: color,
                    fontSize: 12,
                    height: 1.35,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Square icon button for the header (close).
class _IconBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;
  const _IconBtn({
    required this.icon,
    required this.color,
    required this.onTap,
    required this.tooltip,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tooltip,
        child: _Press(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: active ? color.withOpacity(0.16) : _P.card(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: active ? color.withOpacity(0.55) : _P.line(context)),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Icon(icon, key: ValueKey(icon), size: 19, color: color),
            ),
          ),
        ),
      );
}

class _SheetLogo extends StatelessWidget {
  final String symbol;
  final double size;
  const _SheetLogo({required this.symbol, required this.size});

  @override
  Widget build(BuildContext context) {
    Widget letter() => Center(
          child: Text(symbol.isNotEmpty ? symbol[0] : '?',
              style: TextStyle(
                  color: _P.accent,
                  fontWeight: FontWeight.w800,
                  fontSize: size * 0.42)),
        );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: _P.soft(context),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: _P.line(context)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.26),
        child: CachedNetworkImage(
          imageUrl: '${Constants.OptionXiS3Loc}$symbol.png',
          fit: BoxFit.cover,
          placeholder: (_, __) => letter(),
          errorWidget: (_, __, ___) => letter(),
        ),
      ),
    );
  }
}

class _DayRange extends StatelessWidget {
  final double low, high, price;
  const _DayRange({required this.low, required this.high, required this.price});

  @override
  Widget build(BuildContext context) {
    final span = high - low;
    final pos = span <= 0 ? 0.5 : ((price - low) / span).clamp(0.0, 1.0);

    Widget end(String l, String v, CrossAxisAlignment a) => Column(
          crossAxisAlignment: a,
          children: [
            Text(l, style: TextStyle(color: _P.ink3(context), fontSize: 10.5)),
            Text(v,
                style: TextStyle(
                    color: _P.ink(context),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700)),
          ],
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text("Today's price range",
          style: TextStyle(
              color: _P.ink2(context),
              fontSize: 11.5,
              fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: pos.toDouble()),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (_, p, __) => LayoutBuilder(builder: (_, box) {
          final w = box.maxWidth;
          return SizedBox(
            height: 16,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.centerLeft,
              children: [
                Container(
                    height: 6,
                    decoration: BoxDecoration(
                        color: _P.soft(context),
                        borderRadius: BorderRadius.circular(3))),
                Container(
                    height: 6,
                    width: w * p,
                    decoration: BoxDecoration(
                        color: _P.accent.withOpacity(0.55),
                        borderRadius: BorderRadius.circular(3))),
                Positioned(
                  left: (w - 16) * p,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: _P.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: _P.card(context), width: 2.5),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
      const SizedBox(height: 8),
      Row(children: [
        end('Lowest', _money(low), CrossAxisAlignment.start),
        const Spacer(),
        end('Highest', _money(high), CrossAxisAlignment.end),
      ]),
    ]);
  }
}

class _Fact extends StatelessWidget {
  final String label, caption, value;
  final Color? color;
  final bool last;
  const _Fact(this.label, this.caption, this.value,
      {this.color, this.last = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border:
              last ? null : Border(bottom: BorderSide(color: _P.line(context))),
        ),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        color: _P.ink(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(caption,
                    style: TextStyle(
                        color: _P.ink3(context), fontSize: 10.5, height: 1.3)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(value,
              style: TextStyle(
                  color: color ?? _P.ink(context),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800)),
        ]),
      );
}
