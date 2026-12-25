import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/services.dart';
import 'package:optionxi/Helpers/constants.dart';
import 'package:optionxi/Helpers/conversions.dart';
import 'package:optionxi/Helpers/lotsize_helper.dart';
import 'package:optionxi/Main_Pages/Achivements/fastapi_achivement.dart';
import 'package:optionxi/VirtualTrading/VDialogs/order_placed_dialog.dart';
import 'package:optionxi/VirtualTrading/VDialogs/subscription_required_dialog.dart';
import 'package:optionxi/VirtualTrading/buyandsell_prev_loading.dart';
import 'package:optionxi/Helpers/browser_lite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/timezone.dart' as tz;

class BuyandSellPagePrev extends StatefulWidget {
  final String? stockname;
  final String? segment;
  final bool tosell;

  const BuyandSellPagePrev(this.stockname, this.segment, this.tosell,
      {Key? key})
      : super(key: key);

  @override
  _BuyandSellPagePrevState createState() => _BuyandSellPagePrevState();
}

class _BuyandSellPagePrevState extends State<BuyandSellPagePrev> {
  final _formKey = GlobalKey<FormState>();
  final _qtyController = TextEditingController();

  bool _isExpanded = false;

  // State Variables
  late String _orderType;
  String _priceType = 'MKT';
  bool _isSubscribed = false;
  bool _isLoading = true;
  bool _datafound = true;
  bool _isPlacingOrder = false;

  // Financial Data
  double _originalAvailableBalance = Constants.INITAL_BAL_PREV;
  double _projectedBalance = Constants.INITAL_BAL_PREV;
  double _marginRequired = 0.0;
  bool _hasShortPosition = false;
  int _shortPositionQuantity = 0;
  double _shortPositionAvgPrice = 0.0;
  double _shortProfitLoss = 0.0;

  bool _hasHolding = false;
  int _holdingQuantity = 0;
  double _holdingAvgPrice = 0.0;
  double _holdingProfitLoss = 0.0;

  // Real-time Stock Data
  double _currentPrice = 0.0;
  double _open = 0.0;
  double _high = 0.0;
  double _low = 0.0;
  double _prevClose = 0.0;
  double _percentChange = 0.0;

  // Backend References
  late RealtimeChannel _supabaseChannel;

  @override
  void initState() {
    super.initState();
    _orderType = widget.tosell ? 'SELL' : 'BUY';
    _qtyController.text = '1';
    _qtyController.addListener(_calculateMargin);
    _initializeData();
  }

  Future<void> _initializeData() async {
    try {
      await Future.wait([
        _checkSubscription(),
        _getUserBalance(),
        _checkShortPosition(),
        _checkHolding(),
        _fetchInitialStockData(),
      ]);

      _setupRealtimeData();

      if (mounted) {
        _recalc();
        setState(() => _isLoading = false);
      }
    } catch (e) {
      _cleanupOnError();
      if (mounted) {
        setState(() {
          _isLoading = false;
          _datafound = false;
        });
      }
    }
  }

  void _cleanupOnError() {
    try {
      _supabaseChannel.unsubscribe();
    } catch (e) {
      print('Error during cleanup: $e');
    }
  }

  Future<void> _fetchInitialStockData() async {
    final tableName = widget.segment == 'EQ'
        ? 'prev_nifty50_stocks'
        : 'prev_fno_bankandnifty';

    final response = await Supabase.instance.client
        .from(tableName)
        .select()
        .eq('symbol', widget.stockname!)
        .single();

    if (mounted) {
      setState(() {
        _currentPrice = (response['ltp'] ?? 0.0).toDouble();
        _open = (response['o'] ?? 0.0).toDouble();
        _high = (response['h'] ?? 0.0).toDouble();
        _low = (response['l'] ?? 0.0).toDouble();
        _prevClose = (response['pc'] ?? 0.0).toDouble();
        _percentChange = (response['pcnt'] ?? 0.0).toDouble();
      });
    }
  }

  Future<void> _checkSubscription() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final ref = FirebaseDatabase.instance.ref('subscribed/${user.uid}');
      final snapshot = await ref.get();
      if (mounted) {
        setState(() {
          _isSubscribed = snapshot.exists;
        });
      }
    }
  }

  Future<void> _getUserBalance() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final response = await Supabase.instance.client
            .from('prev_balance')
            .select('balance')
            .eq('suid', user.uid)
            .single();
        if (mounted) {
          setState(() {
            _originalAvailableBalance = (response['balance'] ?? 0.0).toDouble();
            _projectedBalance = _originalAvailableBalance;
          });
        }
      } catch (e) {
        print("Error fetching balance: $e");
      }
    }
  }

  Future<void> _checkShortPosition() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null && widget.stockname != null) {
      final response = await Supabase.instance.client
          .from('prev_short_positions')
          .select('quantity, average_price')
          .eq('suid', user.uid)
          .eq('symbol', widget.stockname!)
          .maybeSingle();

      if (mounted) {
        setState(() {
          _hasShortPosition = response != null;
          if (_hasShortPosition && response != null) {
            _shortPositionQuantity = (response['quantity'] ?? 0) as int;
            _shortPositionAvgPrice =
                (response['average_price'] ?? 0).toDouble();
          } else {
            _shortPositionQuantity = 0;
            _shortPositionAvgPrice = 0.0;
          }
        });
      }
    }
  }

  Future<void> _checkHolding() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null && widget.stockname != null) {
      final response = await Supabase.instance.client
          .from('prev_user_holdings')
          .select('quantity, average_price')
          .eq('suid', user.uid)
          .eq('symbol', widget.stockname!)
          .maybeSingle();

      if (mounted) {
        setState(() {
          _hasHolding = response != null;
          if (_hasHolding && response != null) {
            _holdingQuantity = (response['quantity'] ?? 0) as int;
            _holdingAvgPrice = (response['average_price'] ?? 0).toDouble();
          } else {
            _holdingQuantity = 0;
            _holdingAvgPrice = 0.0;
          }
        });
      }
    }
  }

  void _setupRealtimeData() {
    final tableName = widget.segment == 'EQ'
        ? 'prev_nifty50_stocks'
        : 'prev_fno_bankandnifty';

    _supabaseChannel =
        Supabase.instance.client.channel('stock_${widget.stockname}');
    _supabaseChannel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: tableName,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'symbol',
            value: widget.stockname,
          ),
          callback: (payload) {
            final record = payload.newRecord;
            if (mounted) {
              setState(() {
                _currentPrice = (record['ltp'] ?? 0.0).toDouble();
                _open = (record['o'] ?? 0.0).toDouble();
                _high = (record['h'] ?? 0.0).toDouble();
                _low = (record['l'] ?? 0.0).toDouble();
                _prevClose = (record['pc'] ?? 0.0).toDouble();
                _percentChange = (record['pcnt'] ?? 0.0).toDouble();
                _calculateMargin();
                _calculateShortProfitLoss();
                _calculateHoldingProfitLoss();
                if (_isLoading) _isLoading = false;
              });
            }
          },
        )
        .subscribe();
  }

  void _calculateMargin() {
    final qty = int.tryParse(_qtyController.text) ?? 0;

    int lotsize = getLotSize(
      segment: widget.segment,
      stockName: widget.stockname,
    );

    final price = _currentPrice;
    final totalQty = qty * lotsize;

    setState(() {
      if (_orderType == 'SELL') {
        if (_hasHolding) {
          if (totalQty <= _holdingQuantity) {
            _marginRequired = 0.0;
            final sellValue = price * totalQty;
            // Backend credits the sale value; profit is not counted twice.
            _projectedBalance = _originalAvailableBalance + sellValue;
          } else {
            final sellingFromHoldingsQty = _holdingQuantity;
            final newShortQty = totalQty - sellingFromHoldingsQty;

            final sellValueForHoldings = price * sellingFromHoldingsQty;

            _marginRequired = price * newShortQty;
            _projectedBalance = _originalAvailableBalance +
                sellValueForHoldings -
                _marginRequired;
          }
        } else {
          _marginRequired = price * totalQty;
          _projectedBalance = _originalAvailableBalance - _marginRequired;
        }
      } else {
        if (_hasShortPosition) {
          if (totalQty <= _shortPositionQuantity) {
            _marginRequired = 0.0;
            final shortValue = _shortPositionAvgPrice * totalQty;
            final buyValue = price * totalQty;
            final profitLoss = shortValue - buyValue;
            _projectedBalance =
                _originalAvailableBalance + profitLoss + shortValue;
          } else {
            final coveringQty = _shortPositionQuantity;
            final newBuyQty = totalQty - coveringQty;

            final shortValue = _shortPositionAvgPrice * coveringQty;
            final buyValueForShort = price * coveringQty;
            final profitLoss = shortValue - buyValueForShort;

            _marginRequired = price * newBuyQty;
            _projectedBalance = _originalAvailableBalance +
                profitLoss -
                _marginRequired +
                shortValue;
          }
        } else {
          _marginRequired = price * totalQty;
          _projectedBalance = _originalAvailableBalance - _marginRequired;
        }
      }
    });
  }

  void _calculateShortProfitLoss() {
    if (_hasShortPosition) {
      setState(() {
        _shortProfitLoss =
            (_shortPositionAvgPrice - _currentPrice) * _shortPositionQuantity;
      });
    }
  }

  void _calculateHoldingProfitLoss() {
    if (_hasHolding) {
      setState(() {
        _holdingProfitLoss =
            (_currentPrice - _holdingAvgPrice) * _holdingQuantity;
      });
    }
  }

  Future<void> _placeOrder() async {
    if (!_formKey.currentState!.validate()) return;

    final ist = tz.getLocation('Asia/Kolkata');
    final now = tz.TZDateTime.now(ist);

    final morningStart =
        tz.TZDateTime(ist, now.year, now.month, now.day, 9, 15);
    final afternoonEnd =
        tz.TZDateTime(ist, now.year, now.month, now.day, 15, 30);
    final eveningStart =
        tz.TZDateTime(ist, now.year, now.month, now.day, 16, 0);
    final nightEnd = tz.TZDateTime(ist, now.year, now.month, now.day, 22, 15);

    final isMarketHours =
        (now.isAfter(morningStart) && now.isBefore(afternoonEnd)) ||
            (now.isAfter(eveningStart) && now.compareTo(nightEnd) <= 0);

    if (!isMarketHours) {
      showSubscriptionRequiredDialog(context, 'Market Hours',
          'Place orders only on market hours, 9:15 AM-3:30 PM or after market 4:00 PM-10:15 PM');
      return;
    }

    setState(() => _isPlacingOrder = true);

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _isPlacingOrder = false);
      return;
    }

    final dbRef = FirebaseDatabase.instance.ref('prev_pend_order/${user.uid}');
    final newOrderRef = dbRef.push();

    int lotsize = getLotSize(
      segment: widget.segment,
      stockName: widget.stockname,
    );

    final orderData = {
      'id': newOrderRef.key,
      'suid': user.uid,
      'symbol': widget.stockname,
      'quantity': (int.tryParse(_qtyController.text) ?? 0) * lotsize,
      'order_type': _priceType,
      'transaction_type': _orderType,
      'segment': widget.segment,
      'price': null,
      'trigger_price': null,
      'status': 'pending',
    };

    try {
      await newOrderRef.set(orderData);

      AchievementEvents.tradePlaced(instrument: widget.stockname ?? '');

      showOrderConfiramationDialog(context, _orderType.toLowerCase());
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to place order: $e")),
      );
    } finally {
      if (mounted) {
        setState(() => _isPlacingOrder = false);
      }
    }
  }

  @override
  void dispose() {
    _qtyController.removeListener(_calculateMargin);
    _qtyController.dispose();

    try {
      _supabaseChannel.unsubscribe();
    } catch (e) {
      print('Error unsubscribing from Supabase channel: $e');
    }

    super.dispose();
  }

  static const _motion = Duration(milliseconds: 280);
  bool get _isBuy => _orderType == 'BUY';
  Color get _accent =>
      _isBuy ? const Color(0xFF0BA36B) : const Color(0xFFE5484D);
  bool get _dark => Theme.of(context).brightness == Brightness.dark;
  Color get _ink => _dark ? Colors.white : const Color(0xFF111418);
  Color get _muted => _ink.withOpacity(0.5);
  Color get _bg => _dark ? const Color(0xFF0B0D10) : const Color(0xFFF4F6F8);
  Color get _surface => _dark ? const Color(0xFF15181D) : Colors.white;
  int get _lot =>
      getLotSize(segment: widget.segment, stockName: widget.stockname);
  int get _qty => int.tryParse(_qtyController.text) ?? 0;
  // Balance only blocks orders that need new money, so exits always go through.
  bool get _short => _marginRequired > 0 && _projectedBalance < 0;

  void _recalc() {
    _calculateMargin();
    _calculateShortProfitLoss();
    _calculateHoldingProfitLoss();
  }

  void _setQty(int q) {
    HapticFeedback.selectionClick();
    _qtyController.text = q.clamp(1, 99999).toString();
  }

  TextStyle _t(double size, [FontWeight w = FontWeight.w500, Color? c]) =>
      TextStyle(
          fontSize: size,
          fontWeight: w,
          color: c ?? _ink,
          fontFeatures: const [FontFeature.tabularFigures()]);

  Widget _card(Widget child) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: _surface, borderRadius: BorderRadius.circular(20)),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        foregroundColor: _ink,
        title:
            Text(widget.stockname ?? 'Stock', style: _t(17, FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Open chart',
            icon: const Icon(Icons.candlestick_chart_rounded),
            onPressed: () => _navigateToChart(context),
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? StockTradingSkeleton(isDark: _dark)
            : Column(children: [
                Expanded(
                  child: Form(
                    key: _formKey,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      children: [
                        _priceHeader(),
                        _sideSwitch(),
                        AnimatedSize(
                            duration: _motion,
                            curve: Curves.easeOutCubic,
                            child: _position()),
                        _quantityCard(),
                        _summaryCard(),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: _SwipeToOrder(
                    label: !_datafound
                        ? 'No data found'
                        : _short
                            ? 'Insufficient balance'
                            : 'Swipe to ${_isBuy ? 'buy' : 'sell'}',
                    color: _accent,
                    enabled: _datafound && !_short && _qty > 0,
                    busy: _isPlacingOrder,
                    onConfirm: _placeOrder,
                  ),
                ),
              ]),
      ),
    );
  }

  Widget _priceHeader() {
    final up = _percentChange >= 0;
    final c = up ? const Color(0xFF0BA36B) : const Color(0xFFE5484D);
    final range = _high - _low;
    final pos =
        range > 0 ? ((_currentPrice - _low) / range).clamp(0.0, 1.0) : 0.5;

    return InkWell(
      onTap: () => setState(() => _isExpanded = !_isExpanded),
      borderRadius: BorderRadius.circular(20),
      child:
          _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TweenAnimationBuilder<double>(
          tween: Tween<double>(end: _currentPrice),
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOut,
          builder: (_, v, __) =>
              Text('₹${v.toStringAsFixed(2)}', style: _t(34, FontWeight.w800)),
        ),
        Text(
            '${up ? '▲' : '▼'} ${_percentChange.abs().toStringAsFixed(2)}% today',
            style: _t(13, FontWeight.w700, c)),
        const SizedBox(height: 14),
        Container(
          height: 4,
          decoration: BoxDecoration(
              color: _ink.withOpacity(0.08),
              borderRadius: BorderRadius.circular(2)),
          child: AnimatedAlign(
            duration: _motion,
            alignment: Alignment(pos * 2 - 1, 0),
            child: Container(width: 18, height: 4, color: c),
          ),
        ),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Low ₹${_low.toStringAsFixed(2)}',
              style: _t(12, FontWeight.w500, _muted)),
          Text('High ₹${_high.toStringAsFixed(2)}',
              style: _t(12, FontWeight.w500, _muted)),
        ]),
        AnimatedSize(
          duration: _motion,
          child: !_isExpanded
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(children: [
                    _line('Open', '₹${_open.toStringAsFixed(2)}'),
                    _line(
                        'Previous close', '₹${_prevClose.toStringAsFixed(2)}'),
                  ]),
                ),
        ),
      ])),
    );
  }

  Widget _sideSwitch() {
    return Container(
      height: 52,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
          color: _surface, borderRadius: BorderRadius.circular(26)),
      child: Stack(children: [
        AnimatedAlign(
          duration: _motion,
          curve: Curves.easeOutBack,
          alignment: _isBuy ? Alignment.centerLeft : Alignment.centerRight,
          child: FractionallySizedBox(
            widthFactor: 0.5,
            heightFactor: 1,
            child: AnimatedContainer(
              duration: _motion,
              decoration: BoxDecoration(
                  color: _accent, borderRadius: BorderRadius.circular(22)),
            ),
          ),
        ),
        Row(children: [
          for (final side in ['BUY', 'SELL'])
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.lightImpact();
                  setState(() => _orderType = side);
                  _calculateMargin();
                },
                child: Center(
                  child: Text(side == 'BUY' ? 'Buy' : 'Sell',
                      style: _t(15, FontWeight.w700,
                          _orderType == side ? Colors.white : _muted)),
                ),
              ),
            ),
        ]),
      ]),
    );
  }

  Widget _position() {
    final short = _isBuy && _hasShortPosition;
    if (!short && !(!_isBuy && _hasHolding)) {
      return const SizedBox(width: double.infinity);
    }
    final q = short ? _shortPositionQuantity : _holdingQuantity;
    final avg = short ? _shortPositionAvgPrice : _holdingAvgPrice;
    final pnl = short ? _shortProfitLoss : _holdingProfitLoss;

    return _card(Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              '${short ? 'Short' : 'Holding'} $q at ₹${avg.toStringAsFixed(2)}',
              style: _t(13, FontWeight.w500, _muted)),
          const SizedBox(height: 4),
          Text('${pnl >= 0 ? '+' : '−'}₹${pnl.abs().toStringAsFixed(2)}',
              style: _t(
                  20,
                  FontWeight.w800,
                  pnl >= 0
                      ? const Color(0xFF0BA36B)
                      : const Color(0xFFE5484D))),
        ]),
      ),
      if (q > 0 && q % _lot == 0)
        OutlinedButton(
          onPressed: () => _setQty(q ~/ _lot),
          style: OutlinedButton.styleFrom(
              foregroundColor: _accent, shape: const StadiumBorder()),
          child: const Text('Exit all'),
        ),
    ]));
  }

  Widget _quantityCard() {
    final fno = widget.segment == 'FNO';
    final unit = _currentPrice * _lot;
    final max = !_isBuy && _hasHolding
        ? _holdingQuantity ~/ _lot
        : unit > 0
            ? (_originalAvailableBalance / unit).floor()
            : 0;

    Widget step(IconData icon, String tip, int delta) => IconButton(
          tooltip: tip,
          icon: Icon(icon, color: _ink),
          style: IconButton.styleFrom(backgroundColor: _ink.withOpacity(0.06)),
          onPressed: () => _setQty(_qty + delta),
        );

    return _card(Column(children: [
      Row(children: [
        step(Icons.remove_rounded, 'Decrease', -1),
        Expanded(
          child: TextFormField(
            controller: _qtyController,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            cursorColor: _accent,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
            ],
            style: _t(32, FontWeight.w800),
            decoration:
                const InputDecoration(border: InputBorder.none, hintText: '0'),
            validator: (v) =>
                (int.tryParse(v ?? '') ?? 0) > 0 ? null : 'Enter quantity',
          ),
        ),
        step(Icons.add_rounded, 'Increase', 1),
      ]),
      Text(fno ? '$_qty lots × $_lot = ${_qty * _lot} shares' : 'Shares',
          style: _t(12, FontWeight.w500, _muted)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, children: [
        for (final n in [1, 5, 10, 25])
          ChoiceChip(
              label: Text('$n'),
              selected: _qty == n,
              selectedColor: _accent.withOpacity(0.2),
              onSelected: (_) => _setQty(n)),
        if (max > 0)
          ActionChip(label: Text('Max $max'), onPressed: () => _setQty(max)),
      ]),
    ]));
  }

  Widget _line(String label, String value, [Color? color]) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child:
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: _t(13, FontWeight.w500, _muted)),
          Text(value, style: _t(14, FontWeight.w700, color)),
        ]),
      );

  Widget _summaryCard() {
    final total = _qty * _lot;
    final held = !_isBuy && _hasHolding;
    final short = _isBuy && _hasShortPosition;
    final label = held
        ? (total <= _holdingQuantity ? 'Selling from holdings' : 'Net margin')
        : short
            ? (total <= _shortPositionQuantity ? 'Buyback value' : 'Net margin')
            : _isBuy
                ? 'Margin required'
                : 'Short value';
    String money(double v) => '₹${convertToKMB(v.toStringAsFixed(2))}';

    return _card(Column(children: [
      _line('Order type', 'Market'),
      _line(label, '₹${_marginRequired.toStringAsFixed(2)}'),
      _line('Balance', money(_originalAvailableBalance)),
      _line('After order', money(_projectedBalance),
          _projectedBalance < 0 ? const Color(0xFFE5484D) : null),
    ]));
  }

  void _navigateToChart(BuildContext context) {
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => BrowserLite_V(_getChartUrl())));
  }

  String _getChartUrl() {
    if (widget.segment == 'FNO') {
      final s = widget.stockname.toString().startsWith('BANK')
          ? 'BANKNIFTY'
          : 'NIFTY';
      return 'https://in.tradingview.com/chart/?symbol=$s';
    }
    return 'https://in.tradingview.com/chart/?symbol=NSE%3A${widget.stockname}';
  }
}

class _SwipeToOrder extends StatefulWidget {
  final String label;
  final Color color;
  final bool enabled, busy;
  final Future<void> Function() onConfirm;

  const _SwipeToOrder({
    required this.label,
    required this.color,
    required this.enabled,
    required this.busy,
    required this.onConfirm,
  });

  @override
  State<_SwipeToOrder> createState() => _SwipeToOrderState();
}

class _SwipeToOrderState extends State<_SwipeToOrder> {
  double _x = 0;
  bool _dragging = false, _sending = false;

  Future<void> _confirm() async {
    if (_sending) return;
    _sending = true;
    HapticFeedback.mediumImpact();
    await widget.onConfirm();
    _sending = false;
    if (mounted) setState(() => _x = 0);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.enabled && !widget.busy;
    return LayoutBuilder(builder: (_, box) {
      final max = box.maxWidth - 60;
      return Semantics(
        button: true,
        enabled: on,
        label: widget.label,
        onTap: on ? _confirm : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          height: 60,
          decoration: BoxDecoration(
              color: widget.color.withOpacity(widget.enabled ? 0.18 : 0.08),
              borderRadius: BorderRadius.circular(30)),
          child: Stack(children: [
            Center(
                child: Text(widget.label,
                    style: TextStyle(
                        color: widget.color,
                        fontSize: 16,
                        fontWeight: FontWeight.w700))),
            AnimatedPositioned(
              duration: Duration(milliseconds: _dragging ? 0 : 300),
              curve: Curves.easeOutBack,
              left: _x.clamp(0.0, max),
              child: GestureDetector(
                onHorizontalDragUpdate: on
                    ? (d) => setState(() {
                          _dragging = true;
                          _x = (_x + d.delta.dx).clamp(0.0, max);
                        })
                    : null,
                onHorizontalDragEnd: on
                    ? (_) {
                        final done = _x > max * 0.85;
                        setState(() {
                          _dragging = false;
                          _x = done ? max : 0;
                        });
                        if (done) _confirm();
                      }
                    : null,
                child: Container(
                  width: 52,
                  height: 52,
                  margin: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                      color: widget.enabled ? widget.color : Colors.grey,
                      shape: BoxShape.circle),
                  child: widget.busy
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2.5))
                      : const Icon(Icons.keyboard_double_arrow_right_rounded,
                          color: Colors.white),
                ),
              ),
            ),
          ]),
        ),
      );
    });
  }
}
