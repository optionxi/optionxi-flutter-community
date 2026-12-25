import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:get/get.dart';
import 'package:optionxi/Components/cust_animated_price.dart';
import 'package:optionxi/Components/cust_stock_action_sheet.dart';
import 'package:optionxi/Controllers/watchlist_controller.dart';
import 'package:optionxi/DataModels/dm_stock_model.dart';
import 'package:optionxi/DataModels/sample_stock_symbols.dart';
import 'package:optionxi/Helpers/constants.dart';
import 'package:optionxi/Helpers/volume_formater.dart';
import 'package:optionxi/Main_Pages/AISummary/act_stock_ai_summary.dart';
import 'package:optionxi/Main_Pages/StockPages/act_stock_detail.dart';
import 'package:optionxi/VirtualTradeJournal/add_basket_page.dart';
import 'package:optionxi/Helpers/browser_lite.dart';

class WatchlistItem extends StatefulWidget {
  final DataStockModel stock;

  const WatchlistItem({Key? key, required this.stock}) : super(key: key);

  @override
  State<WatchlistItem> createState() => _WatchlistItemState();
}

class _WatchlistItemState extends State<WatchlistItem> {
  double? previousClose;
  bool? wasUp; // null means no previous state

  @override
  void initState() {
    super.initState();
    previousClose = widget.stock.close;
  }

  @override
  void didUpdateWidget(WatchlistItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stock.close != widget.stock.close) {
      setState(() {
        wasUp = widget.stock.close > oldWidget.stock.close;
        previousClose = oldWidget.stock.close;
      });
    }
  }

  String _getActualStockSymbol(String stock) {
    for (var key in totalStocks.keys) {
      if (key.contains(stock.split(":")[1].split("-")[0])) {
        return key;
      }
    }
    return stock; // fallback if no match found
  }

  /// "NSE:RELIANCE-EQ" -> "RELIANCE"
  String _clean(String raw) => raw.toString().split(":")[1].split("-")[0];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isPositiveChange = widget.stock.pcnt >= 0;
    final controller = Get.find<WatchlistController>();

    return Slidable(
      endActionPane: ActionPane(
        motion: const ScrollMotion(),
        extentRatio: 0.4,
        children: [
          SlidableAction(
            onPressed: (context) => _showStockDialog(widget.stock, context),
            backgroundColor:
                isDark ? const Color(0xFF1E4731) : Colors.green.shade100,
            foregroundColor: isDark ? Colors.green[100] : Colors.green[800],
            icon: Icons.remove_red_eye,
            borderRadius:
                const BorderRadius.horizontal(left: Radius.circular(16)),
          ),
          SlidableAction(
            onPressed: (context) =>
                controller.removeFromWatchlist(widget.stock),
            backgroundColor:
                isDark ? const Color(0xFF4A1F23) : Colors.red.shade100,
            foregroundColor: isDark ? Colors.red[100] : Colors.red[800],
            icon: Icons.delete_rounded,
            borderRadius:
                const BorderRadius.horizontal(right: Radius.circular(16)),
          ),
        ],
      ),
      child: InkWell(
        onTap: () => _showStockDialog(widget.stock, context),
        child: stockLogo(context, isPositiveChange, isDark),
      ),
    );
  }

  Container stockLogo(
      BuildContext context, bool isPositiveChange, bool isDark) {
    final TextStyle priceTextStyle = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
    );

    return Container(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            CachedNetworkImage(
              height: 48,
              width: 48,
              imageUrl: Constants.OptionXiS3Loc +
                  widget.stock.symbol.split("-")[0].split(":")[1] +
                  ".png",
              fit: BoxFit.cover,
              placeholder: (context, url) => ClipRRect(
                borderRadius: BorderRadius.circular(25),
                child: Image.asset(
                  'assets/images/stockdefault.png',
                  fit: BoxFit.cover,
                ),
              ),
              errorWidget: (context, url, error) => ClipRRect(
                borderRadius: BorderRadius.circular(25),
                child: Image.asset(
                  'assets/images/stockdefault.png',
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 16),

            // Stock Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _clean(widget.stock.symbol),
                        style: TextStyle(
                          color: Theme.of(context).textTheme.titleLarge?.color,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      AnimatedPriceWidget(
                        price: widget.stock.close,
                        previousPrice: previousClose,
                        wasUp: wasUp,
                        style: priceTextStyle,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          "Vol: " + formatVolume(widget.stock.vol),
                          style: TextStyle(
                            color:
                                Theme.of(context).textTheme.titleSmall?.color,
                            fontSize: 13,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isPositiveChange
                              ? (isDark ? Colors.green[900] : Colors.green[50])
                              : (isDark ? Colors.red[900] : Colors.red[50]),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          widget.stock.percentChangeFormatted,
                          style: TextStyle(
                            color: isPositiveChange
                                ? (isDark
                                    ? Colors.green[100]
                                    : Colors.green[700])
                                : (isDark ? Colors.red[100] : Colors.red[700]),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Shared sheet (same one the Search page uses) ──
  void _showStockDialog(DataStockModel stock, BuildContext context) {
    final controller = Get.find<WatchlistController>();
    final clean = _clean(stock.symbol);
    final price = stock.close.toDouble();
    final pct = stock.pcnt.toDouble();
    // Yesterday's close, worked out from today's price and % change.
    final prev = pct > -100 ? price / (1 + pct / 100) : null;

    showStockActionSheet(
      context,
      data: StockSheetData(
        symbol: clean,
        price: price,
        changePct: pct,
        prevClose: prev,
        high: stock.high.toDouble(),
        low: stock.low.toDouble(),
        volume: stock.vol.toDouble(),
      ),
      // Everything here is already watchlisted; tapping removes it.
      isWatchlisted: true,
      closeAfterWatchlistToggle: true,
      onToggleWatchlist: () => controller.removeFromWatchlist(stock),
      onAddToBasket: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => AddToBasketPage(stock: stock)),
      ),
      onChart: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BrowserLite_V(
              "https://in.tradingview.com/chart/?symbol=NSE%3A$clean"),
        ),
      ),
      onAskAi: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => StockAiAnalysisPage(symbol: clean)),
      ),
      onDetails: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StockDetailPage(
            stockname: _getActualStockSymbol(stock.symbol),
          ),
        ),
      ),
    );
  }
}
