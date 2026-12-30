import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/services/update_checker.dart' show isNewerVersion;
import '../../auth/providers/auth_provider.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../peer/providers/peer_host_provider.dart';
import '../changelog.dart';
import '../news.dart';

/// Storage key of the version that ran last. Belongs to this phone: it is not
/// among the settings that are copied to another.
const kLastVersionKey = 'last_version';

/// The changelog inside the app.
final changelogSourceProvider = Provider<Future<String> Function()>(
    (_) => () => rootBundle.loadString('CHANGELOG.md'));

final whatsNewProvider = NotifierProvider<WhatsNew, News?>(WhatsNew.new);

/// Notices the first start after an update. Holds what the update brought once
/// [take] has handed it out.
class WhatsNew extends Notifier<News?> {
  /// Asked for in this run of the app. What was in the way then may be over by
  /// now, but only another start is a good moment again.
  bool _asked = false;

  @override
  News? build() => null;

  /// Whether to show the page now. True for one start after an update, and
  /// never while a session or the microphone goes on by itself.
  Future<bool> take() async {
    if (_asked) return false;
    _asked = true;
    try {
      if (await _somethingRuns()) return false;
      final running = (await PackageInfo.fromPlatform()).version;
      if (!_isRelease(running)) return false;
      final seen = await ref.read(storageProvider).read(kLastVersionKey);
      if (seen != null && !isNewerVersion(running, seen)) return false;
      final news = newsSince(
        parseChangelog(await ref.read(changelogSourceProvider)()),
        running: running,
        seen: seen,
      );
      // Start may have been tapped meanwhile. Nothing is waited for after this.
      if (!ref.mounted || await _somethingRuns()) return false;
      unawaited(_write(running));
      if (news == null) return false;
      appLog('NEWS', 'Updated from ${seen ?? 'an unknown version'} to $running');
      state = news;
      return true;
    } catch (e) {
      appLog('NEWS', 'Not shown what is new (continuing): $e');
      return false;
    }
  }

  /// Writes down that this version ran, so that only a newer one is an update.
  Future<void> noteVersion() async {
    try {
      final running = (await PackageInfo.fromPlatform()).version;
      if (ref.mounted && _isRelease(running)) await _write(running);
    } catch (e) {
      appLog('NEWS', 'Version not written down (continuing): $e');
    }
  }

  /// Never throws: the page shown once more is the worst that can come of it.
  Future<void> _write(String version) async {
    try {
      await ref.read(storageProvider).write(kLastVersionKey, version);
    } catch (e) {
      appLog('NEWS', 'Version not written down (continuing): $e');
    }
  }

  /// Builds by hand are 0.0.0. After one of those, a release would bring the
  /// whole changelog.
  static bool _isRelease(String version) => isNewerVersion(version, '0.0.0');

  Future<bool> _somethingRuns() async {
    // Storage first. What is waited for here must not make the rest old, and
    // asking the host provider is what brings the sharing back.
    final config = await ref.read(storageProvider).loadPeerHostConfig();
    if (!ref.mounted || config?['autoResume'] == true) return true;
    if (ref.read(authNotifierProvider).value?.resumeMonitoring ?? false) {
      return true;
    }
    if (ref.read(audioPlayerProvider).value?.cameras.isNotEmpty ?? false) {
      return true;
    }
    final host = ref.read(peerHostProvider);
    return host.isRunning || host.isBusy;
  }
}
