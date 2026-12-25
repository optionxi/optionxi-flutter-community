import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ─────────────────────────────────────────────
// Model (unchanged)
// ─────────────────────────────────────────────
class Screener {
  final String id;
  final String name;
  final String timeframe;
  final int signalCount;
  final DateTime? lastUpdate;
  final String? description;
  final List<String> criteria;
  final String category; // 'bullish' | 'bearish'

  Screener({
    required this.id,
    required this.name,
    required this.timeframe,
    required this.signalCount,
    this.lastUpdate,
    this.description,
    required this.criteria,
    required this.category,
  });

  factory Screener.fromJson(Map<String, dynamic> json) {
    return Screener(
      id: json['id'].toString(),
      name: json['name'] ?? '',
      timeframe: json['timeframe'] ?? 'daily',
      signalCount: json['signal_count'] ?? 0,
      lastUpdate: json['last_update'] != null
          ? DateTime.parse(json['last_update'])
          : null,
      description: json['description'],
      criteria:
          json['criteria'] != null ? List<String>.from(json['criteria']) : [],
      category: json['category'] ?? 'bullish',
    );
  }

  String get timeAgo {
    if (lastUpdate == null) return 'Unknown';
    final difference = DateTime.now().difference(lastUpdate!);
    if (difference.inDays > 0) return '${difference.inDays}d ago';
    if (difference.inHours > 0) return '${difference.inHours}h ago';
    if (difference.inMinutes > 0) return '${difference.inMinutes}m ago';
    return 'Just now';
  }

  bool get isFresh {
    if (lastUpdate == null) return false;
    return DateTime.now().difference(lastUpdate!).inHours < 24;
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

class ScreenerShimmerLoader extends StatelessWidget {
  const ScreenerShimmerLoader({Key? key}) : super(key: key);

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
                      bar(180, 13),
                      const SizedBox(height: 8),
                      bar(110, 10),
                    ],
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

// ─────────────────────────────────────────────
// Section
// ─────────────────────────────────────────────
class StockScannersWidget extends StatefulWidget {
  final String stockName;

  const StockScannersWidget({
    Key? key,
    required this.stockName,
  }) : super(key: key);

  @override
  State<StockScannersWidget> createState() => _StockScannersWidgetState();
}

class _StockScannersWidgetState extends State<StockScannersWidget> {
  static const int _previewCount = 3;

  List<Screener> _positive = [];
  List<Screener> _negative = [];
  bool _loading = true;
  String? _error;

  bool _showPositive = true;
  bool _showAll = false;
  final Set<String> _expanded = {};

  @override
  void initState() {
    super.initState();
    if (widget.stockName.isNotEmpty) {
      _load();
    } else {
      _loading = false;
    }
  }

  static int _rank(String timeframe) {
    switch (timeframe.toLowerCase()) {
      case 'daily':
        return 0;
      case 'weekly':
        return 1;
      case 'monthly':
        return 2;
      default:
        return 3;
    }
  }

  // One lookup for which scans include this stock, one for their details.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final client = Supabase.instance.client;
      final symbol = widget.stockName.trim().toUpperCase();

      final hits = await client
          .from('screener_results')
          .select('screener_id')
          .or('stckname.ilike.%:$symbol-%,'
              'stckname.ilike.%:$symbol%,'
              'stckname.eq.$symbol')
          .order('scan_date', ascending: false);

      final ids = hits.map((item) => item['screener_id']).toSet().toList();

      var all = <Screener>[];
      if (ids.isNotEmpty) {
        final rows = await client
            .from('screener_names')
            .select(
                'id, name, timeframe, signal_count, last_update, description, criteria, category')
            .inFilter('id', ids);
        all = rows.map((d) => Screener.fromJson(d)).toList();
      }

      all.sort((a, b) {
        final byFrame = _rank(a.timeframe).compareTo(_rank(b.timeframe));
        if (byFrame != 0) return byFrame;
        final au = a.lastUpdate ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bu = b.lastUpdate ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bu.compareTo(au);
      });

      if (!mounted) return;
      setState(() {
        _positive = all.where((s) => s.category == 'bullish').toList();
        _negative = all.where((s) => s.category == 'bearish').toList();
        // Land on the side that actually has something to show.
        if (_positive.isEmpty && _negative.isNotEmpty) _showPositive = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _cap(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  // ── Pieces ───────────────────────────────────────────────────────────────

  Widget _toggle(_T t) {
    Widget pill(String label, int count, bool selected, Color color,
        VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 38,
            decoration: BoxDecoration(
              color: selected ? t.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: selected ? color.withOpacity(0.5) : Colors.transparent,
              ),
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? t.text : t.sub,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: color.withOpacity(selected ? 0.15 : 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: t.subtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          pill('Positive', _positive.length, _showPositive, t.pos, () {
            setState(() {
              _showPositive = true;
              _showAll = false;
            });
          }),
          pill('Negative', _negative.length, !_showPositive, t.neg, () {
            setState(() {
              _showPositive = false;
              _showAll = false;
            });
          }),
        ],
      ),
    );
  }

  Widget _row(Screener s, bool positive, _T t) {
    final color = positive ? t.pos : t.neg;
    final open = _expanded.contains(s.id);

    return Column(
      children: [
        InkWell(
          onTap: () => setState(() {
            if (open) {
              _expanded.remove(s.id);
            } else {
              _expanded.add(s.id);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    positive
                        ? Icons.trending_up_rounded
                        : Icons.trending_down_rounded,
                    size: 18,
                    color: color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: t.text,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: t.subtle,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              _cap(s.timeframe),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: t.sub,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (s.isFresh)
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: BoxDecoration(
                                color: t.pos,
                                shape: BoxShape.circle,
                              ),
                            ),
                          Text(
                            'Updated ${s.timeAgo}',
                            style: TextStyle(fontSize: 11.5, color: t.muted),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(Icons.keyboard_arrow_down_rounded,
                      size: 22, color: t.muted),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: open
              ? _details(s, color, t)
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _details(Screener s, Color color, _T t) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(64, 0, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (s.description != null && s.description!.isNotEmpty) ...[
            Text(
              s.description!,
              style: TextStyle(fontSize: 12.5, height: 1.45, color: t.sub),
            ),
            const SizedBox(height: 10),
          ],
          if (s.criteria.isNotEmpty) ...[
            Text(
              'What this scan checks',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: t.text,
              ),
            ),
            const SizedBox(height: 6),
            for (final c in s.criteria)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2, right: 8),
                      child: Icon(Icons.check_rounded, size: 14, color: color),
                    ),
                    Expanded(
                      child: Text(
                        c,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: t.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _empty(bool positive, _T t) {
    final side = positive ? 'positive' : 'negative';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: t.subtle, shape: BoxShape.circle),
            child: Icon(
              positive
                  ? Icons.trending_up_rounded
                  : Icons.trending_down_rounded,
              size: 24,
              color: t.muted,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'No $side scans right now',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: t.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "This stock isn't showing up in any $side scans today. That usually just means nothing stands out.",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.45, color: t.sub),
          ),
        ],
      ),
    );
  }

  Widget _errorView(_T t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: t.subtle, shape: BoxShape.circle),
            child: Icon(Icons.cloud_off_rounded, size: 24, color: t.muted),
          ),
          const SizedBox(height: 14),
          Text(
            "Couldn't load scans",
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: t.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Check your connection and try again.',
            style: TextStyle(fontSize: 13, color: t.sub),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _load,
            style: OutlinedButton.styleFrom(
              foregroundColor: t.accent,
              side: BorderSide(color: t.border),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            child: const Text(
              'Try again',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(_T t) {
    final items = _showPositive ? _positive : _negative;
    if (items.isEmpty) return _empty(_showPositive, t);

    final visible = _showAll ? items : items.take(_previewCount).toList();
    final hidden = items.length - visible.length;

    return Column(
      children: [
        const SizedBox(height: 4),
        for (int i = 0; i < visible.length; i++) ...[
          _row(visible[i], _showPositive, t),
          if (i != visible.length - 1)
            Divider(
              height: 1,
              thickness: 1,
              indent: 16,
              endIndent: 16,
              color: t.border,
            ),
        ],
        if (items.length > _previewCount)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                onPressed: () => setState(() => _showAll = !_showAll),
                style: OutlinedButton.styleFrom(
                  foregroundColor: t.accent,
                  side: BorderSide(color: t.border),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(
                  _showAll ? 'Show less' : 'Show $hidden more',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
              ),
            ),
          )
        else
          const SizedBox(height: 8),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = _T.of(context);

    Widget content;
    if (_loading) {
      content = const Padding(
        padding: EdgeInsets.only(top: 8, bottom: 8),
        child: ScreenerShimmerLoader(),
      );
    } else if (_error != null) {
      content = _errorView(t);
    } else if (_positive.isEmpty && _negative.isEmpty) {
      content = Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration:
                  BoxDecoration(color: t.subtle, shape: BoxShape.circle),
              child: Icon(Icons.search_off_rounded, size: 24, color: t.muted),
            ),
            const SizedBox(height: 14),
            Text(
              'Not in any scans today',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: t.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              "Nothing stands out for this stock right now. Check back later.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.45, color: t.sub),
            ),
          ],
        ),
      );
    } else {
      content = Column(
        children: [
          _toggle(t),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: KeyedSubtree(
              key: ValueKey('$_showPositive-$_showAll'),
              child: _list(t),
            ),
          ),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Trader scans',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: t.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Ready-made filters this stock currently passes',
                  style: TextStyle(fontSize: 12.5, color: t.sub),
                ),
              ],
            ),
          ),
          content,
        ],
      ),
    );
  }
}
