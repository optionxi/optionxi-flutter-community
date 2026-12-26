import 'dart:async';
import 'dart:io';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:optionxi/Helpers/open_url.dart';
import 'package:optionxi/Helpers/update_helper.dart';

enum _Phase { none, optional, forced, downloading, ready }

/// Sits above the Navigator, so a forced update can't be skipped by
/// back button, deep link or notification tap.
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.child});

  final Widget child;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  final _rc = FirebaseRemoteConfig.instance;
  StreamSubscription<InstallStatus>? _sub;
  _Phase _phase = _Phase.none;
  bool _busy = false;
  bool _checking = false;
  bool _dismissed = false; // "Later" lasts until the app is restarted

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid) {
      _sub = InAppUpdate.installUpdateListener.listen(
        _onInstallStatus,
        onError: (Object e) => debugPrint('Install status error: $e'),
      );
    }
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _init() async {
    try {
      await _rc.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 10),
        minimumFetchInterval:
            kDebugMode ? Duration.zero : const Duration(hours: 1),
      ));
      await _rc.setDefaults(const {
        'latest_version': 0,
        'min_version': 0,
        'Message': 'A new version of OptionXi is available.',
        'androidlink':
            'https://play.google.com/store/apps/details?id=com.optionxi.app',
        'ioslink': 'https://apps.apple.com/in/app/optionxi/id6447514602',
      });
    } catch (e) {
      debugPrint('Remote Config setup error: $e');
    }
    await _check();
  }

  Future<AppUpdateInfo?> _playInfo() async {
    if (!Platform.isAndroid) return null;
    try {
      return await InAppUpdate.checkForUpdate();
    } catch (e) {
      debugPrint('Play update check failed: $e'); // normal for sideloads
      return null;
    }
  }

  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    try {
      try {
        await _rc.fetchAndActivate();
      } catch (e) {
        debugPrint('Remote Config fetch error: $e'); // use cached values
      }

      final current = await getBuildNumber();
      final info = await _playInfo();
      if (!mounted) return;

      if (current < _rc.getInt('min_version')) {
        setState(() => _phase = _Phase.forced);
        // Resume an immediate update that was interrupted.
        if (info?.updateAvailability ==
            UpdateAvailability.developerTriggeredUpdateInProgress) {
          await InAppUpdate.performImmediateUpdate();
        }
        return;
      }

      if (info?.installStatus == InstallStatus.downloaded) {
        setState(() => _phase = _Phase.ready);
        return;
      }
      if (_phase == _Phase.downloading) return;

      // Android: trust Play (respects staged rollout).
      // iOS or Play unavailable: trust Remote Config.
      final available = info != null
          ? info.updateAvailability == UpdateAvailability.updateAvailable
          : current < _rc.getInt('latest_version');

      //to test
      // final available = true;

      setState(() =>
          _phase = available && !_dismissed ? _Phase.optional : _Phase.none);
    } catch (e) {
      debugPrint('Update check error: $e');
    } finally {
      _checking = false;
    }
  }

  void _onInstallStatus(InstallStatus status) {
    if (!mounted || _phase == _Phase.forced) return;
    final next = switch (status) {
      InstallStatus.pending || InstallStatus.downloading => _Phase.downloading,
      InstallStatus.downloaded => _Phase.ready,
      InstallStatus.failed || InstallStatus.canceled => _Phase.optional,
      _ => null,
    };
    if (next != null) setState(() => _phase = next);
  }

  Future<void> _update() async {
    if (_busy) return;
    setState(() => _busy = true);
    final forced = _phase == _Phase.forced;
    var handled = false;
    try {
      final info = await _playInfo(); // Play needs fresh info per attempt
      if (info != null &&
          info.updateAvailability != UpdateAvailability.updateNotAvailable) {
        if (forced && info.immediateUpdateAllowed) {
          final result = await InAppUpdate.performImmediateUpdate();
          handled = result != AppUpdateResult.inAppUpdateFailed;
        } else if (!forced && info.flexibleUpdateAllowed) {
          final result = await InAppUpdate.startFlexibleUpdate();
          handled = result != AppUpdateResult.inAppUpdateFailed;
        }
      }
    } catch (e) {
      debugPrint('Play update failed: $e');
    }
    if (!handled) {
      OpenHelper.open_url(
          _rc.getString(Platform.isIOS ? 'ioslink' : 'androidlink'));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final forced = _phase == _Phase.forced;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(excluding: forced, child: widget.child),
        if (forced)
          Positioned.fill(child: BlockSemantics(child: _forcedScreen(context)))
        else if (_phase != _Phase.none)
          Positioned(
            left: 12,
            right: 12,
            bottom: 88, // clears the bottom nav bar
            child: SafeArea(top: false, child: _card(context)),
          ),
      ],
    );
  }

  Widget _forcedScreen(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.system_update,
                    size: 64, color: theme.colorScheme.primary),
                const SizedBox(height: 24),
                Text('Update required', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 12),
                Text(
                  'This version of OptionXi is no longer supported.\n\n'
                  '${_rc.getString('Message')}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy ? null : _update,
                    child: const Text('Update now'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext context) {
    final theme = Theme.of(context);
    final (title, body) = switch (_phase) {
      _Phase.downloading => (
          'Downloading update',
          'You can keep using the app.'
        ),
      _Phase.ready => ('Update ready', 'Restart to finish installing.'),
      _ => ('Update available', _rc.getString('Message')),
    };

    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(16),
      color: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            if (_phase == _Phase.downloading) const LinearProgressIndicator(),
            if (_phase == _Phase.optional)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => setState(() {
                      _dismissed = true;
                      _phase = _Phase.none;
                    }),
                    child: const Text('Later'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _busy ? null : _update,
                    child: const Text('Update'),
                  ),
                ],
              ),
            if (_phase == _Phase.ready)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: InAppUpdate.completeFlexibleUpdate,
                  child: const Text('Restart'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
