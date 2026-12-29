import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/logging/app_logger.dart';
import 'core/look/app_look.dart';
import 'core/look/look_launcher.dart';
import 'core/providers/settings_provider.dart';
import 'core/router/app_router.dart';
import 'core/services/foreground_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/toy_theme.dart';
import 'features/backup/providers/google_backup_provider.dart';
import 'features/desktop_control/control_protocol.dart';
import 'features/desktop_control/control_server.dart';
import 'features/desktop_control/monitoring_control_target.dart';
import 'features/monitoring/helpers/session_starter.dart';
import 'features/monitoring/helpers/session_status.dart';
import 'features/monitoring/providers/audio_player_provider.dart';
import 'features/peer/providers/peer_host_provider.dart';
import 'features/monitoring/providers/media_volume_provider.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  ControlServer? _controlServer;
  final _lookLauncher = LookLauncher();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!kIsWeb && Platform.isAndroid) {
      FlutterForegroundTask.addTaskDataCallback(_onTaskData);
    }
    _startDesktopControl();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (!kIsWeb && Platform.isAndroid) {
      FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    }
    _controlServer?.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Sends nothing when nothing changed; repeats what got lost.
    if (state == AppLifecycleState.resumed && mounted) _syncLauncher();
  }

  /// The launcher icon and the splash follow the look, but never while the app
  /// listens or serves as a microphone: changing them can close its task.
  void _syncLauncher() {
    try {
      final settings = ref.read(settingsProvider);
      final player = ref.read(audioPlayerProvider);
      final session = player.value;
      final host = ref.read(peerHostProvider);
      unawaited(_lookLauncher.update(
        look: settings.look,
        match: settings.matchLauncher,
        busy: player.isLoading ||
            session == null ||
            session.cameras.isNotEmpty ||
            host.isRunning ||
            host.isBusy,
      ));
    } catch (e) {
      appLog('LOOK', 'Launcher not updated (continuing): $e');
    }
  }

  /// Linux: answer the Omarchy bar widget (linux/omarchy-plugin) on a private
  /// Unix socket. Off under `flutter test`; a failure just means no widget.
  void _startDesktopControl() {
    try {
      if (kIsWeb ||
          !Platform.isLinux ||
          Platform.environment.containsKey('FLUTTER_TEST')) {
        return;
      }
      final path = defaultControlSocketPath();
      if (path == null) return;
      final target = MonitoringControlTarget(
        read: () => ref.read(audioPlayerProvider).value,
        setVolume: (i, v) =>
            ref.read(audioPlayerProvider.notifier).setVolume(i, v),
        toggleMute: (i) => ref.read(audioPlayerProvider.notifier).toggleMute(i),
      );
      final server = ControlServer(
        path: path,
        handle: (line) => handleControlRequest(line, target),
      );
      _controlServer = server;
      server.start();
    } catch (e) {
      appLog('CONTROL', 'not started (continuing): $e');
    }
  }

  void _onTaskData(Object data) {
    appLog('FGS', 'Received task data: $data (${data.runtimeType})');
    final notifier = ref.read(audioPlayerProvider.notifier);
    if (data == 'pause') {
      try {
        if (notifier.isAllMuted) {
          notifier.unmuteAll();
          ForegroundServiceManager.updateNotification(
            // Un-pausing returns to whatever the streams are actually doing —
            // it does not promise "Listening".
            title: _currentNotificationTitle(),
            text: _currentNotificationText(),
            notificationButtons:
                ForegroundServiceManager.monitorButtons(paused: false),
          );
        } else {
          notifier.muteAll();
          ForegroundServiceManager.updateNotification(
            title: 'Paused',
            text: 'All rooms muted',
            notificationButtons:
                ForegroundServiceManager.monitorButtons(paused: true),
          );
        }
      } catch (e) {
        appLog('FGS', 'Error handling pause: $e');
      }
    } else if (data == 'stop') {
      try {
        ref.read(sessionStarterProvider).stop();
      } catch (e) {
        appLog('FGS', 'Error handling stop: $e');
      }
    } else if (data == 'stop_host') {
      try {
        ref.read(peerHostProvider.notifier).stop();
      } catch (e) {
        appLog('FGS', 'Error handling stop_host: $e');
      }
    }
  }

  String _currentNotificationText() {
    final monState = ref.read(audioPlayerProvider).value;
    if (monState == null) return 'Monitoring';
    return sessionNotificationText(monState.cameras);
  }

  String _currentNotificationTitle() =>
      monitorTitle(ref.read(audioPlayerProvider).value?.cameras ?? const [],
          lowVolume: ref.read(lowVolumeProvider));

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final settings = ref.watch(settingsProvider);
    // The state changes many times a second; only these matter here.
    ref.listen(
      audioPlayerProvider.select(
          // A start fills the session before it opens the first room.
          (s) =>
              s.isLoading || s.value == null || s.value!.cameras.isNotEmpty),
      (_, _) => _syncLauncher(),
    );
    ref.listen(
      peerHostProvider.select((s) => s.isRunning || s.isBusy),
      (_, _) => _syncLauncher(),
    );
    ref.listen(
      settingsProvider.select((s) => (s.look, s.matchLauncher)),
      (_, _) => _syncLauncher(),
    );
    // Keeps it at work; it shows itself only on its own page.
    ref.listen(googleBackupProvider, (_, _) {});
    final isToy = settings.look == AppLook.toy;
    final Widget app = MaterialApp.router(
      title: 'Roomtone',
      theme: isToy ? ToyTheme.day : AppTheme.light,
      // The OLED variant is chosen here, not via themeMode, so it applies to
      // OS-resolved dark (ThemeMode.system) exactly as it does to the
      // explicitly-chosen Dark setting.
      darkTheme: isToy
          ? ToyTheme.darkFor(oled: settings.oledDark)
          : AppTheme.darkFor(oled: settings.oledDark),
      themeMode: settings.themeMode,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
    // WithForegroundTask is an Android-only widget — wrapping with it on
    // Windows/web would reach into flutter_foreground_task at runtime.
    return (!kIsWeb && Platform.isAndroid)
        ? WithForegroundTask(child: app)
        : app;
  }
}
