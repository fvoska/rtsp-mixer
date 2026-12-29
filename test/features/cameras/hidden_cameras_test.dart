import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/core/storage/storage_service.dart';
import 'package:rtsp_mixer/features/auth/providers/auth_provider.dart';
import 'package:rtsp_mixer/features/cameras/models/room_group.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/camera_state.dart';
import 'package:rtsp_mixer/features/cameras/providers/hidden_cameras_provider.dart';
import 'package:rtsp_mixer/features/cameras/providers/ordered_cameras_provider.dart';

import 'camera_provider_test.dart' show FakeApiClient;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late StorageService storage;
  late ProviderContainer c;

  ProviderContainer open() {
    final container = ProviderContainer(overrides: [
      storageProvider.overrideWithValue(storage),
      apiClientProvider.overrideWithValue(FakeApiClient()),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  Future<void> load() async {
    await c.read(settingsProvider.notifier).loaded;
    await c.read(cameraNotifierProvider.future);
    await c.read(cameraNotifierProvider.notifier).loadCameras('10.0.0.1');
    await pumpEventQueue();
  }

  CameraState cameras() => c.read(cameraNotifierProvider).value!;
  CameraNotifier rooms() => c.read(cameraNotifierProvider.notifier);
  List<String> listed() =>
      [for (final x in c.read(orderedCamerasProvider)) x.id];
  Future<void> hide(String id, [bool hidden = true]) async {
    c.read(settingsProvider.notifier).setCameraHidden(id, hidden);
    await pumpEventQueue();
  }

  setUp(() async {
    storage = StorageService.inMemory();
    c = open();
    await load();
  });

  test('a hidden camera is not listed, but still known', () async {
    await hide('c3');
    expect(listed(), ['c1', 'c2']);
    expect([for (final x in cameras().cameras) x.id], ['c1', 'c2', 'c3']);
    expect([for (final x in c.read(consoleCamerasProvider)) x.id],
        ['c1', 'c2', 'c3']);
    expect(c.read(hiddenCameraCountProvider), 1);
  });

  test('it stays hidden after a restart', () async {
    await hide('c3');
    c = open();
    await load();
    expect(listed(), ['c1', 'c2']);
  });

  test('hiding switches a room off, and showing it leaves it off', () async {
    rooms()
      ..toggleCamera('c1')
      ..toggleCamera('c2');
    await rooms().rememberRooms();
    await hide('c2');
    expect(cameras().selectedIds, {'c1'});
    expect(cameras().groupRooms[RoomGroup.cameras], {'c1'});
    expect(await storage.loadSelectedCameraIds(), ['c1']);

    await hide('c2', false);
    expect(listed(), ['c1', 'c2', 'c3']);
    expect(cameras().selectedIds, {'c1'});
    c = open();
    await load();
    expect(cameras().selectedIds, {'c1'});
    expect(cameras().groupRooms[RoomGroup.cameras], {'c1'});
  });

  test('a hidden camera cannot be switched on', () async {
    await hide('c2');
    rooms().toggleCamera('c2');
    expect(cameras().selectedIds, isEmpty);
    expect(await storage.loadSelectedCameraIds(), isEmpty);
  });

  test('one that was left switched on in the storage does not play', () async {
    await hide('c2');
    await storage.saveSelectedCameraIds(['c1', 'c2']);
    c = open();
    await load();
    expect(cameras().selectedIds, {'c1'});
  });

  test('only cameras of the console can be hidden', () async {
    await rooms().addManualCamera(url: 'rtsp://10.0.0.9/s', name: 'Shed');
    final id = cameras().cameras.last.id;
    // As it could stand in settings from somewhere else.
    await hide(id);
    expect(listed(), contains(id));
    expect(cameras().selectedIds, {id});
    expect(c.read(hiddenCameraCountProvider), 0);
  });

  test('a hidden camera the console no longer has is not counted', () async {
    await hide('gone');
    expect(c.read(hiddenCameraCountProvider), 0);
    expect(listed(), hasLength(3));
  });
}
