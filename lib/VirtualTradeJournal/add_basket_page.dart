import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:optionxi/DataModels/dm_stock_model.dart';
import 'package:optionxi/Helpers/badge_service_obx.dart';
import 'package:optionxi/Helpers/constants.dart';
import 'package:optionxi/Helpers/global_snackbar_get.dart';
import 'package:optionxi/PushNotification/notifcation_service.dart';
import 'package:optionxi/VirtualTradeJournal/basket_form_kit.dart';
import 'package:optionxi/VirtualTradeJournal/dialog_order_sucess.dart';

class AddToBasketPage extends StatefulWidget {
  final DataStockModel stock;
  const AddToBasketPage({Key? key, required this.stock}) : super(key: key);

  @override
  State<AddToBasketPage> createState() => _AddToBasketPageState();
}

class _AddToBasketPageState extends State<AddToBasketPage> {
  final _formKey = GlobalKey<FormState>();
  final _qty = TextEditingController(text: '1');
  final _target = TextEditingController();
  final _stop = TextEditingController();
  final _reason = TextEditingController(text: 'Technical Breakout');

  bool _isBuy = true;
  String _timeframe = 'Short Term';
  bool _busy = false;

  Color get _accent => _isBuy ? kBuy : kSell;
  String get _action => _isBuy ? 'BUY' : 'SELL';

  String get _displaySymbol => widget.stock.symbol
      .replaceAll('NSE:', '')
      .replaceAll('BSE:', '')
      .split('-')[0];

  TradeMath get _math => TradeMath(
        entry: widget.stock.close,
        qty: int.tryParse(_qty.text) ?? 0,
        target: double.tryParse(_target.text),
        stop: double.tryParse(_stop.text),
        isBuy: _isBuy,
      );

  @override
  void initState() {
    super.initState();
    _applySuggestedLevels();
    for (final c in [_qty, _target, _stop]) {
      c.addListener(_refresh);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  // Suggested defaults: Buy → +5% target / -2% stop. Sell → mirrored.
  void _applySuggestedLevels() {
    final ltp = widget.stock.close;
    if (ltp <= 0) return;
    final t = _isBuy ? ltp * 1.05 : ltp * 0.95;
    final s = _isBuy ? ltp * 0.98 : ltp * 1.02;
    _target.text = t.clamp(0.0, 999999.0).toStringAsFixed(2);
    _stop.text = s.clamp(0.0, 999999.0).toStringAsFixed(2);
  }

  void _setDirection(bool buy) {
    if (_isBuy == buy) return;
    HapticFeedback.lightImpact();
    setState(() => _isBuy = buy);
    _applySuggestedLevels();
  }

  @override
  void dispose() {
    _qty.dispose();
    _target.dispose();
    _stop.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _toast(String title, String msg, Color c) =>
      GlobalSnackBarGet().showGetSuccessOnTop(title, msg, backgroundColor: c);

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final qty = int.tryParse(_qty.text) ?? 0;
    if (qty <= 0) {
      _toast('Invalid Quantity', 'Please enter at least 1.', Colors.orange);
      return;
    }
    final err = _math.error;
    if (err != null) {
      _toast('Check your prices', err, Colors.orange);
      return;
    }

    setState(() => _busy = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Not logged in');

      final ref = FirebaseDatabase.instance
          .ref()
          .child('virtualbasket_toadd')
          .child(user.uid)
          .push();

      await ref.set({
        'symbol': widget.stock.symbol,
        'segment': 'EQ',
        'transaction_type': _action,
        'entry_price': widget.stock.close,
        'quantity': qty,
        'target_price': double.tryParse(_target.text),
        'stop_loss_price': double.tryParse(_stop.text),
        'timeframe': _timeframe,
        'reason': _reason.text.trim(),
        'entry_date': DateTime.now().toUtc().toIso8601String(),
        'created_at': ServerValue.timestamp,
      });

      await BasketBadgeServiceObx.incrementBasketBadge();

      if (mounted) {
        NotificationService().showNotificationBasic(
          id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
          title: 'Added to Basket',
          body: '${widget.stock.symbol} added as $_action position.',
        );
        showOrderPlacedDialog(context, false);
      }
    } catch (_) {
      _toast('Error', 'Could not save. Try again.', Colors.red);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = KitTheme.of(context);
    final m = _math;

    return Scaffold(
      backgroundColor: t.bg,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            KitHeader(
              symbol: _displaySymbol,
              subtitle: widget.stock.stckname,
              priceLabel: 'Current price',
              price: widget.stock.close,
              accent: _accent,
              logoUrl: '${Constants.OptionXiS3Loc}$_displaySymbol.png',
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
                  children: [
                    KitSection(
                      title: 'What do you think will happen?',
                      child: KitDirectionToggle(
                        isBuy: _isBuy,
                        onChanged: _setDirection,
                      ),
                    ),
                    KitSection(
                      title: 'How many shares?',
                      hint: 'Tap a number or use + and −.',
                      child: KitQuantity(controller: _qty, accent: _accent),
                    ),
                    KitSection(
                      title: 'Protect your trade',
                      hint:
                          'We suggested safe levels. Change them if you like.',
                      child: Column(
                        children: [
                          KitPriceInput(
                            title: 'Stop loss',
                            helper: _isBuy
                                ? 'Exit automatically if price falls to this.'
                                : 'Exit automatically if price rises to this.',
                            icon: Icons.shield_outlined,
                            controller: _stop,
                            accent: kSell,
                            percent: m.pct(m.stop),
                          ),
                          const SizedBox(height: 12),
                          KitPriceInput(
                            title: 'Target',
                            helper: _isBuy
                                ? 'Book profit when price reaches this.'
                                : 'Book profit when price drops to this.',
                            icon: Icons.flag_outlined,
                            controller: _target,
                            accent: kBuy,
                            percent: m.pct(m.target),
                          ),
                          if (m.error != null) KitWarning(m.error!),
                        ],
                      ),
                    ),
                    KitSection(
                      title: 'How long will you hold?',
                      child: KitChoiceGrid(
                        options: kTimeframes,
                        selected: _timeframe,
                        accent: _accent,
                        onSelect: (v) => setState(() => _timeframe = v),
                      ),
                    ),
                    KitSection(
                      title: 'Why this trade?',
                      hint: 'Noting your reason helps you learn later.',
                      child:
                          KitReasonPicker(controller: _reason, accent: _accent),
                    ),
                    KitSection(
                      title: 'Quick summary',
                      child: KitSummary(math: m),
                    ),
                  ],
                ),
              ),
            ),
            KitBottomBar(
              label: 'Add $_action to Basket',
              icon:
                  _isBuy ? Icons.add_shopping_cart_rounded : Icons.sell_rounded,
              accent: _accent,
              busy: _busy,
              onTap: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
