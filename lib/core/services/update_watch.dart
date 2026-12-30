import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../features/auth/providers/auth_provider.dart' show storageProvider;
import '../logging/app_logger.dart';
import 'update_checker.dart';

const _tag = 'UPDATE';

/// Whether the app looks for updates by itself. Not under `flutter test`.
final updateWatchEnabledProvider = Provider<bool>((_) => !updateCheckDisabled);

final updateClockProvider =
    Provider<DateTime Function()>((_) => DateTime.now);

final updateWatchProvider =
    NotifierProvider<UpdateWatch, UpdateStatus>(UpdateWatch.new);

/// How a check went.
enum UpdateAnswer { newer, current, failed }

@immutable
class UpdateStatus {
  const UpdateStatus({this.latest, this.currentVersion = '', this.dismissed});

  /// The newest release as of the last check that got an answer.
  final AppUpdate? latest;
  final String currentVersion;

  /// The version whose strip was closed.
  final String? dismissed;

  /// The release to update to, also when its strip was closed.
  AppUpdate? get newer => _select(null);

  /// The release the strip tells about.
  AppUpdate? get offered => _select(dismissed);

  AppUpdate? _select(String? dismissed) => selectUpdate(
        latest: latest,
        currentVersion: currentVersion,
        dismissedVersion: dismissed,
      );
}

/// Looks for a newer version: at the start, now and then while the app is on
/// screen, and when it comes back to it. Never with the screen off, where
/// nobody would see the answer and a night is long.
class UpdateWatch extends Notifier<UpdateStatus> {
  static const every = Duration(hours: 6);
  static const afterFailure = Duration(minutes: 15);

  /// How old the last check has to be when the app comes back on screen.
  static const onReturn = Duration(hours: 1);

  /// The same after a failure. Coming back often means that the WiFi was just
  /// switched on.
  static const onReturnAfterFailure = Duration(minutes: 1);

  AppLifecycleListener? _lifecycle;
  Timer? _timer;
  Future<UpdateAnswer>? _checking;
  bool _onScreen = true;
  bool _knowsDismissed = false;

  DateTime? _last;
  bool _failed = false;

  @override
  UpdateStatus build() {
    if (ref.read(updateWatchEnabledProvider)) {
      _onScreen = _isOnScreen(WidgetsBinding.instance.lifecycleState);
      _lifecycle = AppLifecycleListener(onStateChange: _onState);
      ref.onDispose(() {
        _lifecycle?.dispose();
        _timer?.cancel();
      });
      Future.microtask(() {
        if (ref.mounted) check();
      });
    }
    return const UpdateStatus();
  }

  static bool _isOnScreen(AppLifecycleState? state) => switch (state) {
        null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
        _ => false,
      };

  /// Goes by the state, not by `onShow`: when Android closed the window during
  /// a session, a new one begins with `resumed` and `onShow` never comes.
  void _onState(AppLifecycleState state) {
    final onScreen = _isOnScreen(state);
    if (onScreen == _onScreen) return;
    _onScreen = onScreen;
    if (onScreen) {
      _onReturn();
    } else {
      _timer?.cancel();
    }
  }

  void _onReturn() {
    final last = _last;
    // The first check is still on its way.
    if (last == null) return;
    final age = _now.difference(last);
    // Negative when the clock of the phone was set back.
    if (age.isNegative || age >= (_failed ? onReturnAfterFailure : onReturn)) {
      unawaited(check());
    } else {
      _plan();
    }
  }

  DateTime get _now => ref.read(updateClockProvider)();

  void _plan() {
    _timer?.cancel();
    final last = _last;
    if (_lifecycle == null || !_onScreen || last == null) return;
    final wait = (_failed ? afterFailure : every) - _now.difference(last);
    _timer = Timer(wait.isNegative ? Duration.zero : wait, check);
  }

  /// Asks now. A check that is already on its way answers for this one too.
  /// Never throws; a failure leaves what is known as it is.
  Future<UpdateAnswer> check() =>
      _checking ??= _check().whenComplete(() => _checking = null);

  Future<UpdateAnswer> _check() async {
    var answer = UpdateAnswer.failed;
    try {
      final currentVersion = (await PackageInfo.fromPlatform()).version;
      // Before anything can be offered.
      final dismissed = _knowsDismissed ? null : await _readDismissed();
      final latest = await ref.read(updateCheckerProvider).fetchLatestRelease();
      if (!ref.mounted) return answer;
      state = UpdateStatus(
        latest: latest ?? state.latest,
        currentVersion: currentVersion,
        dismissed: state.dismissed ?? dismissed,
      );
      _knowsDismissed = true;
      if (latest != null) {
        answer = state.newer == null ? UpdateAnswer.current : UpdateAnswer.newer;
      }
      appLog(_tag, 'Running $currentVersion, check: ${answer.name}');
    } catch (e) {
      appLog(_tag, 'Update check failed (continuing): $e');
    }
    if (ref.mounted) {
      _last = _now;
      _failed = answer == UpdateAnswer.failed;
      _plan();
    }
    return answer;
  }

  Future<String?> _readDismissed() async {
    try {
      return await ref.read(storageProvider).read(kDismissedUpdateVersionKey);
    } catch (e) {
      appLog(_tag, 'Could not read the dismissed version: $e');
      return null;
    }
  }

  /// Closes the strip for the version it offers. The next one shows again.
  void dismiss() {
    final version = state.offered?.version;
    if (version == null) return;
    state = UpdateStatus(
      latest: state.latest,
      currentVersion: state.currentVersion,
      dismissed: version,
    );
    unawaited(rememberDismissedUpdate(ref.read(storageProvider), version));
  }
}
