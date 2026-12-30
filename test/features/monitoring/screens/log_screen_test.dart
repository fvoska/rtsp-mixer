import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/logging/app_logger.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/features/monitoring/screens/log_screen.dart';

import '../../../support/logging.dart';

Future<void> _pumpLogs(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const LogScreen(),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  // LogScreen renders the global AppLogger buffer and registers a listener on
  // it, so without this each test starts with whatever earlier tests logged.
  installAppLoggerTestIsolation();

  group('LogScreen header (consistency refactor)', () {
    testWidgets('the title is the static "Logs", no dynamic count',
        (tester) async {
      // Dynamic counts ("Logs (123)") cause the title's width to shift as
      // entries are appended. The count moved off the title.
      await _pumpLogs(tester);
      expect(find.text('Logs'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) {
          if (w is! Text) return false;
          final s = w.data ?? '';
          return s.startsWith('Logs (');
        }),
        findsNothing,
      );
    });

    testWidgets('header has a single PopupMenuButton instead of two icons',
        (tester) async {
      // Auto-scroll + copy-to-clipboard collapsed into one overflow menu so
      // the action area matches the other tabs (none → at most one trailing).
      // PopupMenuButton is generic over a private enum, so we match by
      // runtimeType-name rather than the strongly-typed `byType`.
      await _pumpLogs(tester);
      final popupFinder = find.byWidgetPredicate(
        (w) => w.runtimeType.toString().startsWith('PopupMenuButton'),
      );
      expect(
        popupFinder,
        findsOneWidget,
      );
    });

    testWidgets('opens at the newest line', (tester) async {
      for (var i = 0; i < 200; i++) {
        appLog('AUDIO', 'line number $i.');
      }
      await _pumpLogs(tester);
      expect(find.textContaining('line number 199.'), findsOneWidget);
      expect(find.textContaining('line number 0.'), findsNothing);
    });

    testWidgets('the filter narrows the lines and says when none is left',
        (tester) async {
      appLog('AUDIO', 'Nursery is now playing');
      appLog('FGS', 'Service started');
      await _pumpLogs(tester);
      await tester.enterText(find.byType(TextField), 'audio');
      await tester.pump();
      expect(find.textContaining('Nursery is now playing'), findsOneWidget);
      expect(find.textContaining('Service started'), findsNothing);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump();
      expect(find.text('No line contains "zzz"'), findsOneWidget);
    });

    testWidgets('overflow menu exposes both auto-scroll and copy actions',
        (tester) async {
      await _pumpLogs(tester);
      final popupFinder = find.byWidgetPredicate(
        (w) => w.runtimeType.toString().startsWith('PopupMenuButton'),
      );
      await tester.tap(popupFinder);
      await tester.pumpAndSettle();
      expect(find.text('Auto-scroll'), findsOneWidget);
      expect(find.text('Copy all to clipboard'), findsOneWidget);
      expect(find.text('Save to a file'), findsOneWidget);
    });
  });
}
