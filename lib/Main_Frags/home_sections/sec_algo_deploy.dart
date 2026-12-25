import 'package:flutter/material.dart';

const _amber = Color(0xFFFFB020);
const _green = Color(0xFF22C55E);
const _conditions = [
  'RSI below 30',
  'Price above 200 EMA',
  'Volume 2× average'
];

double _ease(double t, double a, double b, [Curve c = Curves.easeOutCubic]) =>
    c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

Widget buildCtaSection({VoidCallback? onGetStarted}) =>
    DeployFlowCard(onGetStarted: onGetStarted);

/// Three scenes, one at a time. The same three conditions travel through all
/// of them, so it is obvious that *your* algo is what triggers the alert.
class DeployFlowCard extends StatefulWidget {
  final VoidCallback? onGetStarted;
  const DeployFlowCard({super.key, this.onGetStarted});

  @override
  State<DeployFlowCard> createState() => _DeployFlowCardState();
}

class _DeployFlowCardState extends State<DeployFlowCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 13),
  );
  bool _still = false;

  static const _steps = ['You tell us', 'We run it', 'You get alerted'];
  static const _titles = [
    'Tell us your algo, however complex',
    'We deploy it and watch 24/7',
    'It triggers, your phone buzzes',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _c.stop();
      _c.value = 0.95;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _jump(int i) {
    // With reduced motion, show the end of the chosen scene.
    _c.value = (i + (_still ? 0.85 : 0)) / 3;
    if (!_still) _c.repeat();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF101116);
    final card = dark ? const Color(0xFF15161B) : Colors.white;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: ink.withValues(alpha: 0.09)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final pos = _c.value * 3;
              final i = pos.floor().clamp(0, 2);
              final p = (pos - i).clamp(0.0, 1.0);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _progress(cs, ink, i, p),
                  const SizedBox(height: 14),
                  Text(
                    _titles[i],
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 196,
                    child: LayoutBuilder(
                      builder: (context, box) => Opacity(
                        // Short fade between scenes.
                        opacity: _still
                            ? 1
                            : _ease(p, 0, 0.06) * (1 - _ease(p, 0.95, 1)),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: box.maxWidth,
                            child: switch (i) {
                              0 => _tell(cs, ink, p),
                              1 => _run(cs, ink, p),
                              _ => _alert(ink, card, p),
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: widget.onGetStarted,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: const Text(
              'Share your algo with us',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  /// Story-style progress: all three steps stay visible and are tappable.
  Widget _progress(ColorScheme cs, Color ink, int i, double p) {
    return Row(
      children: [
        for (var s = 0; s < 3; s++)
          Expanded(
            child: InkWell(
              onTap: () => _jump(s),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
                child: Column(
                  children: [
                    LinearProgressIndicator(
                      value: s < i ? 1 : (s == i ? p : 0),
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(4),
                      backgroundColor: ink.withValues(alpha: 0.10),
                      color: cs.primary,
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${s + 1}. ${_steps[s]}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight:
                              s == i ? FontWeight.w800 : FontWeight.w500,
                          color: ink.withValues(alpha: s == i ? 1 : 0.5),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Fades and lifts a child in between two points of the scene.
  Widget _pop(double p, double at, Widget child) {
    final a = _ease(p, at, at + 0.09);
    return Opacity(
      opacity: a,
      child: Transform.translate(offset: Offset(0, 14 * (1 - a)), child: child),
    );
  }

  // Scene 1: the client describes the algo as chat messages.
  Widget _tell(ColorScheme cs, Color ink, double p) {
    Widget bubble(String text, {required bool mine}) => Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: mine ? cs.primary : ink.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: mine ? cs.onPrimary : ink,
              ),
            ),
          ),
        );

    return Column(
      children: [
        _pop(p, 0.06, bubble('Buy when RSI is below 30', mine: true)),
        _pop(p, 0.22, bubble('and price is above 200 EMA', mine: true)),
        _pop(p, 0.38, bubble('and volume is 2× average', mine: true)),
        _pop(p, 0.62, bubble('Got it. We’ll build it.', mine: false)),
      ],
    );
  }

  // Scene 2: the cloud checks each condition; they turn true one by one.
  Widget _run(ColorScheme cs, Color ink, double p) {
    const trueAt = [0.28, 0.50, 0.76];
    final all = p >= trueAt.last;

    Widget row(int n) {
      final ok = p >= trueAt[n];
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color:
              ok ? _green.withValues(alpha: 0.13) : ink.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: ok
                  ? const Icon(Icons.check_circle_rounded,
                      size: 18, color: _green)
                  : Padding(
                      padding: const EdgeInsets.all(2),
                      child: CircularProgressIndicator(
                        // Driven by the timeline, so one controller runs all.
                        value: (p * 5 + n * 0.3) % 1,
                        strokeWidth: 2,
                        color: cs.primary,
                      ),
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _conditions[n],
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
              ),
            ),
            Text(
              ok ? 'Met' : 'Checking',
              style: TextStyle(
                fontSize: 11,
                color: ink.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Icon(Icons.cloud_rounded, color: all ? _amber : cs.primary),
            const SizedBox(width: 8),
            Text(
              all ? 'All conditions met!' : 'Running in our cloud',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: all ? _amber : ink,
              ),
            ),
          ],
        ),
        for (var n = 0; n < 3; n++) row(n),
      ],
    );
  }

  // Scene 3: the phone buzzes and the notification drops in.
  Widget _alert(Color ink, Color card, double p) {
    final drop = _ease(p, 0.14, 0.34, Curves.easeOutBack);
    final buzz = _ease(p, 0.34, 0.58, Curves.linear);
    // Six quick swings that die out.
    final swing = (buzz * 12) % 2;
    final shake = (swing < 1 ? swing * 2 - 1 : 3 - swing * 2) *
        6 *
        (1 - buzz) *
        (buzz > 0 ? 1 : 0);

    return Container(
      height: 188,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0C10),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          const Text(
            '10:42',
            style: TextStyle(
              fontSize: 38,
              fontWeight: FontWeight.w300,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          Transform.translate(
            offset: Offset(shake, -30 * (1 - drop)),
            child: Opacity(
              opacity: drop.clamp(0.0, 1.0),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: _amber,
                      child: Icon(Icons.notifications_active_rounded,
                          size: 19, color: Colors.black),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your algo triggered',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Colors.black,
                            ),
                          ),
                          Text(
                            'RELIANCE: all 3 conditions met',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          const Text(
            'Example alert',
            style: TextStyle(fontSize: 10, color: Colors.white38),
          ),
        ],
      ),
    );
  }
}
