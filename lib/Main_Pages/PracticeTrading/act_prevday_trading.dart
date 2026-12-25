import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:optionxi/Components/cust_notice_section_icon.dart';
import 'package:optionxi/Helpers/badge_service.dart';
import 'package:optionxi/Main_Pages/PracticeTrading/market_controller.dart';
import 'package:optionxi/Main_Pages/Leaderboard/act_leaderboard.dart';
import 'package:optionxi/VirtualTrading/MainFrags/vt_frag_portfolio.dart';
import 'package:optionxi/VirtualTrading/MainFrags/vt_frag_watchlist.dart';
import 'package:optionxi/VirtualTrading/MainFrags/vt_frag_orders.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PreviousDayTrading extends StatefulWidget {
  final int? initialFragIndex;

  const PreviousDayTrading({super.key, this.initialFragIndex});

  @override
  State<PreviousDayTrading> createState() => _PreviousDayTradingState();
}

class _PreviousDayTradingState extends State<PreviousDayTrading> {
  static const _noticeKey = 'educationalPopupDismissedAt';
  static const _ordersTab = 1;
  static const _portfolioTab = 2;

  late final MarketTimeController _marketTime =
      Get.put(MarketTimeController(), tag: 'practiceTrading');

  late int _index = widget.initialFragIndex ?? 0;
  late final Set<int> _visited = {_index};

  int _ordersBadge = 0;
  int _portfolioBadge = 0;

  @override
  void initState() {
    super.initState();
    _syncBadges();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowNotice());
  }

  /// Clears the badge of the open tab, then reloads both counts.
  Future<void> _syncBadges() async {
    if (_index == _ordersTab) await BadgeService.clearOrdersBadge();
    if (_index == _portfolioTab) await BadgeService.clearPortfolioBadge();

    final orders = await BadgeService.getOrdersBadgeCount();
    final portfolio = await BadgeService.getPortfolioBadgeCount();
    if (!mounted) return;

    setState(() {
      _ordersBadge = orders;
      _portfolioBadge = portfolio;
    });
  }

  void _selectTab(int index) {
    if (index == _index) return;
    HapticFeedback.selectionClick();
    setState(() {
      _index = index;
      _visited.add(index);
    });
    _syncBadges();
  }

  Future<void> _maybeShowNotice() async {
    final prefs = await SharedPreferences.getInstance();
    final last = DateTime.tryParse(prefs.getString(_noticeKey) ?? '');
    if (last != null && DateTime.now().difference(last).inHours < 24) return;
    if (!mounted) return;

    await _showNotice();
    await prefs.setString(_noticeKey, DateTime.now().toIso8601String());
  }

  Future<void> _showNotice() {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "You're practising on previous day data",
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'SEBI and NSE guidelines require virtual trading platforms '
                  "to use previous day data, so prices here aren't live. "
                  'Use it to try out strategies without risking money.',
                  style: GoogleFonts.inter(
                    fontSize: 14.5,
                    height: 1.55,
                    color: colors.onSurface.withOpacity(0.7),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text('Start practising'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _page(int i) {
    switch (i) {
      case 0:
        return FNOPage();
      case 1:
        return OrdersPage(null);
      case 2:
        return PortfolioFragmentPrev(null);
      default:
        return LeaderboardPage(header: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: IndexedStack(
                index: _index,
                children: List.generate(4, (i) {
                  // Watch and Traders keep scroll position. Orders and
                  // Portfolio are rebuilt on each visit so they stay fresh.
                  final keepAlive = i == 0 || i == 3;
                  final show =
                      i == _index || (keepAlive && _visited.contains(i));
                  return show ? _page(i) : const SizedBox.shrink();
                }),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNav(context),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 8, 10),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Practice Trading',
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                    color: colors.onSurface,
                  ),
                ),
                // Permanent data disclosure; tap to read the full notice.
                InkWell(
                  onTap: _showNotice,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.history_rounded,
                            size: 14, color: colors.primary),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Obx(() => Text(
                                'Previous day data, ${_marketTime.displayLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: colors.onSurface.withOpacity(0.65),
                                ),
                              )),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.info_outline_rounded,
                            size: 14,
                            color: colors.onSurface.withOpacity(0.45)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          NoticesSectionIcon(),
        ],
      ),
    );
  }

  Widget _buildBottomNav(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = colors.onSurface.withOpacity(0.55);

    NavigationDestination item(
      String label,
      IconData icon,
      IconData activeIcon, [
      int count = 0,
    ]) {
      Widget badged(IconData data, Color color) => Badge(
            isLabelVisible: count > 0,
            label: Text(count > 99 ? '99+' : '$count'),
            child: Icon(data, color: color),
          );

      return NavigationDestination(
        label: label,
        icon: badged(icon, muted),
        selectedIcon: badged(activeIcon, colors.primary),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: colors.onSurface.withOpacity(0.08)),
        ),
      ),
      child: NavigationBarTheme(
        data: NavigationBarThemeData(
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return GoogleFonts.inter(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? colors.primary : muted,
            );
          }),
        ),
        child: NavigationBar(
          height: 68,
          elevation: 0,
          backgroundColor: theme.scaffoldBackgroundColor,
          surfaceTintColor: Colors.transparent,
          indicatorColor: colors.primary.withOpacity(0.12),
          selectedIndex: _index,
          onDestinationSelected: _selectTab,
          destinations: [
            item('Watch', Icons.visibility_outlined, Icons.visibility_rounded),
            item('Orders', Icons.receipt_long_outlined,
                Icons.receipt_long_rounded, _ordersBadge),
            item('Portfolio', Icons.donut_small_outlined,
                Icons.donut_small_rounded, _portfolioBadge),
            item('Traders', Icons.group_outlined, Icons.group_rounded),
          ],
        ),
      ),
    );
  }
}
