import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/logging/app_logger.dart';
import 'core/look/app_look.dart';
import 'core/providers/settings_provider.dart';
import 'core/router/app_router.dart';
import 'core/services/foreground_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/toy_theme.dart';
import 'features/desktop_control/control_protocol.dart';
import 'features/desktop_control/control_server.dart';
import 'features/desktop_control/monitoring_control_target.dart';
import 'features/monitoring/helpers/session_status.dart';
import 'features/monitoring/providers/audio_player_provider.dart';
import 'features/peer/providers/peer_host_provider.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  ControlServer? _controlServer;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && Platform.isAndroid) {
      FlutterForegroundTask.addTaskDataCallback(_onTaskData);
    }
    _startDesktopControl();
  }

  @override
  void dispose() {
    if (!kIsWeb && Platform.isAndroid) {
      FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    }
    _controlServer?.stop();
    super.dispose();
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
            notificationButtons: const [
              NotificationButton(id: 'pause', text: 'Pause'),
              NotificationButton(id: 'stop', text: 'Stop'),
            ],
          );
        } else {
          notifier.muteAll();
          ForegroundServiceManager.updateNotification(
            title: 'Paused',
            text: 'All cameras muted',
            notificationButtons: const [
              NotificationButton(id: 'pause', text: 'Resume'),
              NotificationButton(id: 'stop', text: 'Stop'),
            ],
          );
        }
      } catch (e) {
        appLog('FGS', 'Error handling pause: $e');
      }
    } else if (data == 'stop') {
      try {
        notifier.stopMonitoringAndCleanup();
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

  String _currentNotificationTitle() => sessionNotificationTitle(
    resolveSessionStatus(ref.read(audioPlayerProvider)),
  );

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final settings = ref.watch(settingsProvider);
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
