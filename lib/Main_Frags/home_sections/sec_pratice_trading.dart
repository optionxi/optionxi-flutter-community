import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ---------------------------------------------------------------------------
// USAGE (inside any scroll view)
//
//   SingleChildScrollView(
//     child: Column(children: [
//       const PracticeTradingSection(),
//     ]),
//   )
//
// Tapping anywhere on the card calls Get.toNamed('/virtual-trading').
// (Pass `onStart` only if you want to override that.)
// Leaderboard data comes live from Supabase table `prev_balance`.
// Follows Theme.of(context).brightness (dark / light).
// ---------------------------------------------------------------------------

/// Fixed colours (brand + character illustration), same in both themes.
class _PT {
  static const gold = Color(0xFFF5C842);
  static const goldDeep = Color(0xFFF0A53A);
  static const blue = Color(0xFF9EC4E8);
  static const orange = Color(0xFFE8956A);
  static const green = Color(0xFF4ADE80);
  static const bg = Color(0xFF0D1117);
  static const muted = Color(0xFFA8B3C2);
  static const text = Color(0xFFE5E7EB);
  static const skin = Color(0xFFE8B48A);
  static const skinDark = Color(0xFFD9A074);
  static const ink = Color(0xFF1F2937);
  static const border = Color(0xFF2D3748);
}

/// Theme-dependent colours.
class _Pal {
  const _Pal(this.dark);
  final bool dark;

  // card
  List<Color> get cardGradient => dark
      ? const [Color(0xFF161B22), Color(0xFF0D1117)]
      : const [Color(0xFFFFFFFF), Color(0xFFE9EFFA)];
  Color get cardBorder => dark
      ? _PT.gold.withOpacity(0.35)
      : const Color(0xFFD9A93A).withOpacity(0.55);
  Color get cardShadow => Colors.black.withOpacity(dark ? 0.5 : 0.10);

  // chips / surfaces
  Color get surface => dark ? const Color(0xFF161B22) : Colors.white;
  Color get border => dark ? const Color(0xFF2D3748) : const Color(0xFFDDE3EE);
  Color get chipShadow => Colors.black.withOpacity(dark ? 0.45 : 0.10);
  Color get subtleFill =>
      dark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.04);

  // text
  Color get title => dark ? Colors.white : const Color(0xFF111827);
  Color get body => dark ? const Color(0xFFE5E7EB) : const Color(0xFF1F2937);
  Color get muted => dark ? const Color(0xFFA8B3C2) : const Color(0xFF5B6678);

  // accents
  Color get accent =>
      dark ? _PT.gold : const Color(0xFFB7791F); // gold text/icons
  Color get profit => dark ? _PT.green : const Color(0xFF16A34A);
  Color get progressTrack =>
      dark ? const Color(0xFF2D3748) : const Color(0xFFDDE3EE);
  Color get glow => _PT.gold.withOpacity(dark ? 0.28 : 0.30);

  Color rankColor(int rank) {
    switch (rank) {
      case 1:
        return dark ? _PT.gold : const Color(0xFFB7791F);
      case 2:
        return dark ? _PT.blue : const Color(0xFF3B82C4);
      case 3:
        return dark ? _PT.orange : const Color(0xFFD2693A);
      default:
        return muted;
    }
  }
}

class _LbEntry {
  final String suid;
  final String name;
  final double balance;
  final String? imgUrl;
  final int rank;
  const _LbEntry({
    required this.suid,
    required this.name,
    required this.balance,
    required this.imgUrl,
    required this.rank,
  });
}

class PracticeTradingSection extends StatefulWidget {
  const PracticeTradingSection({
    super.key,
    this.onStart,
    this.symbol = 'PRACTICE WITH',
    this.prevClose = '₹3,00,000', // plug in previous-day close from Supabase
  });

  /// Optional override. Defaults to Get.toNamed('/virtual-trading').
  final VoidCallback? onStart;
  final String symbol;
  final String prevClose;

  @override
  State<PracticeTradingSection> createState() => _PracticeTradingSectionState();
}

class _PracticeTradingSectionState extends State<PracticeTradingSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 6))
        ..repeat();

  final SupabaseClient _supabase = Supabase.instance.client;
  List<_LbEntry> _leaders = [];
  bool _lbLoading = true;
  bool _lbError = false;

  // Resolved at the top of build(); helpers read from it.
  _Pal _p = const _Pal(true);

  @override
  void initState() {
    super.initState();
    _loadLeaderboard();
  }

  Future<void> _loadLeaderboard() async {
    try {
      final response = await _supabase
          .from('prev_balance')
          .select('suid, balance, displayname, imgurl')
          .order('balance', ascending: false)
          .limit(3);

      final entries = <_LbEntry>[];
      for (int i = 0; i < response.length; i++) {
        final d = response[i];
        entries.add(_LbEntry(
          suid: d['suid'] as String,
          balance: (d['balance'] as num).toDouble(),
          name: (d['displayname'] as String?) ?? 'Unknown',
          imgUrl: d['imgurl'] as String?,
          rank: i + 1,
        ));
      }
      if (!mounted) return;
      setState(() {
        _leaders = entries;
        _lbLoading = false;
        _lbError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _lbLoading = false;
        _lbError = true;
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _c.stop();
      _c.value = 0.97;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _float(double phase) =>
      -2 + 2 * math.sin(2 * math.pi * (_c.value * 2 + phase));

  void _open() {
    if (widget.onStart != null) {
      widget.onStart!();
    } else {
      Get.toNamed('/virtual-trading');
    }
  }

  @override
  Widget build(BuildContext context) {
    _p = _Pal(Theme.of(context).brightness == Brightness.dark);
    final p = _p;

    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final narrow = w < 340;
      final headSize = narrow ? 24.0 : 27.0;
      final practiceW = (w * 0.44).clamp(140.0, 158.0);

      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: p.cardBorder),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: p.cardGradient,
            stops: const [0.0, 0.7],
          ),
          boxShadow: [
            BoxShadow(
              color: p.cardShadow,
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _open,
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final t = _c.value;
                  final profit =
                      t < 0.33 ? '+₹320' : (t < 0.66 ? '+₹1,180' : '+₹2,450');
                  final progress = (t / 0.94).clamp(0.0, 1.0);
                  final pulse =
                      0.25 + 0.75 * (0.5 + 0.5 * math.sin(2 * math.pi * t * 4));

                  return Stack(
                    children: [
                      // gold glow behind the character
                      Positioned(
                        right: -40,
                        top: 40,
                        child: Container(
                          width: 240,
                          height: 240,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(colors: [
                              p.glow,
                              _PT.gold.withOpacity(0.0),
                            ]),
                          ),
                        ),
                      ),

                      // pill
                      Positioned(left: 18, top: 18, child: _pill()),

                      // headline
                      Positioned(
                        left: 18,
                        top: 56,
                        child: Text.rich(
                          TextSpan(
                            style: TextStyle(
                              fontSize: headSize,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                              color: p.title,
                            ),
                            children: [
                              const TextSpan(text: 'Trade first.\n'),
                              TextSpan(
                                text: 'Risk nothing.',
                                style: TextStyle(color: p.accent),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // subtitle
                      Positioned(
                        left: 18,
                        top: 128,
                        width: 180,
                        child: Text(
                          'Replay yesterday’s market with virtual cash and learn by doing.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                            color: p.muted,
                          ),
                        ),
                      ),

                      // character
                      Positioned(
                        right: 6,
                        top: 70,
                        width: 170,
                        height: 215,
                        child: RepaintBoundary(
                          child: CustomPaint(painter: _TraderPainter(_c)),
                        ),
                      ),

                      // prev close chip
                      Positioned(
                        right: 14,
                        top: 62 + _float(0.4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: _chipDecoration(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${widget.symbol}',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: p.muted,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                widget.prevClose,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: p.title,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // practice card
                      Positioned(
                        left: 18,
                        top: 200 + _float(0),
                        width: practiceW,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 9),
                          decoration: _chipDecoration(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Opacity(
                                    opacity: pulse,
                                    child: Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: p.accent,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'Virtual profit / loss',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.3,
                                        color: p.muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                height: 26,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 250),
                                    child: Text(
                                      profit,
                                      key: ValueKey(profit),
                                      style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: p.profit,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: Container(
                                  height: 4,
                                  color: p.progressTrack,
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: progress,
                                    child: Container(color: _PT.gold),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 5),
                            ],
                          ),
                        ),
                      ),

                      // bottom block: NOT positioned, so it decides the Stack's height
                      Padding(
                        // 300 = space for the headline, character and P/L card
                        padding: const EdgeInsets.fromLTRB(18, 300, 18, 18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _dataChip(),
                            const SizedBox(height: 12),
                            _cta(),
                            const SizedBox(height: 12),
                            _leaderboard(),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
    });
  }

  BoxDecoration _chipDecoration(double r) => BoxDecoration(
        color: _p.surface,
        borderRadius: BorderRadius.circular(r),
        border: Border.all(color: _p.border),
        boxShadow: [
          BoxShadow(
            color: _p.chipShadow,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      );

  Widget _pill() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: _PT.gold.withOpacity(_p.dark ? 0.14 : 0.22),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _PT.gold.withOpacity(0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bolt_rounded, size: 12, color: _p.accent),
            const SizedBox(width: 6),
            Text(
              'FREE · NO REAL MONEY',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: _p.accent,
              ),
            ),
          ],
        ),
      );

  Widget _dataChip() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: _p.subtleFill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.show_chart_rounded, size: 12, color: _p.accent),
            const SizedBox(width: 5),
            Text(
              'Previous-day data',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _p.body,
              ),
            ),
          ],
        ),
      );

  Widget _cta() => Container(
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(colors: [_PT.gold, _PT.goldDeep]),
          boxShadow: [
            BoxShadow(
              color: _PT.gold.withOpacity(_p.dark ? 0.18 : 0.25),
              spreadRadius: 4,
            ),
            BoxShadow(
              color: _PT.gold.withOpacity(0.35),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Start Practicing Now',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _PT.bg,
              ),
            ),
            SizedBox(width: 8),
            Icon(Icons.arrow_forward_rounded, size: 18, color: _PT.bg),
          ],
        ),
      );

  // -------------------------------------------------------------------------
  // LIVE LEADERBOARD (top 3 from Supabase `prev_balance`)
  // -------------------------------------------------------------------------

  static String _formatBalance(double v) {
    if (v >= 100000) return '₹${(v / 1000).toStringAsFixed(0)}K';
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}K';
    return '₹${v.toStringAsFixed(0)}';
  }

  Widget _leaderboard() {
    Widget body;
    if (_lbLoading) {
      body = Column(
        children: List.generate(3, (_) => _skeletonRow()),
      );
    } else if (_lbError || _leaders.isEmpty) {
      body = Column(
        children: [
          for (var r = 1; r <= 3; r++) _openRow(r),
        ],
      );
    } else {
      body = Column(children: [
        ..._leaders.map(_leaderRow),
        for (var r = _leaders.length + 1; r <= 3; r++) _openRow(r),
      ]);
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      decoration: BoxDecoration(
        color: _p.dark ? Colors.white.withOpacity(0.04) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _p.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.emoji_events_outlined, size: 15, color: _p.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'TOP TRADERS',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: _p.muted,
                  ),
                ),
              ),
              Text(
                'Climb the leaderboard',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: _p.accent,
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 14, color: _p.accent),
            ],
          ),
          const SizedBox(height: 4),
          body,
        ],
      ),
    );
  }

  Widget _leaderRow(_LbEntry e) {
    final color = _p.rankColor(e.rank);
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          SizedBox(
            width: 16,
            child: Text(
              '${e.rank}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 1.5),
            ),
            child: ClipOval(
              child: e.imgUrl != null && e.imgUrl!.isNotEmpty
                  ? Image.network(
                      e.imgUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _initials(e.name, color),
                    )
                  : _initials(e.name, color),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              e.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _p.body,
              ),
            ),
          ),
          Text(
            _formatBalance(e.balance),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _openRow(int rank) => SizedBox(
        height: 28,
        child: Row(
          children: [
            SizedBox(
              width: 16,
              child: Text(
                '$rank',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: _p.rankColor(rank),
                ),
              ),
            ),
            Icon(Icons.add_circle_outline_rounded, size: 22, color: _p.muted),
            const SizedBox(width: 8),
            Text(
              'This spot is open',
              style: TextStyle(fontSize: 12, color: _p.muted),
            ),
          ],
        ),
      );

  Widget _initials(String name, Color color) => Container(
        color: color.withOpacity(0.18),
        alignment: Alignment.center,
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      );

  Widget _skeletonRow() => SizedBox(
        height: 28,
        child: Row(
          children: [
            _skeletonBox(12, 12, radius: 6),
            const SizedBox(width: 10),
            _skeletonBox(22, 22, radius: 11),
            const SizedBox(width: 8),
            Expanded(child: _skeletonBox(double.infinity, 10, radius: 4)),
            const SizedBox(width: 24),
            _skeletonBox(34, 10, radius: 4),
          ],
        ),
      );

  Widget _skeletonBox(double w, double h, {double radius = 4}) => Container(
        width: w == double.infinity ? null : w,
        height: h,
        decoration: BoxDecoration(
          color: (_p.dark ? Colors.white : Colors.black).withOpacity(0.08),
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

// ---------------------------------------------------------------------------
// CHARACTER (drawn in a 160 x 200 design space, scaled to fit)
// Looks the same in both themes; it sits on the gold glow.
// ---------------------------------------------------------------------------

class _TraderPainter extends CustomPainter {
  _TraderPainter(this.anim) : super(repaint: anim);
  final Animation<double> anim;

  Paint _fill(Color c) => Paint()..color = c;
  Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  RRect _rr(double x, double y, double w, double h, double r) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / 160, size.height / 200);
    canvas.save();
    canvas.translate((size.width - 160 * s) / 2, (size.height - 200 * s) / 2);
    canvas.scale(s);

    // glow
    canvas.drawCircle(
        const Offset(80, 115), 70, _fill(_PT.gold.withOpacity(0.12)));

    // hoodie
    canvas.drawPath(
      Path()
        ..moveTo(14, 200)
        ..quadraticBezierTo(14, 142, 80, 136)
        ..quadraticBezierTo(146, 142, 146, 200)
        ..close(),
      _fill(_PT.gold),
    );
    canvas.drawPath(
      Path()
        ..moveTo(62, 138)
        ..quadraticBezierTo(80, 156, 98, 138)
        ..lineTo(94, 134)
        ..quadraticBezierTo(80, 146, 66, 134)
        ..close(),
      _fill(const Color(0xFFB8901A)),
    );

    // neck + head
    canvas.drawRRect(_rr(70, 116, 20, 24, 6), _fill(_PT.skinDark));
    canvas.drawOval(
        Rect.fromCenter(center: const Offset(80, 95), width: 56, height: 64),
        _fill(_PT.skin));

    // hair
    canvas.drawPath(
      Path()
        ..moveTo(52, 94)
        ..quadraticBezierTo(50, 56, 80, 56)
        ..quadraticBezierTo(110, 56, 108, 94)
        ..quadraticBezierTo(102, 74, 80, 74)
        ..quadraticBezierTo(60, 74, 52, 94)
        ..close(),
      _fill(_PT.ink),
    );

    // headphones
    canvas.drawPath(
      Path()
        ..moveTo(49, 98)
        ..quadraticBezierTo(46, 52, 80, 52)
        ..quadraticBezierTo(114, 52, 111, 98),
      _stroke(_PT.blue, 5),
    );
    canvas.drawRRect(_rr(43, 92, 10, 20, 5), _fill(_PT.blue));
    canvas.drawRRect(_rr(107, 92, 10, 20, 5), _fill(_PT.blue));

    // face
    canvas.drawCircle(const Offset(70, 97), 2.4, _fill(_PT.ink));
    canvas.drawCircle(const Offset(90, 97), 2.4, _fill(_PT.ink));
    canvas.drawPath(
      Path()
        ..moveTo(71, 108)
        ..quadraticBezierTo(80, 116, 89, 108),
      _stroke(const Color(0xFF8B5A3C), 2.5),
    );

    // ---- hand + phone (tilted) ------------------------------------------
    canvas.save();
    canvas.translate(115, 170);
    canvas.rotate(-8 * math.pi / 180);
    canvas.translate(-115, -170);

    // palm
    canvas.drawPath(
      Path()
        ..moveTo(96, 182)
        ..quadraticBezierTo(90, 194, 98, 202)
        ..lineTo(128, 202)
        ..quadraticBezierTo(132, 190, 126, 180)
        ..close(),
      _fill(_PT.skin),
    );
    // fingertips (right edge)
    for (final y in const [152.0, 164.0, 176.0]) {
      canvas.drawRRect(_rr(132, y, 11, 10, 5), _fill(_PT.skin));
    }
    // thumb behind the phone (left edge)
    canvas.drawLine(const Offset(100, 188), const Offset(87, 160),
        _stroke(_PT.skinDark, 11));
    canvas.drawLine(
        const Offset(100, 188), const Offset(87, 160), _stroke(_PT.skin, 9.5));
    canvas.drawPath(
      Path()
        ..moveTo(85, 170)
        ..quadraticBezierTo(89, 172, 93, 170),
      _stroke(_PT.skinDark, 0.9),
    );

    // phone body + screen
    canvas.drawRRect(_rr(93, 128, 44, 70, 9), _fill(const Color(0xFF0B0F14)));
    canvas.drawRRect(_rr(93, 128, 44, 70, 9), _stroke(_PT.text, 2));
    canvas.drawRRect(_rr(97, 133, 36, 60, 6), _fill(const Color(0xFF111827)));
    canvas.drawRRect(_rr(101, 138, 14, 3, 1.5), _fill(_PT.muted));
    canvas.drawRRect(_rr(101, 144, 22, 5, 2), _fill(Colors.white));

    // animated chart: line draws in, area fades in
    final f = (anim.value * 1.875) % 1.0;
    final draw = Curves.easeInOut.transform((f / 0.7).clamp(0.0, 1.0));
    final area = ((f - 0.1) / 0.6).clamp(0.0, 1.0);

    final line = Path()
      ..moveTo(99, 176)
      ..lineTo(106, 167)
      ..lineTo(112, 171)
      ..lineTo(120, 159)
      ..lineTo(126, 163)
      ..lineTo(131, 153);
    final areaPath = Path.from(line)
      ..lineTo(131, 180)
      ..lineTo(99, 180)
      ..close();
    canvas.drawPath(areaPath, _fill(_PT.green.withOpacity(0.18 * area)));
    final metric = line.computeMetrics().first;
    canvas.drawPath(
        metric.extractPath(0, metric.length * draw), _stroke(_PT.green, 2));

    // buy bar
    canvas.drawRRect(_rr(101, 184, 28, 6, 3), _fill(_PT.gold));

    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TraderPainter old) => false;
}
