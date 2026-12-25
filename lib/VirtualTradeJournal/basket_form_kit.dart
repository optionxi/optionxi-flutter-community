// Shared UI kit for AddToBasketPage + EditBasketPage.
// Place at: lib/VirtualTradeJournal/basket_form_kit.dart
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

const Color kBuy = Color(0xFF00B386);
const Color kSell = Color(0xFFEF4565);

String kMoney(double v) =>
    NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2)
        .format(v);

// ───────────────────────── Theme tokens ─────────────────────────

class KitTheme {
  final bool dark;
  const KitTheme(this.dark);
  factory KitTheme.of(BuildContext c) =>
      KitTheme(Theme.of(c).brightness == Brightness.dark);

  Color get bg => dark ? const Color(0xFF0B0D12) : const Color(0xFFF5F6FA);
  Color get card => dark ? const Color(0xFF151822) : Colors.white;
  Color get border =>
      dark ? Colors.white.withOpacity(0.07) : Colors.black.withOpacity(0.07);
  Color get text => dark ? Colors.white : const Color(0xFF0D1117);
  Color get sub => dark ? const Color(0xFF8B93A5) : const Color(0xFF6B7280);
  Color get chip =>
      dark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.045);
}

// ───────────────────────── Trade maths ─────────────────────────

class TradeMath {
  final double entry;
  final int qty;
  final double? target;
  final double? stop;
  final bool isBuy;

  const TradeMath({
    required this.entry,
    required this.qty,
    required this.target,
    required this.stop,
    required this.isBuy,
  });

  double get invested => entry * qty;

  double? get profit {
    final t = target;
    if (t == null) return null;
    return (isBuy ? t - entry : entry - t) * qty;
  }

  double? get loss {
    final s = stop;
    if (s == null) return null;
    return (isBuy ? entry - s : s - entry) * qty;
  }

  double? get rewardRisk {
    final p = profit, l = loss;
    if (p == null || l == null || p <= 0 || l <= 0) return null;
    return p / l;
  }

  double? pct(double? level) =>
      (level == null || entry <= 0) ? null : (level - entry) / entry * 100;

  String? get error {
    final t = target, s = stop;
    if (t != null && (isBuy ? t <= entry : t >= entry)) {
      return isBuy
          ? 'Target must be ABOVE your buy price.'
          : 'Target must be BELOW your sell price.';
    }
    if (s != null && (isBuy ? s >= entry : s <= entry)) {
      return isBuy
          ? 'Stop loss must be BELOW your buy price.'
          : 'Stop loss must be ABOVE your sell price.';
    }
    return null;
  }
}

class DecimalCapFormatter extends TextInputFormatter {
  final double maxValue;
  const DecimalCapFormatter(this.maxValue);

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.isEmpty || newValue.text.endsWith('.')) return newValue;
    final v = double.tryParse(newValue.text);
    if (v == null || v > maxValue) return oldValue;
    return newValue;
  }
}

// ───────────────────────── Basic blocks ─────────────────────────

class KitCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? borderColor;
  const KitCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final t = KitTheme.of(context);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor ?? t.border),
      ),
      child: child,
    );
  }
}

class KitSection extends StatelessWidget {
  final String title;
  final String? hint;
  final Widget child;
  const KitSection({
    super.key,
    required this.title,
    this.hint,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final t = KitTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: t.text,
                  letterSpacing: -0.2)),
          if (hint != null) ...[
            const SizedBox(height: 3),
            Text(hint!,
                style: TextStyle(fontSize: 12.5, color: t.sub, height: 1.35)),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

// ───────────────────────── Header ─────────────────────────

class KitHeader extends StatelessWidget {
  final String symbol;
  final String? subtitle;
  final Widget? badge;
  final String priceLabel;
  final double price;
  final Color accent;
  final String logoUrl;
  final VoidCallback onBack;

  const KitHeader({
    super.key,
    required this.symbol,
    this.subtitle,
    this.badge,
    required this.priceLabel,
    required this.price,
    required this.accent,
    required this.logoUrl,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final t = KitTheme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 20, 14),
      decoration: BoxDecoration(
        color: t.card,
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: Icon(Icons.arrow_back_rounded, color: t.text),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 42,
              height: 42,
              child: CachedNetworkImage(
                imageUrl: logoUrl,
                fit: BoxFit.cover,
                placeholder: (_, __) =>
                    Image.asset('assets/images/stockdefault.png'),
                errorWidget: (_, __, ___) =>
                    Image.asset('assets/images/stockdefault.png'),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(symbol,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: t.text)),
                const SizedBox(height: 2),
                if (badge != null)
                  badge!
                else if (subtitle != null)
                  Text(subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: t.sub)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(priceLabel,
                  style: TextStyle(
                      fontSize: 11, color: t.sub, fontWeight: FontWeight.w600)),
              Text(kMoney(price),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: accent)),
            ],
          ),
        ],
      ),
    );
  }
}

class KitDirectionBadge extends StatelessWidget {
  final bool isBuy;
  const KitDirectionBadge({super.key, required this.isBuy});

  @override
  Widget build(BuildContext context) {
    final c = isBuy ? kBuy : kSell;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withOpacity(0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(isBuy ? Icons.north_east_rounded : Icons.south_east_rounded,
              size: 12, color: c),
          const SizedBox(width: 4),
          Text(isBuy ? 'BUY position' : 'SELL position',
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w800, color: c)),
        ],
      ),
    );
  }
}

// ───────────────────────── Buy / Sell toggle ─────────────────────────

class KitDirectionToggle extends StatelessWidget {
  final bool isBuy;
  final ValueChanged<bool> onChanged;
  const KitDirectionToggle(
      {super.key, required this.isBuy, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _card(context, true, 'Buy', 'I think the price will go UP',
              Icons.north_east_rounded, kBuy),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _card(context, false, 'Sell', 'I think the price will go DOWN',
              Icons.south_east_rounded, kSell),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, bool forBuy, String title, String hint,
      IconData icon, Color color) {
    final t = KitTheme.of(context);
    final active = isBuy == forBuy;
    return GestureDetector(
      onTap: () => onChanged(forBuy),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: active ? color.withOpacity(0.12) : t.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: active ? color : t.border, width: active ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: active ? color : t.chip,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon,
                      size: 16, color: active ? Colors.white : t.sub),
                ),
                const SizedBox(width: 8),
                Text(title,
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: active ? color : t.text)),
              ],
            ),
            const SizedBox(height: 8),
            Text(hint,
                style: TextStyle(fontSize: 12, color: t.sub, height: 1.3)),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Quantity ─────────────────────────

class KitQuantity extends StatelessWidget {
  final TextEditingController controller;
  final Color accent;
  final int max;
  const KitQuantity({
    super.key,
    required this.controller,
    required this.accent,
    this.max = 10000,
  });

  void _set(int v) {
    controller.text = v.clamp(1, max).toString();
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final t = KitTheme.of(context);
    final current = int.tryParse(controller.text) ?? 0;
    return KitCard(
      child: Column(
        children: [
          Row(
            children: [
              _roundBtn(t, Icons.remove_rounded, t.chip, t.sub,
                  () => _set(current - 1)),
              Expanded(
                child: TextFormField(
                  controller: controller,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                      fontSize: 30, fontWeight: FontWeight.w900, color: t.text),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: '1',
                    hintStyle: TextStyle(color: t.sub.withOpacity(0.5)),
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    TextInputFormatter.withFunction((old, nv) {
                      if (nv.text.isEmpty) return nv;
                      final v = int.tryParse(nv.text) ?? 0;
                      return v > max ? old : nv;
                    }),
                  ],
                ),
              ),
              _roundBtn(t, Icons.add_rounded, accent.withOpacity(0.14), accent,
                  () => _set(current + 1)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [1, 5, 10, 50, 100].map((n) {
              final on = current == n;
              return GestureDetector(
                onTap: () => _set(n),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: on ? accent.withOpacity(0.14) : t.chip,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: on ? accent : Colors.transparent, width: 1.5),
                  ),
                  child: Text('$n',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: on ? accent : t.sub)),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _roundBtn(
      KitTheme t, IconData icon, Color bg, Color fg, VoidCallback onTap) {
    return Material(
      color: bg,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
            width: 50, height: 50, child: Icon(icon, size: 24, color: fg)),
      ),
    );
  }
}

// ───────────────────────── Price input ─────────────────────────

class KitPriceInput extends StatelessWidget {
  final String title;
  final String helper;
  final IconData icon;
  final TextEditingController controller;
  final Color accent;
  final double? percent;
  final bool required;

  const KitPriceInput({
    super.key,
    required this.title,
    required this.helper,
    required this.icon,
    required this.controller,
    required this.accent,
    this.percent,
    this.required = true,
  });

  @override
  Widget build(BuildContext context) {
    final t = KitTheme.of(context);
    final p = percent;
    return KitCard(
      borderColor: accent.withOpacity(0.30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                    color: accent.withOpacity(0.14), shape: BoxShape.circle),
                child: Icon(icon, size: 16, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: t.text)),
              ),
              if (p != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: accent.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('${p > 0 ? '+' : ''}${p.toStringAsFixed(1)}%',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: accent)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('₹',
                  style: TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w700, color: t.sub)),
              const SizedBox(width: 6),
              Expanded(
                child: TextFormField(
                  controller: controller,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(
                      fontSize: 26, fontWeight: FontWeight.w900, color: t.text),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    hintText: '0.00',
                    hintStyle: TextStyle(color: t.sub.withOpacity(0.4)),
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    const DecimalCapFormatter(999999),
                  ],
                  validator: (v) {
                    final s = (v ?? '').trim();
                    if (s.isEmpty) return required ? 'Enter a price' : null;
                    final val = double.tryParse(s);
                    if (val == null || val <= 0) return 'Enter a valid price';
                    return null;
                  },
                ),
              ),
            ],
          ),
          Text(helper,
              style: TextStyle(fontSize: 12, color: t.sub, height: 1.3)),
        ],
      ),
    );
  }
}

// ───────────────────────── Choice grid (timeframe) ─────────────────────────

class KitOption {
  final String value; // stored in DB
  final String title;
  final String hint;
  const KitOption(this.value, this.title, this.hint);
}

class KitChoiceGrid extends StatelessWidget {
  final List<KitOption> options;
  final String selected;
  final Color accent;
  final ValueChanged<String> onSelect;
  const KitChoiceGrid({
    super.key,
    required this.options,
    required this.selected,
    required this.accent,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < options.length; i += 2) {
      rows.add(Row(
        children: [
          Expanded(child: _tile(context, options[i])),
          const SizedBox(width: 10),
          Expanded(
              child: i + 1 < options.length
                  ? _tile(context, options[i + 1])
                  : const SizedBox()),
        ],
      ));
      if (i + 2 < options.length) rows.add(const SizedBox(height: 10));
    }
    return Column(children: rows);
  }

  Widget _tile(BuildContext context, KitOption o) {
    final t = KitTheme.of(context);
    final on = o.value == selected;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onSelect(o.value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: on ? accent.withOpacity(0.12) : t.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? accent : t.border, width: on ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(o.title,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: on ? accent : t.text)),
            const SizedBox(height: 2),
            Text(o.hint, style: TextStyle(fontSize: 12, color: t.sub)),
          ],
        ),
      ),
    );
  }
}

const List<KitOption> kTimeframes = [
  KitOption('Intraday', 'Intraday', 'Same day'),
  KitOption('Swing', 'Swing', 'A few days'),
  KitOption('Short Term', 'Short term', 'A few weeks'),
  KitOption('Long Term', 'Long term', 'Months or more'),
];

const List<String> kReasons = [
  'Technical Breakout',
  'Strong Fundamentals',
  'Volume Surge',
  'Support Level',
  'News Based',
  'FOMO Entry',
  'Social Media Hype',
  'Guru Recommendation',
];

// ───────────────────────── Reason picker ─────────────────────────

class KitReasonPicker extends StatelessWidget {
  final TextEditingController controller;
  final Color accent;
  const KitReasonPicker(
      {super.key, required this.controller, required this.accent});

  @override
  Widget build(BuildContext context) {
    final t = KitTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: kReasons.map((r) {
            return ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (_, v, __) {
                final on = v.text.trim() == r;
                return GestureDetector(
                  onTap: () {
                    controller.text = r;
                    HapticFeedback.selectionClick();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                    decoration: BoxDecoration(
                      color: on ? accent.withOpacity(0.14) : t.chip,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                          color: on ? accent : Colors.transparent, width: 1.5),
                    ),
                    child: Text(r,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                            color: on ? accent : t.sub)),
                  ),
                );
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        KitCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: TextFormField(
            controller: controller,
            maxLines: 3,
            minLines: 1,
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600, color: t.text),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: 'Or write your own reason (optional)',
              hintStyle: TextStyle(color: t.sub, fontSize: 13),
              icon: Icon(Icons.edit_note_rounded, color: t.sub),
            ),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────── Summary + warning ─────────────────────────

class KitWarning extends StatelessWidget {
  final String message;
  const KitWarning(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: Colors.orange, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message,
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.orange)),
          ),
        ],
      ),
    );
  }
}

class KitSummary extends StatelessWidget {
  final TradeMath math;
  const KitSummary({super.key, required this.math});

  @override
  Widget build(BuildContext context) {
    final t = KitTheme.of(context);
    final rr = math.rewardRisk;
    return KitCard(
      child: Column(
        children: [
          _row(t, 'Money you put in', kMoney(math.invested), t.text),
          _div(t),
          _row(
              t,
              'Most you can lose',
              math.loss == null
                  ? '—'
                  : kMoney(math.loss!.clamp(0, double.infinity)),
              kSell),
          _div(t),
          _row(
              t,
              'Gain if target is hit',
              math.profit == null
                  ? '—'
                  : kMoney(math.profit!.clamp(0, double.infinity)),
              kBuy),
          if (rr != null) ...[
            _div(t),
            _row(t, 'Reward vs risk', '${rr.toStringAsFixed(1)} : 1',
                rr >= 1.5 ? kBuy : Colors.orange),
          ],
        ],
      ),
    );
  }

  Widget _div(KitTheme t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Divider(height: 1, color: t.border),
      );

  Widget _row(KitTheme t, String l, String v, Color vc) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(l, style: TextStyle(fontSize: 13.5, color: t.sub)),
          Text(v,
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800, color: vc)),
        ],
      );
}

// ───────────────────────── Bottom bar ─────────────────────────

class KitBottomBar extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color accent;
  final bool busy;
  final VoidCallback onTap;
  const KitBottomBar({
    super.key,
    required this.label,
    required this.icon,
    required this.accent,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = KitTheme.of(context);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
        decoration: BoxDecoration(
          color: t.card,
          border: Border(top: BorderSide(color: t.border)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: busy ? null : onTap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: accent.withOpacity(0.45),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                child: busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2.5))
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(icon, size: 20),
                          const SizedBox(width: 8),
                          Text(label,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w800)),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Text('Practice mode · no real money is used',
                style: TextStyle(fontSize: 11, color: t.sub)),
          ],
        ),
      ),
    );
  }
}
