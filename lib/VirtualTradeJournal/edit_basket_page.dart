import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:optionxi/Helpers/constants.dart';
import 'package:optionxi/Helpers/global_snackbar_get.dart';
import 'package:optionxi/PushNotification/notifcation_service.dart';
import 'package:optionxi/VirtualTradeJournal/basket_form_kit.dart';
import 'package:optionxi/VirtualTradeJournal/dialog_order_sucess.dart';
import 'package:optionxi/VirtualTrading/VDataModel/v_holdings_journal.dart';

class EditBasketPage extends StatefulWidget {
  final BasketUserHolding basket;
  const EditBasketPage({Key? key, required this.basket}) : super(key: key);

  @override
  State<EditBasketPage> createState() => _EditBasketPageState();
}

class _EditBasketPageState extends State<EditBasketPage> {
  final _formKey = GlobalKey<FormState>();
  final _entry = TextEditingController();
  final _qty = TextEditingController();
  final _target = TextEditingController();
  final _stop = TextEditingController();
  final _reason = TextEditingController();

  late String _timeframe;
  late DateTime _entryDate;
  bool _busy = false;

  bool get _isBuy => !(widget.basket.isshort ?? false);
  String get _direction => _isBuy ? 'BUY' : 'SELL';
  Color get _accent => _isBuy ? kBuy : kSell;

  String get _displaySymbol => widget.basket.symbol
      .replaceAll('NSE:', '')
      .replaceAll('BSE:', '')
      .split('-')[0];

  TradeMath get _math => TradeMath(
        entry: double.tryParse(_entry.text) ?? 0,
        qty: int.tryParse(_qty.text) ?? 0,
        target: double.tryParse(_target.text),
        stop: double.tryParse(_stop.text),
        isBuy: _isBuy,
      );

  @override
  void initState() {
    super.initState();
    final b = widget.basket;
    _entry.text = b.entryPrice.toStringAsFixed(2);
    _qty.text = b.quantity.toString();
    _target.text = b.targetPrice?.toStringAsFixed(2) ?? '';
    _stop.text = b.stopLossPrice?.toStringAsFixed(2) ?? '';
    _reason.text = b.reason ?? 'Technical Breakout';
    _timeframe = b.timeframe;
    _entryDate = b.entryDate;
    for (final c in [_entry, _qty, _target, _stop]) {
      c.addListener(_refresh);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _entry.dispose();
    _qty.dispose();
    _target.dispose();
    _stop.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _toast(String title, String msg, Color c) =>
      GlobalSnackBarGet().showGetSuccessOnTop(title, msg, backgroundColor: c);

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _entryDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (d == null || !mounted) return;
    final tm = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_entryDate),
    );
    if (tm == null || !mounted) return;
    setState(() =>
        _entryDate = DateTime(d.year, d.month, d.day, tm.hour, tm.minute));
  }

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
          .child('virtualbasket_toedit')
          .child(user.uid)
          .push();

      await ref.set({
        'symbol': widget.basket.symbol,
        'segment': 'EQ',
        'transaction_type': _direction,
        'entry_price': double.tryParse(_entry.text) ?? 0.0,
        'quantity': qty,
        'target_price': double.tryParse(_target.text),
        'stop_loss_price': double.tryParse(_stop.text),
        'timeframe': _timeframe,
        'reason': _reason.text.trim(),
        'entry_date': _entryDate.toUtc().toIso8601String(),
        'isshort': widget.basket.isshort,
        'created_at': ServerValue.timestamp,
      });

      if (mounted) {
        NotificationService().showNotificationBasic(
          id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
          title: 'Basket Updated',
          body: '${widget.basket.symbol} details updated.',
        );
        showOrderPlacedDialog(context, false);
      }
    } catch (_) {
      _toast('Error', 'Could not update. Try again.', Colors.red);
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
              badge: KitDirectionBadge(isBuy: _isBuy),
              priceLabel: 'Your entry',
              price: widget.basket.entryPrice,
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
                      title: 'How many shares?',
                      child: KitQuantity(controller: _qty, accent: _accent),
                    ),
                    KitSection(
                      title:
                          _isBuy ? 'Price you bought at' : 'Price you sold at',
                      hint: 'Fix this if you entered it wrong.',
                      child: KitPriceInput(
                        title: 'Entry price',
                        helper: 'Per share.',
                        icon: Icons.login_rounded,
                        controller: _entry,
                        accent: _accent,
                      ),
                    ),
                    KitSection(
                      title: 'Protect your trade',
                      child: Column(
                        children: [
                          KitPriceInput(
                            title: 'Stop loss',
                            helper: _isBuy
                                ? 'Exit if price falls to this.'
                                : 'Exit if price rises to this.',
                            icon: Icons.shield_outlined,
                            controller: _stop,
                            accent: kSell,
                            percent: m.pct(m.stop),
                            required: false,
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
                            required: false,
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
                      title: 'When did you enter?',
                      child: _DateTile(date: _entryDate, onTap: _pickDate),
                    ),
                    KitSection(
                      title: 'Why this trade?',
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
              label: 'Save Changes',
              icon: Icons.check_rounded,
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

class _DateTile extends StatelessWidget {
  final DateTime date;
  final VoidCallback onTap;
  const _DateTile({required this.date, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = KitTheme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: KitCard(
        child: Row(
          children: [
            Icon(Icons.calendar_month_rounded, color: t.sub),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                DateFormat('dd MMM yyyy · hh:mm a').format(date),
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700, color: t.text),
              ),
            ),
            Text('Change',
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: t.sub)),
          ],
        ),
      ),
    );
  }
}
