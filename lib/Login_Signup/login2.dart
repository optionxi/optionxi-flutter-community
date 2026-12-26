import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:optionxi/Auth_Service/auth_service.dart';
import 'package:optionxi/DB_Services/database_read.dart';
import 'package:optionxi/DataModels/dm_reg_users.dart';
import 'package:optionxi/Helpers/constants.dart';
import 'package:optionxi/Helpers/date_conversion.dart';
import 'package:optionxi/Helpers/global_snackbar_get.dart';
import 'package:optionxi/components/cust_xi_fox.dart';

const _purple = Color(0xFF4C0185); // same as splash
const _orange = Color(0xFFF47B20); // Xi's fur
const _foxSize = 132.0;
const _foxVisible = 112.0; // the rest stays hidden behind the sheet

class ModernLoginPage extends StatefulWidget {
  const ModernLoginPage({super.key});

  @override
  State<ModernLoginPage> createState() => _ModernLoginPageState();
}

class _ModernLoginPageState extends State<ModernLoginPage>
    with SingleTickerProviderStateMixin {
  late final _intro = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));
  late final _rise = CurvedAnimation(
      parent: _intro,
      curve: const Interval(.3, .85, curve: Curves.easeOutBack));
  late final _grip = CurvedAnimation(
      parent: _intro, curve: const Interval(.75, 1, curve: Curves.easeOutBack));

  String? _busy; // provider currently signing in

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _intro.value = 1;
    } else if (_intro.isDismissed) {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _rise.dispose();
    _grip.dispose();
    _intro.dispose();
    super.dispose();
  }

  Future<void> _signIn(String provider, Future<void> Function() auth) async {
    if (_busy != null) return;
    HapticFeedback.lightImpact();
    setState(() => _busy = provider);
    try {
      await auth();
      final current = FirebaseAuth.instance.currentUser;
      if (current != null) {
        final dates = Date_Conversions();
        final user = dm_reg_user()
          ..rgEmail = current.email
          ..rgName = current.displayName
          ..rgImage = current.photoURL
          ..rgTimeinmill = dates.getTimeinmill()
          ..rgTime = dates.getCurrentDate(Constants.TIME_format)
          ..rgDate = dates.getCurrentDate(Constants.DATE_format);
        await DatabaseReadService().getUserDetail(current.uid, user);
        return; // keep the spinner while the app navigates away
      }
    } catch (e, s) {
      debugPrint('$provider sign-in failed: $e\n$s');
      GlobalSnackBarGet().showGetError(
        "Sign-in failed",
        "Couldn't sign in with $provider. Please try again.",
      );
    }
    if (mounted) setState(() => _busy = null);
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _purple,
        body: CustomPaint(
          painter: _RingsPainter(),
          child: CustomScrollView(
            physics: const ClampingScrollPhysics(),
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _headline()),
                    _fox(),
                    _sheet(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headline() => SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 40, 28, 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Image.asset('assets/images/option_xi_w.png', height: 44),
              const SizedBox(height: 24),
              const Text(
                'Learn the market before you risk a rupee',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.8,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Practise trading with virtual money.',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: .75), fontSize: 16),
              ),
            ],
          ),
        ),
      );

  /// Xi pops up from behind the sheet.
  Widget _fox() => SizedBox(
        height: _foxVisible,
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minWidth: 0,
          minHeight: 0,
          maxHeight: _foxSize,
          child: AnimatedBuilder(
            animation: _rise,
            builder: (_, child) => Transform.translate(
              offset: Offset(0, _foxSize * (1 - _rise.value)),
              child: child,
            ),
            child: const XiFox(size: _foxSize),
          ),
        ),
      );

  Widget _sheet(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(
              24, 36, 24, 20 + MediaQuery.of(context).padding.bottom),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _button(
                    provider: 'Google',
                    icon: SvgPicture.asset(
                        'assets/illustrations/google_logo.svg',
                        width: 20,
                        height: 20),
                    background: colors.surface,
                    foreground: colors.onSurface,
                    border: colors.outlineVariant,
                    auth: () => AuthService().signInWithGoogle(),
                  ),
                  if (Platform.isIOS) ...[
                    const SizedBox(height: 12),
                    _button(
                      provider: 'Apple',
                      icon: Icon(Icons.apple, size: 24, color: colors.surface),
                      background: colors.onSurface,
                      foreground: colors.surface,
                      border: colors.onSurface,
                      auth: () => AuthService().signInWithApple(),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text(
                    'For education only, not investment advice.\n'
                    'By continuing you agree to our Terms and Privacy Policy.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Xi's paws, gripping the edge of the sheet
        Positioned(
          top: -11,
          left: 0,
          right: 0,
          child: ScaleTransition(
            scale: _grip,
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [_Paw(), SizedBox(width: 62), _Paw()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _button({
    required String provider,
    required Widget icon,
    required Color background,
    required Color foreground,
    required Color border,
    required Future<void> Function() auth,
  }) {
    final loading = _busy == provider;

    return FilledButton(
      onPressed: _busy == null ? () => _signIn(provider, auth) : null,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: background.withValues(alpha: .7),
        disabledForegroundColor: foreground.withValues(alpha: .6),
        side: BorderSide(color: border, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: 24,
            child: Center(
              child: loading
                  ? CircularProgressIndicator(
                      strokeWidth: 2.5, color: foreground)
                  : icon,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            loading ? 'Signing in…' : 'Continue with $provider',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _Paw extends StatelessWidget {
  const _Paw();

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 22,
        decoration: BoxDecoration(
          color: _orange,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: Colors.white, width: 2),
        ),
      );
}

/// Faint rings, carried over from the splash.
class _RingsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * .62);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 28
      ..color = Colors.white.withValues(alpha: .05);
    for (final r in const [110.0, 190.0, 270.0, 350.0, 430.0]) {
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => false;
}
