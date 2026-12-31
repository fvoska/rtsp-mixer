import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals, mapEquals, setEquals;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/landing/models/start_page.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/cameras/models/camera_sort.dart';
import '../../features/monitoring/models/output_loss.dart';
import '../logging/app_logger.dart';
import '../look/app_look.dart';
import '../theme/theme_colors.dart';

/// Persisted as a stable string rather than the enum index: reordering
/// [ThemeMode] in a future SDK must never silently flip a user's theme.
const _themeModeNames = <ThemeMode, String>{
  ThemeMode.system: 'system',
  ThemeMode.light: 'light',
  ThemeMode.dark: 'dark',
};

String _themeModeToName(ThemeMode mode) => _themeModeNames[mode] ?? 'system';

/// Tolerant by design: a null, absent, or unrecognised value (a settings blob
/// written by an older or newer build) decodes to system instead of throwing.
ThemeMode _themeModeFromName(Object? raw) {
  if (raw is! String) return ThemeMode.system;
  for (final entry in _themeModeNames.entries) {
    if (entry.value == raw) return entry.key;
  }
  return ThemeMode.system;
}

/// Tolerant list decode: anything that is not a list of strings is skipped.
List<String> _stringList(Object? raw) =>
    raw is List ? raw.whereType<String>().toList() : const [];

/// Tolerant map decode, like [_stringList].
Map<String, String> _stringMap(Object? raw) => {
      if (raw is Map)
        for (final e in raw.entries)
          if ((e.key, e.value) case (final String key, final String value))
            key: value,
    };

/// Tolerant bool decode: anything that is not a real `true` reads as false.
bool _boolOrFalse(Object? raw) => raw is bool && raw;

/// How the player rides the live edge of a stream.
///
/// The demuxer packet cache of a live RTSP stream can only grow: every
/// playback stall (Doze, an audio-focus duck, WiFi jitter, the NVR's start-up
/// burst) leaves a residue that 1x playback never drains. Both modes drain
/// it by playing slightly faster for a while (mpv `speed` with the built-in
/// `scaletempo2` pitch correction); they differ in how much backlog they
/// deliberately keep as a jitter buffer and in what happens on an underrun.
enum StreamMode {
  /// Lowest latency. Keeps the cache near empty and plays straight through
  /// jitter (an underrun is a brief dropout, never a pause).
  realtime,

  /// Holds [AppSettings.bufferedDelaySeconds] of audio ahead of the playhead
  /// and lets mpv rebuffer natively (`cache-pause`) when the network stalls.
  /// Smoother on a flaky WiFi at the cost of a fixed delay.
  buffered,
}

const _streamModeNames = <StreamMode, String>{
  StreamMode.realtime: 'realtime',
  StreamMode.buffered: 'buffered',
};

String streamModeToName(StreamMode mode) =>
    _streamModeNames[mode] ?? 'realtime';

/// Tolerant like [_themeModeFromName]: unknown or wrong-typed → realtime.
StreamMode _streamModeFromName(Object? raw) {
  if (raw is! String) return StreamMode.realtime;
  for (final entry in _streamModeNames.entries) {
    if (entry.value == raw) return entry.key;
  }
  return StreamMode.realtime;
}

/// Default [AppSettings.bufferedDelaySeconds] and the range the slider (and
/// the decoder) clamp it to. 0.5 s is already enough to ride out typical LAN
/// jitter; 10 s outlasts the gaps of a WiFi that loses packets for two or three
/// seconds, which TCP makes 3 and 6.6 s long, with room to spare.
const kDefaultBufferedDelaySeconds = 2.0;
const kMinBufferedDelaySeconds = 0.5;
const kMaxBufferedDelaySeconds = 10.0;

/// Tolerant double decode with clamping: a missing, wrong-typed or absurd
/// value reads as the default instead of throwing out of the whole blob.
double _clampedDouble(Object? raw, double fallback, double min, double max) {
  if (raw is! num) return fallback;
  final v = raw.toDouble();
  if (!v.isFinite) return fallback;
  return v.clamp(min, max).toDouble();
}

/// Default [AppSettings.levelThreshold]: a quarter of the way up the meter,
/// comfortably above poll jitter on a calm night, well below a cry.
const kDefaultLevelThreshold = 0.25;

/// How far the activity trigger slider goes, and what copied settings are
/// clamped to. It ends short of 1: the meter never rises above that, so a
/// trigger there would never fire.
const kMinLevelThreshold = 0.05;
const kMaxLevelThreshold = 0.95;

class AppSettings {
  /// Use plain RTSP (port 7447) instead of RTSPS (port 7441 + SRTP).
  final bool useRtsp;

  /// Audio output buffer in seconds. Higher = smoother, more latency.
  ///
  /// This is mpv's `audio-buffer` — the decoded-sample buffer in front of
  /// the audio device. It is unrelated to the demuxer packet cache that
  /// [streamMode] / [bufferedDelaySeconds] govern.
  final double audioBufferSeconds;

  /// Realtime (lowest latency) or Buffered (hold a jitter buffer).
  final StreamMode streamMode;

  /// Seconds of audio the Buffered mode keeps ahead of the playhead. Ignored
  /// in Realtime mode. Clamped to [kMinBufferedDelaySeconds]..
  /// [kMaxBufferedDelaySeconds] on decode.
  final double bufferedDelaySeconds;

  /// Sound level (0..1, relative to the room's noise floor — see
  /// `AudioLevelTracker`) above which a camera card lights up its border.
  /// [kMinLevelThreshold] = most sensitive (almost any sound),
  /// [kMaxLevelThreshold] = least (only the very loudest sounds).
  ///
  /// Persisted under the key `levelThreshold`. The previous meter stored a
  /// peak-to-trough *variation* threshold under `activityThreshold` with a
  /// default of 0.05; that value means something else on this scale, so it
  /// is deliberately not read back.
  final double levelThreshold;

  /// System / Light / Dark, chosen by the user in Settings.
  final ThemeMode themeMode;

  /// Use the true-black OLED dark theme instead of the standard petrol one.
  ///
  /// Orthogonal to [themeMode] by design: it is a property of the *dark*
  /// theme, so it applies whenever dark is active — whether the user picked
  /// [ThemeMode.dark] or the OS resolved dark under [ThemeMode.system]. It has
  /// no effect while light is showing, and is deliberately still persisted in
  /// that case so switching back to dark restores the user's choice.
  final bool oledDark;

  /// Skip non-essential per-tick processing (loudness/activity estimation,
  /// stream metadata polling) to reduce CPU wake-ups overnight. Stream
  /// health monitoring (silence detection, zombie/drift watchdogs, and
  /// auto-reconnect) keeps running unchanged — only the SPL/activity and
  /// metadata work that feeds the on-screen meter and debug panel is cut.
  final bool batterySaverMode;

  /// Playful (toy mixing desk) or Plain. Picks the theme and the widgets of
  /// the live monitor; never anything about the streams.
  final AppLook look;

  /// The theme and the colours picked on top of it, for both looks.
  final ThemeColors colors;

  /// Android: the launcher icon and the splash follow [look].
  final bool matchLauncher;

  /// Android: say so when the media volume of the phone is too low to hear the
  /// rooms.
  final bool warnLowVolume;

  /// What happens to the sound when headphones or a car disconnect.
  final OutputLoss outputLoss;

  /// What the app opens with when nothing was running.
  final StartPage startPage;

  /// Order of the camera selection list.
  final CameraSort cameraSort;

  /// Window, in days, that [CameraSort.mostUsed] counts sessions over.
  final int cameraSortDays;

  /// Camera ids in the user's own order ([CameraSort.custom]). Empty until
  /// they drag something; cameras missing from it go last.
  final List<String> cameraOrder;

  /// The quality of the picture somebody chose, by camera id. A camera that is
  /// not in here is on Auto.
  final Map<String, String> qualities;

  /// Cameras of the console that are left out wherever rooms are chosen, by
  /// camera id.
  final Set<String> hiddenCameras;

  const AppSettings({
    this.useRtsp = false,
    this.audioBufferSeconds = 0.5,
    this.streamMode = StreamMode.realtime,
    this.bufferedDelaySeconds = kDefaultBufferedDelaySeconds,
    this.levelThreshold = kDefaultLevelThreshold,
    this.themeMode = ThemeMode.system,
    this.oledDark = false,
    this.batterySaverMode = false,
    this.look = AppLook.toy,
    this.colors = const ThemeColors(),
    this.matchLauncher = true,
    this.warnLowVolume = true,
    this.outputLoss = OutputLoss.keepPlaying,
    this.startPage = StartPage.cameras,
    this.cameraSort = CameraSort.custom,
    this.cameraSortDays = kDefaultCameraSortDays,
    this.cameraOrder = const [],
    this.qualities = const {},
    this.hiddenCameras = const {},
  });

  AppSettings copyWith({
    bool? useRtsp,
    double? audioBufferSeconds,
    StreamMode? streamMode,
    double? bufferedDelaySeconds,
    double? levelThreshold,
    ThemeMode? themeMode,
    bool? oledDark,
    bool? batterySaverMode,
    AppLook? look,
    ThemeColors? colors,
    bool? matchLauncher,
    bool? warnLowVolume,
    OutputLoss? outputLoss,
    StartPage? startPage,
    CameraSort? cameraSort,
    int? cameraSortDays,
    List<String>? cameraOrder,
    Map<String, String>? qualities,
    Set<String>? hiddenCameras,
  }) =>
      AppSettings(
        useRtsp: useRtsp ?? this.useRtsp,
        audioBufferSeconds: audioBufferSeconds ?? this.audioBufferSeconds,
        streamMode: streamMode ?? this.streamMode,
        bufferedDelaySeconds:
            bufferedDelaySeconds ?? this.bufferedDelaySeconds,
        levelThreshold: levelThreshold ?? this.levelThreshold,
        themeMode: themeMode ?? this.themeMode,
        oledDark: oledDark ?? this.oledDark,
        batterySaverMode: batterySaverMode ?? this.batterySaverMode,
        look: look ?? this.look,
        colors: colors ?? this.colors,
        matchLauncher: matchLauncher ?? this.matchLauncher,
        warnLowVolume: warnLowVolume ?? this.warnLowVolume,
        outputLoss: outputLoss ?? this.outputLoss,
        startPage: startPage ?? this.startPage,
        cameraSort: cameraSort ?? this.cameraSort,
        cameraSortDays: cameraSortDays ?? this.cameraSortDays,
        cameraOrder: cameraOrder ?? this.cameraOrder,
        qualities: qualities ?? this.qualities,
        hiddenCameras: hiddenCameras ?? this.hiddenCameras,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          useRtsp == other.useRtsp &&
          audioBufferSeconds == other.audioBufferSeconds &&
          streamMode == other.streamMode &&
          bufferedDelaySeconds == other.bufferedDelaySeconds &&
          levelThreshold == other.levelThreshold &&
          themeMode == other.themeMode &&
          oledDark == other.oledDark &&
          batterySaverMode == other.batterySaverMode &&
          look == other.look &&
          colors == other.colors &&
          matchLauncher == other.matchLauncher &&
          warnLowVolume == other.warnLowVolume &&
          outputLoss == other.outputLoss &&
          startPage == other.startPage &&
          cameraSort == other.cameraSort &&
          cameraSortDays == other.cameraSortDays &&
          listEquals(cameraOrder, other.cameraOrder) &&
          mapEquals(qualities, other.qualities) &&
          setEquals(hiddenCameras, other.hiddenCameras);

  @override
  int get hashCode => Object.hash(
        useRtsp,
        audioBufferSeconds,
        streamMode,
        bufferedDelaySeconds,
        levelThreshold,
        themeMode,
        oledDark,
        batterySaverMode,
        look,
        colors,
        matchLauncher,
        warnLowVolume,
        outputLoss,
        startPage,
        cameraSort,
        cameraSortDays,
        Object.hashAll(cameraOrder),
        Object.hashAllUnordered(
            [for (final e in qualities.entries) Object.hash(e.key, e.value)]),
        Object.hashAllUnordered(hiddenCameras),
      );

  Map<String, dynamic> toJson() => {
        'useRtsp': useRtsp,
        'audioBufferSeconds': audioBufferSeconds,
        'streamMode': streamModeToName(streamMode),
        'bufferedDelaySeconds': bufferedDelaySeconds,
        'levelThreshold': levelThreshold,
        'themeMode': _themeModeToName(themeMode),
        'oledDark': oledDark,
        'batterySaverMode': batterySaverMode,
        'look': appLookToName(look),
        'colors': colors.toJson(),
        'matchLauncher': matchLauncher,
        'warnLowVolume': warnLowVolume,
        'outputLoss': outputLossToName(outputLoss),
        'startPage': startPageToName(startPage),
        'cameraSort': cameraSortToName(cameraSort),
        'cameraSortDays': cameraSortDays,
        'cameraOrder': cameraOrder,
        'qualities': qualities,
        'hiddenCameras': [...hiddenCameras],
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        useRtsp: json['useRtsp'] as bool? ?? false,
        audioBufferSeconds:
            (json['audioBufferSeconds'] as num?)?.toDouble() ?? 0.5,
        streamMode: _streamModeFromName(json['streamMode']),
        bufferedDelaySeconds: _clampedDouble(
          json['bufferedDelaySeconds'],
          kDefaultBufferedDelaySeconds,
          kMinBufferedDelaySeconds,
          kMaxBufferedDelaySeconds,
        ),
        levelThreshold:
            (json['levelThreshold'] as num?)?.toDouble() ?? kDefaultLevelThreshold,
        themeMode: _themeModeFromName(json['themeMode']),
        // Same tolerance as themeMode, and for the same reason: a cast here
        // would throw out of the whole decode, and _loadFromStorage swallows
        // that — so one wrong-typed field would silently reset every setting.
        oledDark: _boolOrFalse(json['oledDark']),
        batterySaverMode: _boolOrFalse(json['batterySaverMode']),
        look: appLookFromName(json['look']),
        colors: ThemeColors.fromJson(json['colors']),
        // On unless switched off: an older blob does not know it.
        matchLauncher: json['matchLauncher'] != false,
        warnLowVolume: json['warnLowVolume'] != false,
        outputLoss: outputLossFromName(json['outputLoss']),
        startPage: startPageFromName(json['startPage']),
        cameraSort: cameraSortFromName(json['cameraSort']),
        cameraSortDays: _clampedDouble(
          json['cameraSortDays'],
          kDefaultCameraSortDays.toDouble(),
          1,
          kMaxCameraSortDays.toDouble(),
        ).round(),
        cameraOrder: _stringList(json['cameraOrder']),
        qualities: _stringMap(json['qualities']),
        hiddenCameras: _stringList(json['hiddenCameras']).toSet(),
      );
}

class SettingsNotifier extends Notifier<AppSettings> {
  static const _storageKey = 'app_settings';

  /// Done once the stored settings are in place. Never fails.
  Future<void> get loaded => _loaded;
  Future<void> _loaded = Future.value();

  @override
  AppSettings build() {
    _loaded = _loadFromStorage();
    return const AppSettings();
  }

  Future<void> _loadFromStorage() async {
    try {
      final raw = await ref.read(storageProvider).read(_storageKey);
      if (raw != null) {
        final settings = AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        state = settings;
        appLog('SETTINGS',
            'Loaded: rtsp=${settings.useRtsp} buffer=${settings.audioBufferSeconds}s '
            'mode=${streamModeToName(settings.streamMode)} '
            'delay=${settings.bufferedDelaySeconds}s activity=${settings.levelThreshold}');
      }
    } catch (e) {
      appLog('SETTINGS', 'Failed to load settings: $e');
    }
  }

  Future<void> _save() async {
    try {
      await ref.read(storageProvider).write(_storageKey, jsonEncode(state.toJson()));
    } catch (_) {}
  }

  /// Everything at once, from another phone or a file.
  Future<void> adopt(AppSettings value) async {
    // What was stored here must not arrive afterwards and win.
    await _loaded;
    state = value;
    appLog('SETTINGS', 'Took over settings');
    await _save();
  }

  void setUseRtsp(bool value) {
    state = state.copyWith(useRtsp: value);
    appLog('SETTINGS', 'Use RTSP: $value');
    _save();
  }

  void setAudioBufferSeconds(double value) {
    state = state.copyWith(audioBufferSeconds: value);
    appLog('SETTINGS', 'Audio buffer: ${value}s');
    _save();
  }

  void setStreamMode(StreamMode value) {
    state = state.copyWith(streamMode: value);
    appLog('SETTINGS', 'Stream mode: ${streamModeToName(value)}');
    _save();
  }

  void setBufferedDelaySeconds(double value) {
    final clamped = value
        .clamp(kMinBufferedDelaySeconds, kMaxBufferedDelaySeconds)
        .toDouble();
    state = state.copyWith(bufferedDelaySeconds: clamped);
    appLog('SETTINGS', 'Buffered delay: ${clamped}s');
    _save();
  }

  void setThemeMode(ThemeMode value) {
    state = state.copyWith(themeMode: value);
    appLog('SETTINGS', 'Theme mode: ${_themeModeToName(value)}');
    _save();
  }

  void setOledDark(bool value) {
    state = state.copyWith(oledDark: value);
    appLog('SETTINGS', 'OLED dark: $value');
    _save();
  }

  void setLevelThreshold(double value) {
    state = state.copyWith(levelThreshold: value);
    appLog('SETTINGS', 'Level threshold: $value');
    _save();
  }

  void setLook(AppLook value) {
    state = state.copyWith(look: value);
    appLog('SETTINGS', 'Look: ${appLookToName(value)}');
    _save();
  }

  void setColors(ThemeColors value) {
    state = state.copyWith(colors: value);
    appLog('SETTINGS', 'Colours: ${value.toJson()}');
    _save();
  }

  void setMatchLauncher(bool value) {
    state = state.copyWith(matchLauncher: value);
    appLog('SETTINGS', 'Launcher follows the look: $value');
    _save();
  }

  void setWarnLowVolume(bool value) {
    state = state.copyWith(warnLowVolume: value);
    appLog('SETTINGS', 'Low volume warning: $value');
    _save();
  }

  void setOutputLoss(OutputLoss value) {
    state = state.copyWith(outputLoss: value);
    appLog('SETTINGS', 'When audio disconnects: ${outputLossToName(value)}');
    _save();
  }

  void setStartPage(StartPage value) {
    state = state.copyWith(startPage: value);
    appLog('SETTINGS', 'Opens with: ${startPageToName(value)}');
    _save();
  }

  void setCameraSort(CameraSort value) {
    state = state.copyWith(cameraSort: value);
    appLog('SETTINGS', 'Camera sort: ${cameraSortToName(value)}');
    _save();
  }

  void setCameraSortDays(int value) {
    final days = value.clamp(1, kMaxCameraSortDays);
    state = state.copyWith(cameraSortDays: days);
    appLog('SETTINGS', 'Camera sort window: $days days');
    _save();
  }

  void setCameraOrder(List<String> ids) {
    state = state.copyWith(cameraOrder: List.unmodifiable(ids));
    appLog('SETTINGS', 'Camera order: ${ids.length} cameras');
    _save();
  }

  /// Null for Auto.
  void setQuality(String cameraId, String? quality) {
    state = state.copyWith(
      qualities: Map.unmodifiable({
        for (final e in state.qualities.entries)
          if (e.key != cameraId) e.key: e.value,
        cameraId: ?quality,
      }),
    );
    appLog('SETTINGS', 'Picture quality of $cameraId: ${quality ?? 'auto'}');
    _save();
  }

  void setCameraHidden(String cameraId, bool hidden) {
    state = state.copyWith(
      hiddenCameras: Set.unmodifiable({
        ...state.hiddenCameras.where((id) => id != cameraId),
        if (hidden) cameraId,
      }),
    );
    appLog('SETTINGS', 'Camera $cameraId ${hidden ? 'hidden' : 'shown'}');
    _save();
  }

  void setBatterySaverMode(bool value) {
    state = state.copyWith(batterySaverMode: value);
    appLog('SETTINGS', 'Battery saver mode: $value');
    _save();
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
