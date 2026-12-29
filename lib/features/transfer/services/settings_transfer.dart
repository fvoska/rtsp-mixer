import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/settings_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../monitoring/providers/session_history_provider.dart';
import '../../monitoring/providers/video_views_provider.dart';
import '../../toy/providers/channel_dress_provider.dart';
import '../models/settings_bundle.dart';

/// Gathers what is worth taking to another phone, and puts it in place there.
class SettingsTransfer {
  SettingsTransfer(this._ref);

  final Ref _ref;

  /// Other stream settings or another console would cut a running session off.
  bool get isListening =>
      (_ref.read(audioPlayerProvider).value?.cameras.isNotEmpty ?? false) ||
      _ref.read(sessionHistoryProvider).value?.current != null;

  /// [withCameras] adds how to reach them, passwords included.
  Future<SettingsBundle> collect({required bool withCameras}) async {
    final cameras = _ref.read(cameraNotifierProvider).value;
    final all = cameras?.cameras ?? const [];
    // A paired phone lets in the one it was paired with and nobody else.
    final phones = {for (final c in all) if (c.isPeer) c.id};
    Map<String, T> known<T>(Map<String, T> of) => {
          for (final e in of.entries)
            if (!phones.contains(e.key)) e.key: e.value,
        };
    CameraAccess? access;
    if (withCameras) {
      final storage = _ref.read(storageProvider);
      final console = await storage.loadCredentials();
      access = CameraAccess(
        host: console?.host,
        apiKey: console?.apiKey,
        remoteHost: await storage.loadRemoteHost(),
        cameras: [
          for (final c in all)
            if (c.isManual && c.defaultStreamUrl != null) c,
        ],
      );
    }
    final settings = _ref.read(settingsProvider);
    return SettingsBundle(
      settings: settings.copyWith(cameraOrder: [
        for (final id in settings.cameraOrder)
          if (!phones.contains(id)) id,
      ]),
      dresses: known(_ref.read(channelDressProvider)),
      views: known(_ref.read(videoViewsProvider)),
      selected: withCameras
          ? {...?cameras?.selectedIds.where((id) => !phones.contains(id))}
          : const {},
      access: access == null || access.isEmpty ? null : access,
    );
  }

  /// Whether [bundle] brings another console than the one in use.
  bool replacesConsole(SettingsBundle bundle) {
    final now = _ref.read(authNotifierProvider).value?.host;
    final next = normalizeHostInput(bundle.access?.host);
    return now != null && next != null && now != next;
  }

  /// Puts [bundle] in place. False, and nothing changed, while listening.
  Future<bool> apply(SettingsBundle bundle) async {
    if (isListening) return false;
    appLog('SETTINGS', 'Taking over settings from another phone or a file');
    await _ref.read(settingsProvider.notifier).adopt(bundle.settings);
    await _ref.read(channelDressProvider.notifier).adopt(bundle.dresses);
    await _ref.read(videoViewsProvider.notifier).adopt(bundle.views);
    final access = bundle.access;
    if (access != null) await _applyAccess(access, bundle.selected);
    return true;
  }

  Future<void> _applyAccess(CameraAccess access, Set<String> selected) async {
    final auth = _ref.read(authNotifierProvider.notifier);
    final cameras = _ref.read(cameraNotifierProvider.notifier);
    final storage = _ref.read(storageProvider);
    final host = normalizeHostInput(access.host), key = access.apiKey;
    final before = await storage.loadCredentials();
    if (host != null && key != null) {
      final other = before?.host != host || before?.apiKey != key;
      await cameras.adopt(
        cameras: access.cameras,
        selected: selected,
        otherConsole: other,
      );
      await auth.adoptConsole(
        host: host,
        apiKey: key,
        remoteHost: normalizeHostInput(access.remoteHost) ??
            (other ? null : await storage.loadRemoteHost()),
      );
      return;
    }
    // Only addresses. A console that is in use here stays, and so do its rooms.
    await cameras.adopt(
      cameras: access.cameras,
      selected: {
        ...selected,
        if (before != null) ...await storage.loadSelectedCameraIds(),
      },
      otherConsole: false,
    );
    final state = _ref.read(authNotifierProvider).value;
    if (!(state?.isAuthenticated ?? false)) await auth.skipUnifi();
    final remote = normalizeHostInput(access.remoteHost);
    if (remote != null &&
        (_ref.read(authNotifierProvider).value?.remoteHost == null)) {
      await auth.updateRemoteHost(remote);
    }
  }
}

final settingsTransferProvider =
    Provider<SettingsTransfer>((ref) => SettingsTransfer(ref));

/// Whether the app listens, kept up to date: pages switch their buttons off
/// and on with it.
bool watchListening(WidgetRef ref) {
  ref
    ..watch(audioPlayerProvider
        .select((s) => s.value?.cameras.isNotEmpty ?? false))
    ..watch(sessionHistoryProvider.select((s) => s.value?.current != null));
  return ref.watch(settingsTransferProvider).isListening;
}
