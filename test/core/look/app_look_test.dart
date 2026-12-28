import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/core/theme/status_colors.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';

double _lum(Color c) {
  double f(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

double _contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  test('a new install is playful; unknown names read as playful', () {
    expect(const AppSettings().look, AppLook.toy);
    expect(AppSettings.fromJson(const {}).look, AppLook.toy);
    expect(AppSettings.fromJson(const {'look': 'baroque'}).look, AppLook.toy);
    expect(AppSettings.fromJson(const {'look': 7}).look, AppLook.toy);
  });

  test('the look is remembered', () async {
    final storage = StorageService.inMemory();
    ProviderContainer open() {
      final c = ProviderContainer(
        overrides: [storageProvider.overrideWithValue(storage)],
      );
      addTearDown(c.dispose);
      return c;
    }

    open().read(settingsProvider.notifier).setLook(AppLook.plain);
    await pumpEventQueue();
    final next = open()..read(settingsProvider);
    await pumpEventQueue();
    expect(next.read(settingsProvider).look, AppLook.plain);
  });

  group('playful theme', () {
    final themes = {
      'night': ToyTheme.night,
      'day': ToyTheme.day,
      'oled': ToyTheme.nightOled,
    };
    themes.forEach((name, theme) {
      test('$name: text is readable on the table and on panels', () {
        final s = theme.colorScheme;
        for (final ground in [theme.scaffoldBackgroundColor, s.surface]) {
          expect(_contrast(s.onSurface, ground), greaterThan(7));
          expect(_contrast(s.onSurfaceVariant, ground), greaterThan(4.5));
          expect(_contrast(s.primary, ground), greaterThan(4.5));
          expect(_contrast(s.error, ground), greaterThan(4.5));
        }
        for (final (fg, bg) in [
          (s.onPrimary, s.primary),
          (s.onPrimaryContainer, s.primaryContainer),
          (s.onSecondaryContainer, s.secondaryContainer),
          (s.onTertiaryContainer, s.tertiaryContainer),
          (s.onErrorContainer, s.errorContainer),
          (s.onInverseSurface, s.inverseSurface),
        ]) {
          expect(_contrast(fg, bg), greaterThan(4.5));
        }
      });

      test('$name: every status colour is readable', () {
        final status = theme.extension<StatusColors>()!;
        for (final c in [
          status.live,
          status.connecting,
          status.reconnecting,
          status.offline,
          status.warning,
        ]) {
          expect(_contrast(c, theme.colorScheme.surface), greaterThan(4.5));
          expect(_contrast(c, theme.scaffoldBackgroundColor), greaterThan(3));
        }
      });
    });

    test('OLED black is really black where it covers most', () {
      expect(ToyTheme.nightOled.scaffoldBackgroundColor,
          const Color(0xFF000000));
    });
  });
}
