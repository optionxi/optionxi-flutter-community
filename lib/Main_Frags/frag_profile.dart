import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:optionxi/Auth_Service/auth_service.dart';
import 'package:optionxi/Components/cust_contact_us.dart';
import 'package:optionxi/Components/cust_upgrade_to_pro.dart';
import 'package:optionxi/Helpers/open_url.dart';
import 'package:optionxi/Main_Frags/home_sections/sec_broker_list.dart';
import 'package:optionxi/Main_Pages/Achivements/act_achievement_page.dart';
import 'package:optionxi/Main_Pages/Achivements/streak_card_widget.dart';
import 'package:optionxi/Main_Pages/DeployedAlgos/Act_DeployedAlgos.dart';
import 'package:optionxi/Main_Pages/HealthPage/act_health_monitors.dart';
import 'package:optionxi/Main_Pages/Leaderboard/act_leaderboard.dart';
import 'package:optionxi/Main_Pages/Organisation/act_org_onboarding.dart';
import 'package:optionxi/Main_Pages/SubscriptionsRazorpay/act_subscription_razorpay.dart';
import 'package:optionxi/MobileLink/link_phone_screen.dart';
import 'package:optionxi/PushNotification/notifcation_service_firebase.dart';
import 'package:optionxi/Theme/theme_controller.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Design tokens — change these to retheme the whole page.
// One accent colour, flat surfaces, thin borders. No gradients.
// ─────────────────────────────────────────────────────────────────────────────
class _P {
  final bool dark;
  const _P(this.dark);

  Color get bg => dark ? const Color(0xFF0E1013) : const Color(0xFFF6F7F9);
  Color get surface => dark ? const Color(0xFF16191E) : Colors.white;
  Color get surfaceAlt =>
      dark ? const Color(0xFF1D2128) : const Color(0xFFF0F2F5);
  Color get border => dark ? const Color(0xFF262B33) : const Color(0xFFE4E7EC);
  Color get text => dark ? const Color(0xFFF2F4F7) : const Color(0xFF101828);
  Color get muted => dark ? const Color(0xFF8A93A1) : const Color(0xFF667085);

  static const accent = Color(0xFF2F6BFF);
  static const positive = Color(0xFF12B76A);
  static const danger = Color(0xFFE5484D);
}

TextStyle _t(double size, FontWeight w, Color c, {double? height}) =>
    GoogleFonts.inter(fontSize: size, fontWeight: w, color: c, height: height);

// ─────────────────────────────────────────────────────────────────────────────
// Page
// ─────────────────────────────────────────────────────────────────────────────
class TradingProfilePage extends StatefulWidget {
  const TradingProfilePage({Key? key}) : super(key: key);

  @override
  State<TradingProfilePage> createState() => _TradingProfilePageState();
}

class _TradingProfilePageState extends State<TradingProfilePage>
    with SingleTickerProviderStateMixin {
  // One controller drives the gentle entrance of every section
  // and is also handed to the broker section.
  late final AnimationController _controller;

  bool _privacyMode = false;
  final DatabaseReference _db = FirebaseDatabase.instance.ref();
  final User? _user = FirebaseAuth.instance.currentUser;
  final ThemeController themeController = Get.put(ThemeController());

  @override
  void initState() {
    super.initState();
    NotificationServiceFirebase().ensureFreshTokenForAlgos();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();

    _fetchUserData();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // ── Data ───────────────────────────────────────────────────────────────────
  Future<void> _fetchUserData() async {
    try {
      if (_user == null) return;
      final snap = await _db.child('regusers/${_user!.uid}').get();
      if (snap.exists && mounted) {
        final data = snap.value as Map<dynamic, dynamic>;
        setState(() => _privacyMode = data['rg_privacy'] ?? false);
      }
    } catch (_) {}
  }

  Future<void> _updatePrivacySetting(bool value) async {
    HapticFeedback.lightImpact();
    final previous = _privacyMode;
    setState(() => _privacyMode = value); // instant feedback
    try {
      if (_user == null) throw Exception('not signed in');
      await _db.child('regusers/${_user!.uid}/rg_privacy').set(value);
      if (!mounted) return;
      _toast(value
          ? 'You\'ll be hidden from the leaderboard from your next session.'
          : 'You\'ll show on the leaderboard from your next session.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _privacyMode = previous);
      _toast('Couldn\'t save that. Please try again.');
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg, style: _t(13, FontWeight.w500, Colors.white)),
          backgroundColor: const Color(0xFF1D2939),
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
  }

  Future<void> _confirmLogout(_P p) async {
    HapticFeedback.mediumImpact();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Log out?', style: _t(17, FontWeight.w700, p.text)),
        content: Text(
          'You\'ll need to sign in again to use your account.',
          style: _t(14, FontWeight.w400, p.muted, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Stay', style: _t(14, FontWeight.w600, p.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Log out', style: _t(14, FontWeight.w600, _P.danger)),
          ),
        ],
      ),
    );
    if (ok == true) AuthService().logOut();
  }

  void _push(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final p = _P(Theme.of(context).brightness == Brightness.dark);

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _reveal(0, _header(p)),
              const SizedBox(height: 16),

              // Daily streak — tap to see all achievements
              _reveal(
                1,
                GestureDetector(
                  onTap: () => Navigator.pushNamed(context, '/achievements'),
                  child: StreakCard(),
                ),
              ),
              const SizedBox(height: 24),

              _reveal(2, _quickLinks(p)),
              const SizedBox(height: 24),

              _reveal(4, buildBrokerHub(context, _controller)),
              const SizedBox(height: 16),

              _reveal(4, ProUpgradeButton()),
              const SizedBox(height: 28),

              _reveal(
                5,
                _section(p, 'Your account', [
                  _row(
                    p,
                    icon: Icons.workspace_premium_outlined,
                    title: 'My plan',
                    subtitle: 'See your plan and manage billing',
                    onTap: () => _push(const SubscriptionScreenRazorPay()),
                  ),
                  _row(
                    p,
                    icon: Icons.smart_toy_outlined,
                    title: 'Auto-trading',
                    subtitle: 'Strategies that trade for you',
                    onTap: () => _push(const DeployedAlgosScreen()),
                  ),
                  _row(
                    p,
                    icon: Icons.emoji_events_outlined,
                    title: 'Badges & milestones',
                    subtitle: 'Rewards you\'ve earned so far',
                    onTap: () => _push(AchievementsPage()),
                  ),
                  _row(
                    p,
                    icon: FontAwesomeIcons.whatsapp,
                    title: 'WhatsApp updates',
                    subtitle: 'Link your number to get alerts there',
                    trailing: _pill('Set up', _P.positive),
                    onTap: () => _push(LinkPhoneScreen()),
                  ),
                ]),
              ),
              const SizedBox(height: 24),

              _reveal(
                6,
                _section(p, 'Settings', [
                  GetBuilder<ThemeController>(
                    builder: (c) => _row(
                      p,
                      icon: c.isDarkMode
                          ? Icons.dark_mode_outlined
                          : Icons.light_mode_outlined,
                      title: 'Dark theme',
                      subtitle: c.isDarkMode ? 'On' : 'Off',
                      trailing: _switch(c.isDarkMode, (_) {
                        HapticFeedback.lightImpact();
                        c.toggleTheme();
                      }),
                    ),
                  ),
                  _row(
                    p,
                    icon: Icons.visibility_off_outlined,
                    title: 'Hide me from leaderboard',
                    subtitle: 'Others won\'t see your name or rank',
                    trailing: _switch(_privacyMode, _updatePrivacySetting),
                  ),
                ]),
              ),
              const SizedBox(height: 24),

              _reveal(
                7,
                _section(p, 'Help', [
                  _row(
                    p,
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'Chat with us',
                    subtitle: 'Questions or problems? We\'re here',
                    trailing: _pill('Online', _P.positive),
                    onTap: () => showContactOptions(context),
                  ),
                  _row(
                    p,
                    icon: Icons.monitor_heart_outlined,
                    title: 'App status',
                    subtitle: 'Check that everything is working',
                    onTap: () => _push(HealthDashboard()),
                  ),
                  _row(
                    p,
                    icon: Icons.star_outline_rounded,
                    title: 'Rate the app',
                    subtitle: 'Enjoying it? Leave a review',
                    onTap: () => OpenHelper.open_url(
                        'https://play.google.com/store/apps/details?id=com.optionxi.app'),
                  ),
                  _row(
                    p,
                    icon: FontAwesomeIcons.github,
                    title: 'Open-source community',
                    subtitle: 'Built by traders, for traders',
                    onTap: () => OpenHelper.open_url(
                        'https://github.com/optionxi/optionxi-flutter-community'),
                  ),
                ]),
              ),
              const SizedBox(height: 24),

              _reveal(8, _logoutButton(p)),
            ],
          ),
        ),
      ),
    );
  }

  // ── Entrance animation: fade + small slide up, staggered ──────────────────
  Widget _reveal(int index, Widget child) {
    final start = (index * 0.07).clamp(0.0, 0.6);
    final end = (start + 0.4).clamp(0.0, 1.0);
    final anim = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (_, c) => Opacity(
        opacity: anim.value,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - anim.value)),
          child: c,
        ),
      ),
      child: child,
    );
  }

  // ── Header ─────────────────────────────────────────────────────────────────
  Widget _header(_P p) {
    final name = (_user?.displayName?.trim().isNotEmpty ?? false)
        ? _user!.displayName!.trim()
        : 'Trader';
    final photo = _user?.photoURL;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _card(p),
      child: Row(
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: _P.accent.withOpacity(0.12),
            backgroundImage: photo != null ? NetworkImage(photo) : null,
            child: photo == null
                ? Text(
                    name[0].toUpperCase(),
                    style: _t(22, FontWeight.w700, _P.accent),
                  )
                : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _t(18, FontWeight.w700, p.text),
                ),
                if ((_user?.email ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    _user!.email!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _t(13, FontWeight.w400, p.muted),
                  ),
                ],
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _P.positive.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: _P.positive,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Practice mode · virtual money',
                        style: _t(11, FontWeight.w600, _P.positive),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Quick links (two big, simple buttons) ─────────────────────────────────
  Widget _quickLinks(_P p) {
    return Row(
      children: [
        Expanded(
          child: _quickTile(
            p,
            icon: Icons.leaderboard_outlined,
            title: 'Leaderboard',
            subtitle: 'See how you rank',
            onTap: () => _push(LeaderboardPage()),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _quickTile(
            p,
            icon: Icons.groups_outlined,
            title: 'Teams',
            subtitle: 'Trade with a group',
            onTap: () => _push(OrganizationOnboardingPage()),
          ),
        ),
      ],
    );
  }

  Widget _quickTile(
    _P p, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: _card(p),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _iconBox(p, icon),
              const SizedBox(height: 14),
              Text(title, style: _t(14, FontWeight.w600, p.text)),
              const SizedBox(height: 2),
              Text(subtitle, style: _t(12, FontWeight.w400, p.muted)),
            ],
          ),
        ),
      ),
    );
  }

  // ── Grouped list ──────────────────────────────────────────────────────────
  Widget _section(_P p, String label, List<Widget> rows) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      children.add(rows[i]);
      if (i != rows.length - 1) {
        children.add(Divider(
          height: 1,
          thickness: 1,
          indent: 66,
          color: p.border,
        ));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(label, style: _t(13, FontWeight.w600, p.muted)),
        ),
        Container(
          decoration: _card(p),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _row(
    _P p, {
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              onTap();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            _iconBox(p, icon),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: _t(14, FontWeight.w600, p.text)),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: _t(12, FontWeight.w400, p.muted, height: 1.3),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing,
            ],
            if (onTap != null) ...[
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 20, color: p.muted),
            ],
          ],
        ),
      ),
    );
  }

  Widget _logoutButton(_P p) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () => _confirmLogout(p),
        icon: const Icon(Icons.logout_rounded, size: 18, color: _P.danger),
        label: Text('Log out', style: _t(14, FontWeight.w600, _P.danger)),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
          side: BorderSide(color: _P.danger.withOpacity(0.35)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }

  // ── Small building blocks ─────────────────────────────────────────────────
  BoxDecoration _card(_P p) => BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      );

  Widget _iconBox(_P p, IconData icon) => Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: p.surfaceAlt,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 19, color: _P.accent),
      );

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(text, style: _t(11, FontWeight.w600, color)),
      );

  Widget _switch(bool value, ValueChanged<bool> onChanged) => Switch(
        value: value,
        onChanged: onChanged,
        activeColor: Colors.white,
        activeTrackColor: _P.accent,
        inactiveThumbColor: Colors.white,
        inactiveTrackColor: Colors.grey.withOpacity(0.35),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );
}
