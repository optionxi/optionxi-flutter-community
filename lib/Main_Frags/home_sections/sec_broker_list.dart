import 'package:flutter/material.dart';
import 'package:optionxi/Main_Pages/BrokersConnect/connect_fyers_page.dart';
import 'package:optionxi/Main_Pages/BrokersConnect/connect_upstox_page.dart';
import 'package:optionxi/Main_Pages/BrokersConnect/connect_zerodha_page.dart';
import 'package:optionxi/VirtualTrading/act_broker_connectpage.dart';

// ─── DATA MODEL ──────────────────────────────────────────────────────────────

class BrokerData {
  final String name;
  final String subtitle;
  final String description;
  final Color accentColor;
  final IconData icon;
  final String assetImage;
  final bool isConnected;

  const BrokerData({
    required this.name,
    required this.subtitle,
    required this.description,
    required this.accentColor,
    required this.icon,
    required this.assetImage,
    this.isConnected = false,
  });
}

// ─── BROKER LIST ─────────────────────────────────────────────────────────────

final List<BrokerData> brokers = const [
  BrokerData(
    name: "Fyers",
    subtitle: "Fyers API",
    description:
        "Good for options and shares traders who want fast, live market data.",
    accentColor: Color(0xFF2962FF),
    assetImage: "assets/brokers/fyers.png",
    icon: Icons.show_chart_rounded,
  ),
  BrokerData(
    name: "Upstox",
    subtitle: "Upstox API",
    description:
        "A modern broker known for quick order placement and a simple app.",
    accentColor: Color(0xFF7C3AED),
    assetImage: "assets/brokers/upstox.png",
    icon: Icons.trending_up_rounded,
  ),
  BrokerData(
    name: "Zerodha",
    subtitle: "Kite Connect",
    description:
        "India's largest broker. Link it if you already trade on Kite.",
    accentColor: Color(0xFFEA4C28),
    assetImage: "assets/brokers/kite.png",
    icon: Icons.account_balance_rounded,
  ),
];

// ─── THEME HELPERS ───────────────────────────────────────────────────────────

class _Palette {
  final bool isDark;
  const _Palette(this.isDark);

  Color get surface => isDark ? const Color(0xFF151518) : Colors.white;
  Color get border =>
      isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.07);
  Color get title => isDark ? Colors.white : const Color(0xFF111114);
  Color get body => isDark
      ? Colors.white.withOpacity(0.62)
      : const Color(0xFF111114).withOpacity(0.62);
  Color get muted => isDark
      ? Colors.white.withOpacity(0.4)
      : const Color(0xFF111114).withOpacity(0.42);
  Color get chip => isDark
      ? Colors.white.withOpacity(0.06)
      : const Color(0xFF111114).withOpacity(0.045);
}

// ─── MAIN WIDGET ─────────────────────────────────────────────────────────────

Widget buildBrokerHub(BuildContext context, AnimationController controller) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final p = _Palette(isDark);

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _BrokerHubHeader(p: p),
      const SizedBox(height: 14),
      SizedBox(
        height: 232,
        child: ListView.separated(
          physics: const BouncingScrollPhysics(),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          itemCount: brokers.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, index) => _BrokerCard(
            broker: brokers[index],
            index: index,
            controller: controller,
            p: p,
          ),
        ),
      ),
    ],
  );
}

// ─── HEADER ──────────────────────────────────────────────────────────────────

class _BrokerHubHeader extends StatelessWidget {
  final _Palette p;
  const _BrokerHubHeader({required this.p});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Link your broker',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: p.title,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'A broker is where your trades happen. Link yours to see your portfolio here.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: p.muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => BrokerConnectPage()),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: p.chip,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'See all',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.title,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 16, color: p.body),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─── BROKER CARD ─────────────────────────────────────────────────────────────

class _BrokerCard extends StatefulWidget {
  final BrokerData broker;
  final int index;
  final AnimationController controller;
  final _Palette p;

  const _BrokerCard({
    required this.broker,
    required this.index,
    required this.controller,
    required this.p,
  });

  @override
  State<_BrokerCard> createState() => _BrokerCardState();
}

class _BrokerCardState extends State<_BrokerCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final broker = widget.broker;
    final p = widget.p;

    final start = (0.12 * widget.index).clamp(0.0, 0.7);
    final slideEnd = (start + 0.35).clamp(start + 0.05, 1.0);
    final fadeEnd = (start + 0.45).clamp(start + 0.05, 1.0);

    return SlideTransition(
      position: Tween<Offset>(begin: const Offset(0.2, 0), end: Offset.zero)
          .animate(CurvedAnimation(
        parent: widget.controller,
        curve: Interval(start, slideEnd, curve: Curves.easeOutCubic),
      )),
      child: FadeTransition(
        opacity: CurvedAnimation(
          parent: widget.controller,
          curve: Interval(start, fadeEnd, curve: Curves.easeOut),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) {
            setState(() => _pressed = false);
            _openBroker(context, broker);
          },
          onTapCancel: () => setState(() => _pressed = false),
          child: AnimatedScale(
            scale: _pressed ? 0.98 : 1.0,
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            child: Container(
              width: 280,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: p.border),
                boxShadow: p.isDark
                    ? null
                    : [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CardTop(broker: broker, p: p),
                  const SizedBox(height: 12),
                  Text(
                    broker.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(fontSize: 12.5, height: 1.4, color: p.body),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _Perk(label: 'Live prices', p: p),
                      _Perk(label: 'Your portfolio', p: p),
                    ],
                  ),
                  const Spacer(),
                  _LinkButton(
                    label: broker.isConnected
                        ? 'Manage ${broker.name}'
                        : 'Link ${broker.name}',
                    color: broker.accentColor,
                    outlined: broker.isConnected,
                    onTap: () => _openBroker(context, broker),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── CARD PARTS ──────────────────────────────────────────────────────────────

class _CardTop extends StatelessWidget {
  final BrokerData broker;
  final _Palette p;
  const _CardTop({required this.broker, required this.p});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.black.withOpacity(0.07)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Image.asset(
              broker.assetImage,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Icon(
                broker.icon,
                size: 22,
                color: broker.accentColor,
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
                broker.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: p.title,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                broker.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: p.muted),
              ),
            ],
          ),
        ),
        _StatusChip(
          connected: broker.isConnected,
          color: broker.accentColor,
          p: p,
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final bool connected;
  final Color color;
  final _Palette p;
  const _StatusChip({
    required this.connected,
    required this.color,
    required this.p,
  });

  @override
  Widget build(BuildContext context) {
    final dot = connected ? const Color(0xFF16A34A) : p.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: connected ? dot.withOpacity(0.12) : p.chip,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            connected ? 'Linked' : 'Not linked',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: connected ? dot : p.body,
            ),
          ),
        ],
      ),
    );
  }
}

class _Perk extends StatelessWidget {
  final String label;
  final _Palette p;
  const _Perk({required this.label, required this.p});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: p.chip,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_rounded, size: 12, color: p.body),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: p.body,
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkButton extends StatelessWidget {
  final String label;
  final Color color;
  final bool outlined;
  final VoidCallback onTap;

  const _LinkButton({
    required this.label,
    required this.color,
    required this.onTap,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: outlined ? Colors.transparent : color,
          borderRadius: BorderRadius.circular(12),
          border: outlined ? Border.all(color: color.withOpacity(0.5)) : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                color: outlined ? color : Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.arrow_forward_rounded,
              size: 15,
              color: outlined ? color : Colors.white,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── ROUTING ─────────────────────────────────────────────────────────────────

void _openBroker(BuildContext context, BrokerData broker) {
  final Widget page = switch (broker.name) {
    "Zerodha" => const ZerodhaConnectPage(),
    "Fyers" => const FyersConnectPage(),
    "Upstox" => const UpstoxConnectPage(),
    _ => const ZerodhaConnectPage(),
  };

  Navigator.push(
    context,
    PageRouteBuilder(
      pageBuilder: (_, animation, __) => page,
      transitionsBuilder: (_, animation, __, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          )),
          child: child,
        );
      },
      transitionDuration: const Duration(milliseconds: 280),
    ),
  );
}
