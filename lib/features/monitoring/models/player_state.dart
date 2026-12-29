import '../../cameras/models/protect_camera.dart';
import '../../peer/models/battery_status.dart';

/// Connection status for a single camera's RTSP stream.
enum CameraConnectionStatus { idle, connecting, playing, reconnecting, error }

/// Where the level meter's reading comes from right now.
enum LevelSource {
  /// No reading yet (not live, or the tap and bitrate are both silent).
  none,

  /// Real dBFS from decoded PCM via the second-player tap.
  pcm,

  /// Encoded-bitrate proxy — the tap is unavailable or still connecting.
  bitrate,

  /// dBFS measured by a paired phone on its own microphone and reported
  /// over its status endpoint. Used for phone cameras when the tap is not
  /// delivering: their PCM stream has a constant bitrate, so the bitrate
  /// proxy would read flat.
  host,
}

/// Stream technical info collected from player events.
class StreamInfo {
  final String? audioCodec;
  final String? audioFormat;
  final String? videoCodec;
  final int? sampleRate;
  final String? channels;
  final int? audioBitrate;
  final int? videoBitrate;
  final int? width;
  final int? height;
  final double? fps;

  const StreamInfo({
    this.audioCodec,
    this.audioFormat,
    this.videoCodec,
    this.sampleRate,
    this.channels,
    this.audioBitrate,
    this.videoBitrate,
    this.width,
    this.height,
    this.fps,
  });

  /// Update with new values. Pass explicit null to clear a field;
  /// omit a field to keep the existing value.
  StreamInfo merge({
    Object? audioCodec = _sentinel,
    Object? audioFormat = _sentinel,
    Object? videoCodec = _sentinel,
    Object? sampleRate = _sentinel,
    Object? channels = _sentinel,
    Object? audioBitrate = _sentinel,
    Object? videoBitrate = _sentinel,
    Object? width = _sentinel,
    Object? height = _sentinel,
    Object? fps = _sentinel,
  }) =>
      StreamInfo(
        audioCodec: audioCodec == _sentinel ? this.audioCodec : audioCodec as String?,
        audioFormat: audioFormat == _sentinel ? this.audioFormat : audioFormat as String?,
        videoCodec: videoCodec == _sentinel ? this.videoCodec : videoCodec as String?,
        sampleRate: sampleRate == _sentinel ? this.sampleRate : sampleRate as int?,
        channels: channels == _sentinel ? this.channels : channels as String?,
        audioBitrate: audioBitrate == _sentinel ? this.audioBitrate : audioBitrate as int?,
        videoBitrate: videoBitrate == _sentinel ? this.videoBitrate : videoBitrate as int?,
        width: width == _sentinel ? this.width : width as int?,
        height: height == _sentinel ? this.height : height as int?,
        fps: fps == _sentinel ? this.fps : fps as double?,
      );

  static const Object _sentinel = Object();
}

/// Per-camera audio state. Immutable value object.
class CameraAudioState {
  final String cameraId;
  final String cameraName;
  final double volume; // 0.0 to 100.0
  final double pan; // -1.0 (left) to 1.0 (right)
  final bool isMuted;
  final double preMuteVolume; // volume before mute (for restore)
  final CameraConnectionStatus connectionStatus;
  final String? errorMessage;

  /// Which stream the sound comes from: always the smallest, as they all sound
  /// the same. For the picture see [pictureQuality].
  final String? activeQuality;

  /// The quality of the picture right now; null while it is off.
  final String? pictureQuality;
  final String? activeStreamUrl;
  final Map<String, String> availableQualities;

  /// Remote (VPN/Tailscale) stream URL per quality, parallel to
  /// [availableQualities] — the local URL re-pointed at the globally
  /// configured remote host. Empty when no remote address is configured.
  /// Playback always tries the local candidate first and falls back to the
  /// remote one; [activeStreamUrl] reflects whichever URL is actually in use.
  final Map<String, String> remoteQualities;

  /// Per-camera remote URL override (manual cameras), parallel to
  /// [availableQualities] and tried after [remoteQualities]. Covers cameras
  /// whose remote address doesn't follow the global host swap. Empty for
  /// Unifi cameras and manual cameras without a remote URL.
  final Map<String, String> overrideQualities;
  final StreamInfo streamInfo;
  /// Current sound level in 0.0..1.0, relative to the room's noise floor
  /// (see `AudioLevelTracker`): 0 is as quiet as the stream has been in the
  /// last few minutes, 1 is the loudest. Smoothed with a fast attack and a
  /// slow release. This one number drives the card border, the level bar
  /// AND the waveform history — they are never allowed to disagree.
  final double audioLevel;

  /// Which signal produced [audioLevel] this tick.
  final LevelSource levelSource;

  /// The raw reading behind [audioLevel]: dBFS for [LevelSource.pcm],
  /// 10·log10(bitrate) for [LevelSource.bitrate], null when there was no
  /// reading. Shown in the details panel.
  final double? levelDb;
  final double silenceDuration; // seconds of continuous silence

  /// Rolling samples of [audioLevel], oldest first, one per poll tick,
  /// capacity `kLevelHistoryCapacity` (60 s) — feeds the waveform chart.
  final List<double> levelHistory;

  /// Samples ever added to [levelHistory], those that dropped out included;
  /// see `levelBars`.
  final int levelSamples;

  // Camera device info from Unifi API.
  final String? mac;
  final String? modelKey;
  final int? micVolume;

  /// Where the camera came from (Unifi API, manual URL, paired phone).
  /// Drives the source badge and which URL rewrites apply.
  final CameraSource source;

  /// Battery of the paired phone behind a [CameraSource.peer] camera, as
  /// last reported over its status endpoint. Null for every other source,
  /// for hosts that do not report one, and while the reading is stale.
  final BatteryStatus? hostBattery;

  const CameraAudioState({
    required this.cameraId,
    required this.cameraName,
    this.volume = 100.0,
    this.pan = 0.0,
    this.isMuted = false,
    this.preMuteVolume = 100.0,
    this.connectionStatus = CameraConnectionStatus.idle,
    this.errorMessage,
    this.activeQuality,
    this.pictureQuality,
    this.activeStreamUrl,
    this.availableQualities = const {},
    this.remoteQualities = const {},
    this.overrideQualities = const {},
    this.streamInfo = const StreamInfo(),
    this.audioLevel = 0.0,
    this.levelSource = LevelSource.none,
    this.levelDb,
    this.silenceDuration = 0.0,
    this.levelHistory = const [],
    this.levelSamples = 0,
    this.mac,
    this.modelKey,
    this.micVolume,
    this.hostBattery,
    bool isManual = false,
    CameraSource? source,
  }) : source = source ??
            (isManual ? CameraSource.manual : CameraSource.unifi);

  /// A room whose stream has not been opened yet.
  CameraAudioState.joining(ProtectCamera camera)
      : this(
          cameraId: camera.id,
          cameraName: camera.name ?? 'Camera',
          connectionStatus: CameraConnectionStatus.connecting,
          mac: camera.mac,
          modelKey: camera.modelKey,
          micVolume: camera.micVolume,
          source: camera.source,
        );

  CameraAudioState copyWith({
    double? volume,
    double? pan,
    bool? isMuted,
    double? preMuteVolume,
    CameraConnectionStatus? connectionStatus,
    String? errorMessage,
    String? activeQuality,
    Object? pictureQuality = _keep,
    String? activeStreamUrl,
    Map<String, String>? availableQualities,
    Map<String, String>? remoteQualities,
    Map<String, String>? overrideQualities,
    StreamInfo? streamInfo,
    double? audioLevel,
    LevelSource? levelSource,
    Object? levelDb = _keep,
    double? silenceDuration,
    List<double>? levelHistory,
    int? levelSamples,
    Object? hostBattery = _keep,
  }) =>
      CameraAudioState(
        cameraId: cameraId,
        cameraName: cameraName,
        volume: volume ?? this.volume,
        pan: pan ?? this.pan,
        isMuted: isMuted ?? this.isMuted,
        preMuteVolume: preMuteVolume ?? this.preMuteVolume,
        connectionStatus: connectionStatus ?? this.connectionStatus,
        errorMessage: errorMessage,
        activeQuality: activeQuality ?? this.activeQuality,
        pictureQuality: identical(pictureQuality, _keep)
            ? this.pictureQuality
            : pictureQuality as String?,
        activeStreamUrl: activeStreamUrl ?? this.activeStreamUrl,
        availableQualities: availableQualities ?? this.availableQualities,
        remoteQualities: remoteQualities ?? this.remoteQualities,
        overrideQualities: overrideQualities ?? this.overrideQualities,
        streamInfo: streamInfo ?? this.streamInfo,
        audioLevel: audioLevel ?? this.audioLevel,
        levelSource: levelSource ?? this.levelSource,
        // Sentinel so a caller can clear the reading with an explicit null.
        levelDb: identical(levelDb, _keep) ? this.levelDb : levelDb as double?,
        silenceDuration: silenceDuration ?? this.silenceDuration,
        // Passing `const []` explicitly clears the history (the reconnect
        // path relies on this); passing null keeps the existing samples.
        levelHistory: levelHistory ?? this.levelHistory,
        levelSamples: levelSamples ?? this.levelSamples,
        mac: mac,
        modelKey: modelKey,
        micVolume: micVolume,
        source: source,
        // Same sentinel as levelDb: explicit null clears the reading.
        hostBattery: identical(hostBattery, _keep)
            ? this.hostBattery
            : hostBattery as BatteryStatus?,
      );

  /// True when this camera came from a manually-entered RTSP URL.
  bool get isManual => source == CameraSource.manual;

  /// True when this camera is a paired phone running Roomtone host mode.
  bool get isPeer => source == CameraSource.peer;

  static const Object _keep = Object();

  double get effectiveVolume => isMuted ? 0.0 : volume;
  bool get isLive => connectionStatus == CameraConnectionStatus.playing;
  bool get isError => connectionStatus == CameraConnectionStatus.error;
  bool get isReconnecting => connectionStatus == CameraConnectionStatus.reconnecting;
  /// Muted, or turned all the way down: nobody hears this room.
  bool get isInaudible => isMuted || !(volume > 0);
  bool get isSuspiciouslySilent => isLive && silenceDuration > 10.0;
}

/// State for the entire monitoring session (both cameras).
class MonitoringState {
  final List<CameraAudioState> cameras;

  const MonitoringState({this.cameras = const []});

  MonitoringState copyWithCamera(int index, CameraAudioState camera) {
    final updated = List<CameraAudioState>.from(cameras);
    updated[index] = camera;
    return MonitoringState(cameras: updated);
  }

  MonitoringState copyWith({List<CameraAudioState>? cameras}) =>
      MonitoringState(cameras: cameras ?? this.cameras);

  bool get allLive => cameras.isNotEmpty && cameras.every((c) => c.isLive);
  bool get anyError => cameras.any((c) => c.isError);
}
