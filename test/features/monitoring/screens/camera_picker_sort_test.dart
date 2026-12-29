import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/features/auth/models/auth_state.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/monitoring/models/session.dart';
import 'package:rtsp_mixer/features/monitoring/providers/audio_player_provider.dart';
import 'package:rtsp_mixer/features/monitoring/providers/session_history_provider.dart';
import 'package:rtsp_mixer/features/monitoring/screens/monitoring_screen.dart';

class _Audio extends AudioPlayerNotifier {
  @override
  Future<MonitoringState> build() async => const MonitoringState();
}

class _Auth extends AuthNotifier {
  @override
  Future<AuthState> build() async =>
      AuthState.authenticated(host: 'h', resumeMonitoring: false);
}

class _Cameras extends CameraNotifier {
  @override
  Future<CameraState> build() async => const CameraState(cameras: [
        ProtectCamera(id: 'n', name: 'Nursery', state: 'CONNECTED'),
        ProtectCamera(id: 'a', name: 'Attic', state: 'CONNECTED'),
        ProtectCamera(id: 'h', name: 'Hall', state: 'CONNECTED'),
      ]);
}

class _History extends SessionHistoryNotifier {
  @override
  Future<SessionHistory> build() async {
    final start = DateTime.now().subtract(const Duration(days: 1));
    return SessionHistory(past: [
      Session(
        id: 's',
        startedAt: start,
        endedAt: start.add(const Duration(hours: 8)),
        events: const [],
        cameras: const [(id: 'h', name: 'Hall')],
      ),
    ]);
  }
}

void main() {
  late StorageService storage;
  late ProviderContainer container;

  Future<void> pumpPicker(WidgetTester tester, {double width = 400}) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    storage = StorageService.inMemory();
    container = ProviderContainer(overrides: [
      storageProvider.overrideWithValue(storage),
      audioPlayerProvider.overrideWith(_Audio.new),
      sessionHistoryProvider.overrideWith(_History.new),
      authNotifierProvider.overrideWith(_Auth.new),
      cameraNotifierProvider.overrideWith(_Cameras.new),
    ]);
    addTearDown(container.dispose);
    await container.read(authNotifierProvider.future);
    await container.read(cameraNotifierProvider.future);
    await container.read(sessionHistoryProvider.future);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: MonitoringScreen()),
    ));
    await tester.pumpAndSettle();
  }

  /// Camera names from top to bottom.
  List<String> shown(WidgetTester tester) {
    final names = ['Nursery', 'Attic', 'Hall'];
    double y(String n) => tester.getTopLeft(find.text(n)).dy;
    return names..sort((a, b) => y(a).compareTo(y(b)));
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.byTooltip('Sort cameras'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, label).last);
    await tester.pumpAndSettle();
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
  }

  testWidgets('starts in the built-in order', (tester) async {
    await pumpPicker(tester);
    expect(shown(tester), ['Nursery', 'Attic', 'Hall']);
    expect(find.text('Your order'), findsOneWidget);
  });

  testWidgets('A to Z reorders the list and is remembered', (tester) async {
    await pumpPicker(tester);
    await choose(tester, 'A to Z');
    await closeSheet(tester);
    expect(shown(tester), ['Attic', 'Hall', 'Nursery']);
    expect(await storage.read('app_settings'), contains('alphabetical'));
  });

  testWidgets('most used counts past sessions over the chosen days',
      (tester) async {
    await pumpPicker(tester);
    await choose(tester, 'Most used');
    expect(find.text('By sessions in the last 7 days'), findsOneWidget);
    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    await closeSheet(tester);
    expect(find.text('Most used, last 30 days'), findsOneWidget);
    expect(shown(tester).first, 'Hall');
  });

  /// Drag the handle of row [from] onto row [to], in steps like a finger.
  Future<void> dragRow(WidgetTester tester, int from, int to) async {
    final handles = find.byIcon(Icons.drag_indicator);
    final start = tester.getCenter(handles.at(from));
    final travel = tester.getCenter(handles.at(to)) - start;
    final drag = await tester.startGesture(start);
    for (var i = 1; i <= 10; i++) {
      await drag.moveTo(start + travel * (i / 10) * 1.1);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await drag.up();
    await tester.pumpAndSettle();
  }

  testWidgets('dragging a handle up or down saves your order', (tester) async {
    await pumpPicker(tester);
    await dragRow(tester, 2, 0);
    expect(shown(tester), ['Hall', 'Nursery', 'Attic']);
    expect(container.read(settingsProvider).cameraOrder, ['h', 'n', 'a']);

    await dragRow(tester, 0, 1);
    expect(shown(tester), ['Nursery', 'Hall', 'Attic']);
    expect(await storage.read('app_settings'), contains('["n","h","a"]'));
  });

  testWidgets('a hidden room keeps its place while others are dragged',
      (tester) async {
    await pumpPicker(tester);
    container.read(settingsProvider.notifier).setCameraHidden('a', true);
    await tester.pumpAndSettle();
    expect(find.text('Attic'), findsNothing);
    await dragRow(tester, 1, 0);
    expect(container.read(settingsProvider).cameraOrder, ['h', 'a', 'n']);
    container.read(settingsProvider.notifier).setCameraHidden('a', false);
    await tester.pumpAndSettle();
    expect(shown(tester), ['Hall', 'Attic', 'Nursery']);
  });

  testWidgets('a wide window can still drag, and sorts its grid',
      (tester) async {
    await pumpPicker(tester, width: 1000);
    expect(find.byIcon(Icons.drag_indicator), findsNWidgets(3));
    await choose(tester, 'A to Z');
    await closeSheet(tester);
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    // Two columns, read line by line.
    Offset at(String n) => tester.getTopLeft(find.text(n));
    expect(at('Attic').dy, at('Hall').dy);
    expect(at('Attic').dx, lessThan(at('Hall').dx));
    expect(at('Nursery').dx, at('Attic').dx);
    expect(at('Nursery').dy, greaterThan(at('Hall').dy));
  });
}
