import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:optionxi/Helpers/constants.dart';

// ═════════════════════════════════════════════════════════════════════════════
// Design tokens
// ═════════════════════════════════════════════════════════════════════════════
class _C {
  final bool dark;
  const _C(this.dark);
  factory _C.of(BuildContext c) =>
      _C(Theme.of(c).brightness == Brightness.dark);

  Color get bg => dark ? const Color(0xFF0B0E14) : const Color(0xFFF5F6F8);
  Color get surface => dark ? const Color(0xFF131822) : Colors.white;
  Color get raised => dark ? const Color(0xFF1A2130) : const Color(0xFFEEF0F4);
  Color get line => dark ? const Color(0xFF1F2633) : const Color(0xFFE6E8EC);
  Color get text => dark ? const Color(0xFFEDF0F5) : const Color(0xFF12161D);
  Color get sub => dark ? const Color(0xFF8A94A6) : const Color(0xFF6B7385);
  Color get up => dark ? const Color(0xFF2FD07F) : const Color(0xFF0E9F5B);
  Color get down => dark ? const Color(0xFFFF6B6F) : const Color(0xFFDC3B42);
  Color get accent => dark ? const Color(0xFF8C9AFF) : const Color(0xFF3D4DDB);
  Color tone(bool isUp) => isUp ? up : down;
}

TextStyle _num(Color color, double size, [FontWeight w = FontWeight.w700]) =>
    TextStyle(
      fontSize: size,
      fontWeight: w,
      color: color,
      letterSpacing: -0.2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

final NumberFormat _inr =
    NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

String _compact(double v) {
  if (v >= 1e7) return '${(v / 1e7).toStringAsFixed(2)} Cr';
  if (v >= 1e5) return '${(v / 1e5).toStringAsFixed(2)} L';
  if (v >= 1e3) return '${(v / 1e3).toStringAsFixed(1)}K';
  return v.toStringAsFixed(0);
}

String _signedPct(double v) =>
    '${v >= 0 ? '+' : '−'}${v.abs().toStringAsFixed(2)}%';

Color _sectorColor(String sec) {
  const map = {
    'Information Technology': Color(0xFF6366F1),
    'Oil & Gas': Color(0xFFF59E0B),
    'Banking & Finance': Color(0xFF3B82F6),
    'NBFC': Color(0xFF8B5CF6),
    'Pharmaceuticals': Color(0xFF10B981),
    'Automobiles': Color(0xFFF97316),
    'FMCG': Color(0xFFEC4899),
    'Metals': Color(0xFF64748B),
    'Power': Color(0xFFEAB308),
    'Telecom': Color(0xFF06B6D4),
  };
  return map[sec] ?? const Color(0xFF94A3B8);
}

// ═════════════════════════════════════════════════════════════════════════════
// Model
// ═════════════════════════════════════════════════════════════════════════════
class TopGainerLoserData {
  final String stckname;
  final double close;
  final double open;
  final double high;
  final double low;
  final double vol;
  final double vol2;
  final double vol3;
  final double vol4;
  final double vol5;
  final double pcnt;
  final String sec;
  final double pc;
  final double pc2;
  final double pc3;
  final double pc4;
  final double pc5;
  final double pc6;
  final double pc7;
  final String fname;
  final double max52;
  final double min52;

  TopGainerLoserData({
    required this.stckname,
    required this.close,
    required this.open,
    required this.high,
    required this.low,
    required this.vol,
    required this.vol2,
    required this.vol3,
    required this.vol4,
    required this.vol5,
    required this.pcnt,
    required this.sec,
    required this.pc,
    required this.pc2,
    required this.pc3,
    required this.pc4,
    required this.pc5,
    required this.pc6,
    required this.pc7,
    required this.fname,
    required this.max52,
    required this.min52,
  });

  factory TopGainerLoserData.fromJson(Map<String, dynamic> json) {
    double d(String k) => (json[k] ?? 0).toDouble();
    return TopGainerLoserData(
      stckname: json['stckname'] ?? '',
      close: d('close'),
      open: d('open'),
      high: d('high'),
      low: d('low'),
      vol: d('vol'),
      vol2: d('vol2'),
      vol3: d('vol3'),
      vol4: d('vol4'),
      vol5: d('vol5'),
      pcnt: d('pcnt'),
      sec: json['sec'] ?? '',
      pc: d('pc'),
      pc2: d('pc2'),
      pc3: d('pc3'),
      pc4: d('pc4'),
      pc5: d('pc5'),
      pc6: d('pc6'),
      pc7: d('pc7'),
      fname: json['fname'] ?? '',
      max52: d('max52'),
      min52: d('min52'),
    );
  }

  /// Oldest → newest.
  List<double> get closePrices => [pc7, pc6, pc5, pc4, pc3, pc2, pc, close];
  double get averageVolume => (vol + vol2 + vol3 + vol4 + vol5) / 5;

  /// Today's volume vs the previous four sessions. Null if no history.
  double? get volumeRatio {
    final usual = (vol2 + vol3 + vol4 + vol5) / 4;
    return usual > 0 ? vol / usual : null;
  }

  double get changeAmount => pc > 0 ? close - pc : 0;

  String get symbol {
    try {
      return stckname.split('-')[0].split(':')[1];
    } catch (_) {
      return stckname;
    }
  }

  String get name => fname.isNotEmpty ? fname : symbol;
}

// ═════════════════════════════════════════════════════════════════════════════
// Service
// ═════════════════════════════════════════════════════════════════════════════
class StockDataService {
  final SupabaseClient _supabase = Supabase.instance.client;

  Future<List<TopGainerLoserData>> _load(
      String table, String orderBy, bool asc) async {
    final res =
        await _supabase.from(table).select().order(orderBy, ascending: asc);
    return (res as List).map((r) => TopGainerLoserData.fromJson(r)).toList();
  }

  Future<List<TopGainerLoserData>> fetchTopGainers(String category) {
    final t = switch (category.toLowerCase()) {
      'nifty50' => 'top_gainers_nifty50',
      'nifty200' => 'top_gainers_nifty200',
      _ => 'top_gainers_all',
    };
    return _load(t, 'pcnt', false);
  }

  Future<List<TopGainerLoserData>> fetchTopLosers(String category) {
    final t = switch (category.toLowerCase()) {
      'nifty50' => 'top_losers_nifty50',
      'nifty200' => 'top_losers_nifty200',
      _ => 'top_losers_all',
    };
    return _load(t, 'pcnt', true);
  }

  Future<List<TopGainerLoserData>> fetchTopVolume(String category) {
    final t = switch (category.toLowerCase()) {
      'nifty50' => 'top_volume_nifty50',
      'nifty200' => 'top_volume_nifty200',
      _ => 'top_volume_all',
    };
    return _load(t, 'vol', false);
  }
}

enum StockMarketTab { topGainers, topLosers, topVolume }

// ═════════════════════════════════════════════════════════════════════════════
// Page
// ═════════════════════════════════════════════════════════════════════════════
class TopGainersLosersPage extends StatefulWidget {
  final StockMarketTab? initialTab;
  const TopGainersLosersPage({Key? key, this.initialTab}) : super(key: key);

  @override
  State<TopGainersLosersPage> createState() => _TopGainersLosersPageState();
}

class _TopGainersLosersPageState extends State<TopGainersLosersPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;
  final _service = StockDataService();
  final _searchCtrl = TextEditingController();
  String _scope = 'all';
  String _query = '';
  bool _searching = false;

  static const _captions = [
    'Stocks that rose the most today',
    'Stocks that fell the most today',
    'Stocks with the most shares bought and sold today',
  ];

  @override
  void initState() {
    super.initState();
    _tab = TabController(
        length: 3, vsync: this, initialIndex: widget.initialTab?.index ?? 0);
  }

  @override
  void dispose() {
    _tab.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _searchCtrl.clear();
        _query = '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    final today = DateFormat('EEE, d MMM').format(DateTime.now());

    return Scaffold(
      backgroundColor: c.bg,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Get.back(),
                        icon: Icon(Icons.arrow_back_rounded, color: c.text),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Market movers',
                                style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                    color: c.text)),
                            Text('$today · NSE',
                                style: TextStyle(fontSize: 12, color: c.sub)),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _toggleSearch,
                        icon: Icon(
                            _searching
                                ? Icons.close_rounded
                                : Icons.search_rounded,
                            color: c.text),
                      ),
                    ],
                  ),
                ),

                // Search
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: _searching
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: TextField(
                            controller: _searchCtrl,
                            autofocus: true,
                            onChanged: (v) => setState(() => _query = v.trim()),
                            style: TextStyle(color: c.text, fontSize: 15),
                            decoration: InputDecoration(
                              hintText: 'Search by company name or symbol',
                              hintStyle: TextStyle(color: c.sub),
                              prefixIcon: Icon(Icons.search_rounded,
                                  color: c.sub, size: 20),
                              filled: true,
                              fillColor: c.surface,
                              contentPadding:
                                  const EdgeInsets.symmetric(vertical: 0),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: c.line),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: c.accent),
                              ),
                            ),
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),

                const SizedBox(height: 14),

                // Segmented control
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _Segmented(controller: _tab),
                ),

                // Plain-language caption
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: AnimatedBuilder(
                    animation: _tab.animation!,
                    builder: (_, __) => Text(
                      _captions[_tab.animation!.value.round().clamp(0, 2)],
                      style: TextStyle(fontSize: 13, color: c.sub),
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                // Scope chips
                SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final o in const [
                        ('all', 'All stocks'),
                        ('nifty50', 'Top 50 companies'),
                        ('nifty200', 'Top 200 companies'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _Chip(
                            label: o.$2,
                            selected: _scope == o.$1,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _scope = o.$1);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),

          // Lists
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [
                for (final t in StockMarketTab.values)
                  _MoverList(
                    tab: t,
                    scope: _scope,
                    query: _query,
                    service: _service,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Segmented control ───────────────────────────────────────────────────────
class _Segmented extends StatelessWidget {
  final TabController controller;
  const _Segmented({required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    final items = [
      ('Gainers', Icons.north_east_rounded, c.up),
      ('Losers', Icons.south_east_rounded, c.down),
      ('Most traded', Icons.swap_vert_rounded, c.accent),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.line),
      ),
      child: AnimatedBuilder(
        animation: controller.animation!,
        builder: (_, __) {
          final idx = controller.animation!.value.round();
          return Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      controller.animateTo(i);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: 40,
                      decoration: BoxDecoration(
                        color: idx == i
                            ? items[i].$3.withOpacity(0.14)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(items[i].$2,
                              size: 16, color: idx == i ? items[i].$3 : c.sub),
                          const SizedBox(width: 5),
                          Text(
                            items[i].$1,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: idx == i ? items[i].$3 : c.sub,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Chip(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c.text : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? c.text : c.line),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? c.bg : c.sub,
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// List (fetch + render)
// ═════════════════════════════════════════════════════════════════════════════
class _MoverList extends StatefulWidget {
  final StockMarketTab tab;
  final String scope;
  final String query;
  final StockDataService service;

  const _MoverList({
    required this.tab,
    required this.scope,
    required this.query,
    required this.service,
  });

  @override
  State<_MoverList> createState() => _MoverListState();
}

class _MoverListState extends State<_MoverList>
    with AutomaticKeepAliveClientMixin {
  List<TopGainerLoserData> _data = [];
  bool _loading = true;
  bool _failed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(covariant _MoverList old) {
    super.didUpdateWidget(old);
    if (old.scope != widget.scope) _fetch();
  }

  Future<List<TopGainerLoserData>> _call() => switch (widget.tab) {
        StockMarketTab.topGainers =>
          widget.service.fetchTopGainers(widget.scope),
        StockMarketTab.topLosers => widget.service.fetchTopLosers(widget.scope),
        StockMarketTab.topVolume => widget.service.fetchTopVolume(widget.scope),
      };

  Future<void> _fetch({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final d = await _call();
      if (!mounted) return;
      setState(() {
        _data = d;
        _failed = false;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  List<TopGainerLoserData> get _filtered {
    final q = widget.query.toLowerCase();
    if (q.isEmpty) return _data;
    return _data
        .where((s) =>
            s.symbol.toLowerCase().contains(q) ||
            s.name.toLowerCase().contains(q))
        .toList();
  }

  void _open(TopGainerLoserData s) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DetailSheet(stock: s),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = _C.of(context);

    if (_loading) {
      return ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        itemCount: 8,
        itemBuilder: (_, __) => const _SkeletonRow(),
      );
    }

    final items = _filtered;
    final Widget body;

    if (_failed) {
      body = _Message(
        icon: Icons.wifi_off_rounded,
        title: "Couldn't load stocks",
        sub: 'Check your connection, then try again.',
        action: 'Try again',
        onAction: _fetch,
      );
    } else if (items.isEmpty) {
      body = widget.query.isNotEmpty
          ? _Message(
              icon: Icons.search_off_rounded,
              title: 'No match for "${widget.query}"',
              sub: 'Check the spelling or try a shorter name.',
            )
          : const _Message(
              icon: Icons.inbox_outlined,
              title: 'No stocks to show yet',
              sub: 'Pull down to refresh.',
            );
    } else {
      return RefreshIndicator(
        color: c.accent,
        onRefresh: () => _fetch(silent: true),
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          itemCount: items.length,
          itemBuilder: (_, i) => _MoverRow(
            stock: items[i],
            tab: widget.tab,
            onTap: () => _open(items[i]),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: c.accent,
      onRefresh: () => _fetch(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [SizedBox(height: 360, child: body)],
      ),
    );
  }
}

// ─── Row ─────────────────────────────────────────────────────────────────────
class _MoverRow extends StatelessWidget {
  final TopGainerLoserData stock;
  final StockMarketTab tab;
  final VoidCallback onTap;

  const _MoverRow(
      {required this.stock, required this.tab, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    final s = stock;
    final isUp = s.pcnt >= 0;
    final tone = c.tone(isUp);

    String subtitle = s.name;
    if (tab == StockMarketTab.topVolume) {
      final r = s.volumeRatio;
      subtitle = '${_compact(s.vol)} traded'
          '${r != null && r >= 1.5 ? ' · ${r.toStringAsFixed(1)}× usual' : ''}';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _Logo(stock: s, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.symbol,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                              color: c.text)),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: c.sub)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 52,
                  height: 26,
                  child: CustomPaint(
                    painter: _SparkPainter(
                        values: s.closePrices, color: tone, stroke: 1.6),
                  ),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_inr.format(s.close), style: _num(c.text, 14.5)),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: tone.withOpacity(0.13),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(_signedPct(s.pcnt), style: _num(tone, 12)),
                    ),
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

// ─── Logo ────────────────────────────────────────────────────────────────────
class _Logo extends StatelessWidget {
  final TopGainerLoserData stock;
  final double size;
  const _Logo({required this.stock, required this.size});

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    final sec = _sectorColor(stock.sec);
    final sym = stock.symbol;
    final initial = Center(
      child: Text(
        sym.isNotEmpty ? sym[0] : '?',
        style: TextStyle(
            fontSize: size * 0.4, fontWeight: FontWeight.w800, color: sec),
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.dark ? sec.withOpacity(0.14) : sec.withOpacity(0.1),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.3),
        child: CachedNetworkImage(
          imageUrl: '${Constants.OptionXiS3Loc}$sym.png',
          fit: BoxFit.contain,
          placeholder: (_, __) => initial,
          errorWidget: (_, __, ___) => initial,
        ),
      ),
    );
  }
}

// ─── Skeleton ────────────────────────────────────────────────────────────────
class _SkeletonRow extends StatefulWidget {
  const _SkeletonRow();

  @override
  State<_SkeletonRow> createState() => _SkeletonRowState();
}

class _SkeletonRowState extends State<_SkeletonRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    Widget bar(double w, double h, [double r = 6]) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
            color: c.raised, borderRadius: BorderRadius.circular(r)));

    return FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(_ctrl),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.line),
        ),
        child: Row(
          children: [
            bar(44, 44, 13),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(80, 13),
                  const SizedBox(height: 8),
                  bar(130, 10)
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [bar(64, 13), const SizedBox(height: 8), bar(48, 16)],
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  final String? action;
  final VoidCallback? onAction;

  const _Message({
    required this.icon,
    required this.title,
    required this.sub,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 38, color: c.sub),
            const SizedBox(height: 14),
            Text(title,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700, color: c.text)),
            const SizedBox(height: 6),
            Text(sub,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: c.sub)),
            if (action != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: c.text,
                  foregroundColor: c.bg,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(action!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Detail sheet
// ═════════════════════════════════════════════════════════════════════════════
class _DetailSheet extends StatelessWidget {
  final TopGainerLoserData stock;
  const _DetailSheet({required this.stock});

  String get _insight {
    final s = stock;
    final parts = <String>[
      '${s.pcnt >= 0 ? 'Up' : 'Down'} ${s.pcnt.abs().toStringAsFixed(2)}% today.'
    ];
    final r = s.volumeRatio;
    if (r != null) {
      if (r >= 1.5) {
        parts.add(
            'Heavy trading: ${r.toStringAsFixed(1)}× its usual volume, so more people are watching it than normal.');
      } else if (r <= 0.6) {
        parts.add('Quieter than usual.');
      }
    }
    if (s.max52 > 0 && s.close >= s.max52 * 0.97) {
      parts.add('Close to its highest price in the past year.');
    } else if (s.min52 > 0 && s.close <= s.min52 * 1.03) {
      parts.add('Close to its lowest price in the past year.');
    }
    return parts.join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    final s = stock;
    final isUp = s.pcnt >= 0;
    final tone = c.tone(isUp);
    final prices = s.closePrices;
    final weekStart = prices.firstWhere((p) => p > 0, orElse: () => 0);
    final weekChg =
        weekStart > 0 ? (s.close - weekStart) / weekStart * 100 : null;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.92,
      maxChildSize: 0.96,
      minChildSize: 0.5,
      builder: (context, scroll) {
        return Container(
          decoration: BoxDecoration(
            color: c.bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(color: c.line),
          ),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  children: [
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 10, bottom: 16),
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                            color: c.line,
                            borderRadius: BorderRadius.circular(2)),
                      ),
                    ),

                    // Identity
                    Row(
                      children: [
                        _Logo(stock: s, size: 48),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.symbol,
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.4,
                                      color: c.text)),
                              Text(
                                  s.sec.isNotEmpty
                                      ? '${s.name} · ${s.sec}'
                                      : s.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      TextStyle(fontSize: 12.5, color: c.sub)),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: Icon(Icons.close_rounded, color: c.sub),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Price
                    Text(_inr.format(s.close),
                        style: _num(c.text, 34, FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(
                      '${s.pc > 0 ? '${s.changeAmount >= 0 ? '+' : '−'}${_inr.format(s.changeAmount.abs())}  ' : ''}'
                      '(${_signedPct(s.pcnt)}) today',
                      style: _num(tone, 15),
                    ),
                    const SizedBox(height: 12),
                    Text(_insight,
                        style: TextStyle(
                            fontSize: 14, height: 1.45, color: c.sub)),

                    const SizedBox(height: 20),

                    // 7-day chart
                    _Card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text('Last 7 trading days',
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: c.text)),
                              const Spacer(),
                              if (weekChg != null)
                                Text(_signedPct(weekChg),
                                    style: _num(c.tone(weekChg >= 0), 13)),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 110,
                            width: double.infinity,
                            child: CustomPaint(
                              painter: _SparkPainter(
                                  values: prices,
                                  color: tone,
                                  stroke: 2.2,
                                  fill: true),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(weekStart > 0 ? _inr.format(weekStart) : '—',
                                  style: _num(c.sub, 11, FontWeight.w600)),
                              Text(_inr.format(s.close),
                                  style: _num(c.sub, 11, FontWeight.w600)),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Ranges
                    _Card(
                      child: Column(
                        children: [
                          _RangeBar(
                            title: "Today's low to high",
                            low: s.low,
                            high: s.high,
                            value: s.close,
                            tone: tone,
                          ),
                          const SizedBox(height: 22),
                          _RangeBar(
                            title: "Past year's low to high",
                            low: s.min52,
                            high: s.max52,
                            value: s.close,
                            tone: tone,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Facts
                    Row(
                      children: [
                        Expanded(
                            child: _Fact(
                                label: 'Opened at',
                                value: _inr.format(s.open))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: _Fact(
                                label: "Yesterday's close",
                                value: _inr.format(s.pc))),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                            child: _Fact(
                                label: 'Shares traded today',
                                value: _compact(s.vol))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: _Fact(
                                label: 'Usual daily shares',
                                value: _compact(
                                    (s.vol2 + s.vol3 + s.vol4 + s.vol5) / 4))),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Past closes
                    _Card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Closing prices',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: c.text)),
                          const SizedBox(height: 8),
                          for (var i = prices.length - 1; i >= 0; i--)
                            _CloseRow(
                              label: i == prices.length - 1
                                  ? 'Today'
                                  : i == prices.length - 2
                                      ? 'Yesterday'
                                      : '${prices.length - 1 - i} trading days ago',
                              price: prices[i],
                              prev: i > 0 ? prices[i - 1] : null,
                              bold: i == prices.length - 1,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Sticky CTA
              Container(
                padding: EdgeInsets.fromLTRB(
                    20, 12, 20, 12 + MediaQuery.of(context).padding.bottom),
                decoration: BoxDecoration(
                  color: c.bg,
                  border: Border(top: BorderSide(color: c.line)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(context);
                      Get.toNamed('/stocks/${s.stckname.toUpperCase()}');
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: c.text,
                      foregroundColor: c.bg,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    child: const Text('See full analysis',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.line),
      ),
      child: child,
    );
  }
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;
  const _Fact({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: c.sub)),
          const SizedBox(height: 4),
          Text(value, style: _num(c.text, 15)),
        ],
      ),
    );
  }
}

class _CloseRow extends StatelessWidget {
  final String label;
  final double price;
  final double? prev;
  final bool bold;
  const _CloseRow(
      {required this.label,
      required this.price,
      required this.prev,
      required this.bold});

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    final chg = (prev != null && prev! > 0 && price > 0)
        ? (price - prev!) / prev! * 100
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                    color: bold ? c.text : c.sub)),
          ),
          Text(price > 0 ? _inr.format(price) : '—',
              style:
                  _num(c.text, 13, bold ? FontWeight.w700 : FontWeight.w600)),
          SizedBox(
            width: 70,
            child: Text(
              chg == null ? '' : _signedPct(chg),
              textAlign: TextAlign.end,
              style: _num(chg == null ? c.sub : c.tone(chg >= 0), 12),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Range bar ───────────────────────────────────────────────────────────────
class _RangeBar extends StatelessWidget {
  final String title;
  final double low;
  final double high;
  final double value;
  final Color tone;

  const _RangeBar({
    required this.title,
    required this.low,
    required this.high,
    required this.value,
    required this.tone,
  });

  @override
  Widget build(BuildContext context) {
    final c = _C.of(context);
    if (high <= low || low <= 0) return const SizedBox.shrink();
    final f = ((value - low) / (high - low)).clamp(0.0, 1.0);
    final hint = f >= 0.9
        ? 'Near the high'
        : f <= 0.1
            ? 'Near the low'
            : '${(f * 100).round()}% of the way up';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(title,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: c.text)),
            const Spacer(),
            Text(hint, style: TextStyle(fontSize: 12, color: c.sub)),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, box) {
          const dot = 14.0;
          final x = (box.maxWidth - dot) * f;
          return SizedBox(
            height: dot,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: c.raised,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Container(
                  height: 6,
                  width: x + dot / 2,
                  decoration: BoxDecoration(
                    color: tone.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Positioned(
                  left: x,
                  child: Container(
                    width: dot,
                    height: dot,
                    decoration: BoxDecoration(
                      color: tone,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.surface, width: 2.5),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(_inr.format(low), style: _num(c.sub, 12, FontWeight.w600)),
            Text(_inr.format(high), style: _num(c.sub, 12, FontWeight.w600)),
          ],
        ),
      ],
    );
  }
}

// ─── Sparkline painter (no chart package needed) ─────────────────────────────
class _SparkPainter extends CustomPainter {
  final List<double> values;
  final Color color;
  final double stroke;
  final bool fill;

  _SparkPainter({
    required this.values,
    required this.color,
    this.stroke = 2,
    this.fill = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final v = values.where((e) => e > 0).toList();
    if (v.length < 2) return;

    final minV = v.reduce((a, b) => a < b ? a : b);
    final maxV = v.reduce((a, b) => a > b ? a : b);
    final range = (maxV - minV) == 0 ? 1.0 : (maxV - minV);
    const pad = 4.0;
    final w = size.width - pad * 2;
    final h = size.height - pad * 2;

    Offset pt(int i) => Offset(
          pad + w * i / (v.length - 1),
          pad + h * (1 - (v[i] - minV) / range),
        );

    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < v.length; i++) {
      path.lineTo(pt(i).dx, pt(i).dy);
    }

    if (fill) {
      final area = Path.from(path)
        ..lineTo(pt(v.length - 1).dx, size.height)
        ..lineTo(pt(0).dx, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withOpacity(0.25), color.withOpacity(0)],
          ).createShader(Offset.zero & size),
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final last = pt(v.length - 1);
    canvas.drawCircle(last, stroke + 1.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SparkPainter old) =>
      old.color != color || old.values != values || old.fill != fill;
}
