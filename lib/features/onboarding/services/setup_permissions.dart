import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';

/// The two things Android must allow for sound that lasts all night. Never
/// throws; what cannot be asked reads as not allowed.
class SetupPermissions {
  const SetupPermissions();

  /// Whether this system has these permissions at all.
  bool get needed => !kIsWeb && Platform.isAndroid;

  Future<bool> notificationsAllowed() => _try(
        () async =>
            await FlutterForegroundTask.checkNotificationPermission() ==
            NotificationPermission.granted,
      );

  /// False when refused.
  Future<bool> askNotifications() => _try(
        () async =>
            await FlutterForegroundTask.requestNotificationPermission() ==
            NotificationPermission.granted,
      );

  Future<bool> batteryAllowed() =>
      _try(() => FlutterForegroundTask.isIgnoringBatteryOptimizations);

  Future<bool> askBattery() =>
      _try(FlutterForegroundTask.requestIgnoreBatteryOptimization);

  Future<bool> _try(Future<bool> Function() ask) async {
    if (!needed) return true;
    try {
      return await ask();
    } catch (e) {
      appLog('SETUP', 'Permission check failed (continuing): $e');
      return false;
    }
  }
}

final setupPermissionsProvider =
    Provider<SetupPermissions>((_) => const SetupPermissions());
