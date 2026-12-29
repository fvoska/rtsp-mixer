import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/features/cameras/models/protect_camera.dart';
import 'package:rtsp_mixer/features/monitoring/models/player_state.dart';
import 'package:rtsp_mixer/features/peer/models/battery_status.dart';
import 'package:rtsp_mixer/features/plain/widgets/plain_channel.dart';
import 'package:rtsp_mixer/features/toy/models/channel_contract.dart';

/// A minute of a quiet room that gets loud at the end.
final noisyMinute = [
  for (var i = 0; i < 240; i++)
    0.08 + 0.05 * math.sin(i * 1.7).abs() + (i > 170 && i < 225 ? 0.6 : 0),
];

CameraAudioState room({
  String name = 'Nursery',
  double volume = 80,
  double level = 0.1,
  List<double>? history,
  bool muted = false,
  double silence = 0,
  int? battery,
  CameraConnectionStatus status = CameraConnectionStatus.playing,
}) =>
    CameraAudioState(
      cameraId: name,
      cameraName: name,
      volume: volume,
      audioLevel: level,
      levelHistory: history ?? noisyMinute,
      isMuted: muted,
      silenceDuration: silence,
      connectionStatus: status,
      source: battery == null ? CameraSource.unifi : CameraSource.peer,
      hostBattery: battery == null
          ? null
          : BatteryStatus(percent: battery, plugged: false),
    );

/// Every state a channel can be in, by name.
final Map<String, ({CameraAudioState camera, bool saver})> roomStates = {
  'quiet': (camera: room(), saver: false),
  'some noise': (camera: room(level: 0.45), saver: false),
  'loud': (camera: room(level: 0.9), saver: false),
  'muted, quiet': (camera: room(muted: true), saver: false),
  'muted, loud': (camera: room(level: 0.9, muted: true), saver: false),
  'idle': (camera: room(status: CameraConnectionStatus.idle), saver: false),
  'connecting': (
    camera: room(status: CameraConnectionStatus.connecting),
    saver: false
  ),
  'reconnecting': (
    camera: room(status: CameraConnectionStatus.reconnecting),
    saver: false
  ),
  'silent': (camera: room(silence: 42), saver: false),
  'silent and muted': (camera: room(silence: 42, muted: true), saver: false),
  'lost': (camera: room(status: CameraConnectionStatus.error), saver: false),
  'lost and muted': (
    camera: room(status: CameraConnectionStatus.error, muted: true),
    saver: false
  ),
  'low battery': (camera: room(battery: 18), saver: false),
  'low battery and muted': (
    camera: room(battery: 18, muted: true),
    saver: false
  ),
  'battery saver': (camera: room(), saver: true),
  'battery saver and muted': (camera: room(muted: true), saver: true),
};

final plainThemes = {
  'light': AppTheme.light,
  'dark': AppTheme.dark,
  'oled': AppTheme.darkOled,
};

/// Calls a channel made, in order.
class ActionLog {
  final List<double> volumes = [];
  final List<String> calls = [];

  RoomActions actions({bool video = true, bool quality = true}) => RoomActions(
        onVolume: volumes.add,
        onToggleMute: () => calls.add('mute'),
        onToggleVideo: video ? () => calls.add('video') : null,
        onDressUp: () => calls.add('dress up'),
        onQuality: quality ? () => calls.add('quality') : null,
        onDetails: () => calls.add('details'),
        onRemove: () => calls.add('remove'),
        onReorder: () => calls.add('reorder'),
      );
}

/// A channel in a box of [size], on a surface that is always large enough.
Widget framed({
  required CameraAudioState camera,
  required ChannelForm form,
  required Size size,
  RoomActions? actions,
  ThemeData? theme,
  double textScale = 1,
  bool still = false,
  bool saver = false,
  bool pictureOn = false,
  double threshold = 0.25,
}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme ?? AppTheme.dark,
      themeAnimationDuration: Duration.zero,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: still,
          ),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: size,
              child: PlainChannel(
                camera: camera,
                form: form,
                actions: actions ?? ActionLog().actions(),
                levelThreshold: threshold,
                batterySaver: saver,
                pictureOn: pictureOn,
              ),
            ),
          ),
        ),
      ),
    );

/// The app's own faces, so widths are the ones people get.
Future<void> loadPlainFonts() async {
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(await File('assets/fonts/$name').readAsBytes());
  final families = {
    'Nunito Sans': [
      'NunitoSans-Regular.ttf',
      'NunitoSans-SemiBold.ttf',
      'NunitoSans-Bold.ttf',
    ],
    'Outfit': ['Outfit-SemiBold.ttf'],
  };
  for (final MapEntry(key: family, value: files) in families.entries) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(read(file));
    }
    await loader.load();
  }
}

void useLargeSurface(WidgetTester tester) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(600, 1000);
  addTearDown(tester.view.reset);
}
