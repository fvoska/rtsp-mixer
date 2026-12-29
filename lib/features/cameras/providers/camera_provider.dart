import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/models/app_error.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/storage/storage_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../peer/helpers/peer_urls.dart' show mergedAddresses;
import '../models/protect_camera.dart';
import '../models/room_group.dart';
import 'camera_state.dart';

class CameraNotifier extends AsyncNotifier<CameraState> {
  bool _loading = false;

  /// Moves with every sign-out, so that an answer from the console that was
  /// still on its way does not bring its cameras back.
  int _signOuts = 0;

  /// Cameras discovered from the Unifi Protect API (empty in manual-only mode).
  List<ProtectCamera> _unifiCameras = [];

  /// Manually-entered RTSP cameras, persisted locally.
  List<ProtectCamera> _manualCameras = [];

  /// Paired phones running Roomtone host mode, persisted locally.
  List<ProtectCamera> _peerCameras = [];

  /// Authoritative selection set, kept in sync with storage. Composed state's
  /// selectedIds is always this filtered down to cameras that still exist.
  Set<String> _selectedIds = {};

  /// The rooms each group listened to last.
  final Map<RoomGroup, Set<String>> _groupRooms = {};

  static String _groupKey(RoomGroup group) => 'rooms_${group.name}';

  @override
  Future<CameraState> build() async {
    ref.listen(settingsProvider.select((s) => s.hiddenCameras),
        (_, _) => _switchOffHidden());
    return const CameraState();
  }

  /// Hidden cameras of the console. One that was added on this phone cannot be
  /// hidden, whatever settings from somewhere else say.
  Set<String> get _hidden => ref
      .read(settingsProvider)
      .hiddenCameras
      .difference({for (final c in [..._manualCameras, ..._peerCameras]) c.id});

  /// What nobody can see in the lists must not play, now or when it is shown
  /// again.
  Future<void> _switchOffHidden() async {
    final hidden = _hidden;
    final wasOn = _selectedIds.any(hidden.contains);
    _selectedIds = _selectedIds.difference(hidden);
    final groups = [
      for (final e in _groupRooms.entries)
        if (e.value.any(hidden.contains)) e.key,
    ];
    for (final group in groups) {
      _groupRooms[group] = _groupRooms[group]!.difference(hidden);
    }
    // While it loads or failed, there is no list to change yet.
    if (state is AsyncData) _publish();
    try {
      if (wasOn) {
        await ref
            .read(storageProvider)
            .saveSelectedCameraIds(_selectedIds.toList());
      }
      for (final group in groups) {
        await _saveGroup(group);
      }
    } catch (e) {
      appLog('CAM', 'Rooms without the hidden ones not saved (continuing): $e');
    }
  }

  /// The full camera list = Unifi cameras first, then manual cameras, then
  /// paired phones.
  CameraState _compose() {
    final all = [..._unifiCameras, ..._manualCameras, ..._peerCameras];
    final hidden = _hidden;
    final validIds = _selectedIds
        .where((id) => !hidden.contains(id) && all.any((c) => c.id == id))
        .toSet();
    return CameraState(
      cameras: all,
      selectedIds: validIds,
      groupRooms: {
        for (final e in _groupRooms.entries)
          e.key: Set.unmodifiable(e.value.difference(hidden)),
      },
    );
  }

  /// Signed out: no camera and no choice is left.
  void forget() {
    _signOuts++;
    _loading = false;
    _unifiCameras = [];
    _manualCameras = [];
    _peerCameras = [];
    _selectedIds = {};
    _groupRooms.clear();
    _publish();
  }

  void _publish() => state = AsyncData(_compose());

  /// Load cameras. Always loads manual cameras (and the saved selection). When
  /// [host] is non-null (Unifi mode) it also loads the Unifi cache instantly
  /// then refreshes from the API in the background. When [host] is null
  /// (manual-only mode) only manual cameras are shown.
  ///
  /// [fallbackHost] is an optional secondary console address (typically the
  /// remote VPN/Tailscale address) tried only when [host] is unreachable.
  Future<void> loadCameras([String? host, String? fallbackHost]) async {
    if (_loading) {
      appLog('CAM', 'loadCameras already in progress, skipping');
      return;
    }
    _loading = true;

    try {
      final storage = ref.read(storageProvider);
      _selectedIds = (await storage.loadSelectedCameraIds()).toSet();
      await _loadGroupRooms(storage);
      _manualCameras = await _loadManualCameras(storage);
      appLog('CAM', 'Loaded ${_manualCameras.length} manual cameras');
      _peerCameras = await _loadPeerCameras(storage);
      appLog('CAM', 'Loaded ${_peerCameras.length} paired phone cameras');

      if (host == null) {
        // Manual-only mode — no Unifi console configured.
        _unifiCameras = [];
        _publish();
        _loading = false;
        return;
      }

      // Phase 1: Load Unifi cameras from cache — instant UI.
      final cached = await _loadCachedCameras(storage);
      if (cached != null && cached.isNotEmpty) {
        _unifiCameras = cached;
        _publish();
        final withUrls = cached.where((c) => c.rtspsStreamUrls.isNotEmpty).length;
        appLog('CAM', 'Loaded ${cached.length} Unifi cameras from cache ($withUrls with RTSPS URLs)');
      } else if (_manualCameras.isNotEmpty || _peerCameras.isNotEmpty) {
        // No Unifi cache yet but we have local cameras — show them immediately
        // instead of a blank loading spinner.
        _unifiCameras = [];
        _publish();
      } else {
        state = const AsyncLoading();
      }

      // Phase 2: Refresh Unifi cameras from API — updates state when done.
      _refreshFromApi(host, fallbackHost);
    } catch (e) {
      _loading = false;
      appLog('CAM', 'Error in loadCameras: $e');
      if (!state.hasValue || state.value!.cameras.isEmpty) {
        state = AsyncError(e, StackTrace.current);
      }
    }
  }

  /// Whether an [AppError] means "host unreachable" — the only failure class
  /// where retrying against the fallback (remote) address makes sense.
  static bool _isReachabilityError(AppError e) =>
      e.type == AppErrorType.connectionRefused ||
      e.type == AppErrorType.timeout;

  Future<void> _refreshFromApi(String host, [String? fallbackHost]) async {
    final signOuts = _signOuts;
    try {
      final client = ref.read(apiClientProvider);
      final storage = ref.read(storageProvider);

      // Try the primary (local) host first; fall back to the remote host on
      // reachability errors. Whichever host answers becomes the active API
      // host for the subsequent getRtspsUrls calls.
      var activeHost = host;
      List<ProtectCamera> cameras;
      try {
        cameras = await client.getCameras(host);
      } on AppError catch (localError) {
        if (_isReachabilityError(localError) &&
            fallbackHost != null &&
            fallbackHost.isNotEmpty &&
            fallbackHost != host) {
          appLog('CAM',
              'Host $host unreachable (${localError.type.name}) — retrying via $fallbackHost');
          try {
            cameras = await client.getCameras(fallbackHost);
            activeHost = fallbackHost;
            appLog('CAM', 'Fallback host $fallbackHost answered');
          } catch (remoteError) {
            appLog('CAM', 'Fallback host attempt also failed: $remoteError');
            // Surface the primary attempt's error, never the fallback's.
            throw localError;
          }
        } else {
          rethrow;
        }
      }
      appLog('CAM', 'Fetched ${cameras.length} cameras from API');

      // Fetch RTSPS URLs sequentially to avoid 429 rate limiting
      final enrichedCameras = <ProtectCamera>[];
      for (final c in cameras) {
        final urls = await client.getRtspsUrls(activeHost, c.id);
        enrichedCameras.add(urls.isNotEmpty ? c.copyWith(rtspsStreamUrls: urls) : c);
      }
      appLog('CAM', 'RTSPS URLs: ${enrichedCameras.where((c) => c.rtspsStreamUrls.isNotEmpty).length}/${cameras.length}');

      if (signOuts != _signOuts) return;
      await _saveCachedCameras(storage, enrichedCameras);

      _unifiCameras = enrichedCameras;
      _publish();
    } catch (e) {
      appLog('CAM', 'Error refreshing cameras from API: $e');
      if (signOuts != _signOuts) return;
      if (_unifiCameras.isNotEmpty ||
          _manualCameras.isNotEmpty ||
          _peerCameras.isNotEmpty) {
        appLog('CAM', 'Keeping cached camera list');
      } else {
        // Nothing to show instead: say so, or the list loads forever.
        state = AsyncError(e, StackTrace.current);
      }
    } finally {
      if (signOuts == _signOuts) _loading = false;
    }
  }

  /// Takes over [cameras] and the choice of rooms from another phone. Cameras
  /// that were added on this one stay, with their own on or off.
  ///
  /// [otherConsole]: what the console listed so far is not worth keeping.
  /// Whoever calls this loads the new list afterwards.
  Future<void> adopt({
    required List<ProtectCamera> cameras,
    required Set<String> selected,
    required bool otherConsole,
  }) async {
    // An answer that is still on its way belongs to the old settings.
    _signOuts++;
    _loading = false;
    final storage = ref.read(storageProvider);
    _manualCameras = await _loadManualCameras(storage);
    _peerCameras = await _loadPeerCameras(storage);
    final before = (await storage.loadSelectedCameraIds()).toSet();
    final ids = {for (final c in cameras) c.id};
    final urls = {for (final c in cameras) c.defaultStreamUrl};
    _manualCameras = [
      for (final c in _manualCameras)
        if (!ids.contains(c.id) && !urls.contains(c.defaultStreamUrl)) c,
      ...cameras,
    ];
    final own = {
      for (final c in [..._manualCameras, ..._peerCameras])
        if (!ids.contains(c.id)) c.id,
    };
    _selectedIds = {...selected, ...before.where(own.contains)};
    if (otherConsole) {
      _unifiCameras = [];
      await storage.delete('cached_cameras');
    }
    await _saveManualCameras();
    await storage.saveSelectedCameraIds(_selectedIds.toList());
    appLog('CAM', 'Took over ${cameras.length} cameras by address');
    _publish();
  }

  Future<void> _loadGroupRooms(StorageService storage) async {
    for (final group in RoomGroup.values) {
      try {
        final raw = await storage.read(_groupKey(group));
        if (raw == null) continue;
        _groupRooms[group] = {
          for (final id in jsonDecode(raw) as List<dynamic>)
            if (id is String) id,
        };
      } catch (e) {
        appLog('CAM', 'Rooms of ${group.name} not read (continuing): $e');
      }
    }
  }

  /// Keeps the rooms that are on as those of their group. Called when they are
  /// listened to, and before another group takes their place.
  Future<void> rememberRooms() async {
    final current = state.value;
    final group = current?.group;
    if (current == null || group == null) return;
    final rooms = current.selectedIds;
    if (setEquals(_groupRooms[group], rooms)) return;
    _groupRooms[group] = {...rooms};
    state = AsyncData(_compose());
    try {
      await _saveGroup(group);
    } catch (e) {
      appLog('CAM', 'Rooms of ${group.name} not saved (continuing): $e');
    }
  }

  Future<void> _saveGroup(RoomGroup group) => ref.read(storageProvider).write(
      _groupKey(group), jsonEncode([...?_groupRooms[group]]));

  /// Switches on the rooms [group] listened to last. Nothing changes when they
  /// are on already, or when it has none to offer. Never call this while a
  /// session runs.
  ///
  /// [remember]: false when what is on now is not what its group listened to.
  Future<void> chooseGroup(RoomGroup group, {bool remember = true}) async {
    final current = state.value;
    if (current == null || current.group == group) return;
    final rooms = current.roomsOf(group);
    if (rooms.isEmpty) return;
    if (remember) await rememberRooms();
    _selectedIds = {...rooms};
    appLog('CAM', 'Rooms of ${group.name}: ${rooms.length}');
    _publish();
    await ref.read(storageProvider).saveSelectedCameraIds(rooms.toList());
  }

  void toggleCamera(String cameraId) {
    final current = state.value;
    if (current == null || _hidden.contains(cameraId)) return;
    final newIds = Set<String>.from(current.selectedIds);
    if (newIds.contains(cameraId)) {
      newIds.remove(cameraId);
      appLog('CAM', 'Deselected camera $cameraId (${newIds.length} selected)');
    } else {
      newIds.add(cameraId);
      appLog('CAM', 'Selected camera $cameraId (${newIds.length} selected)');
    }
    _selectedIds = newIds;
    state = AsyncData(current.copyWith(selectedIds: newIds));
    ref.read(storageProvider).saveSelectedCameraIds(newIds.toList());
  }

  /// Add a manually-entered RTSP camera and persist it. The newly-added camera
  /// is auto-selected so the user can start monitoring it right away.
  /// [remoteUrl] is an optional VPN/Tailscale stream URL used as a playback
  /// fallback when the primary URL is unreachable.
  Future<void> addManualCamera({
    required String url,
    String? name,
    String? remoteUrl,
  }) async {
    final trimmedUrl = url.trim();
    final trimmedName = name?.trim();
    final trimmedRemote = remoteUrl?.trim();
    final id = 'manual-${DateTime.now().microsecondsSinceEpoch}';
    final camera = ProtectCamera.manual(
      id: id,
      url: trimmedUrl,
      name: (trimmedName == null || trimmedName.isEmpty) ? null : trimmedName,
      remoteUrl: (trimmedRemote == null || trimmedRemote.isEmpty)
          ? null
          : trimmedRemote,
    );
    _manualCameras = [..._manualCameras, camera];
    _selectedIds = {..._selectedIds, id};
    appLog('CAM', 'Added manual camera "${camera.name ?? id}" ($trimmedUrl)');
    await _saveManualCameras();
    await ref.read(storageProvider).saveSelectedCameraIds(_selectedIds.toList());
    _publish();
  }

  /// Edit a stored manual camera. Field semantics:
  /// - null → leave the field unchanged
  /// - empty/whitespace string → clear it (remoteUrl, name) or keep the
  ///   existing value (url — a manual camera must always have a primary URL)
  /// - non-empty string → set the new value
  /// No-op for unknown IDs and Unifi cameras.
  Future<void> updateManualCamera(
    String id, {
    String? url,
    String? remoteUrl,
    String? name,
  }) async {
    final idx = _manualCameras.indexWhere((c) => c.id == id);
    if (idx < 0) {
      appLog('CAM', 'updateManualCamera: no manual camera with id $id');
      return;
    }
    final existing = _manualCameras[idx];

    final existingUrl =
        existing.rtspsStreamUrls['stream'] ?? existing.defaultStreamUrl ?? '';
    final newUrl =
        (url == null || url.trim().isEmpty) ? existingUrl : url.trim();

    final String? newName;
    if (name == null) {
      newName = existing.name;
    } else {
      final trimmed = name.trim();
      newName = trimmed.isEmpty ? null : trimmed;
    }

    final String? newRemote;
    if (remoteUrl == null) {
      newRemote = existing.remoteUrl;
    } else {
      final trimmed = remoteUrl.trim();
      newRemote = trimmed.isEmpty ? null : trimmed;
    }

    _manualCameras = [..._manualCameras];
    _manualCameras[idx] = ProtectCamera.manual(
      id: id,
      url: newUrl,
      name: newName,
      remoteUrl: newRemote,
    );
    appLog('CAM',
        'Updated manual camera $id (url=$newUrl, remote=${newRemote ?? "<none>"})');
    await _saveManualCameras();
    _publish();
  }

  /// Remove a manually-entered camera. No-op for Unifi cameras.
  Future<void> removeManualCamera(String cameraId) async {
    if (!_manualCameras.any((c) => c.id == cameraId)) return;
    _manualCameras = _manualCameras.where((c) => c.id != cameraId).toList();
    _selectedIds = {..._selectedIds}..remove(cameraId);
    appLog('CAM', 'Removed manual camera $cameraId');
    await _saveManualCameras();
    await ref.read(storageProvider).saveSelectedCameraIds(_selectedIds.toList());
    _publish();
  }

  /// Add (or re-pair) a phone camera. Pairing with a host that is already in
  /// the list REPLACES that entry — the host issued a fresh token and the
  /// old one may have been revoked — keeping the camera id so the saved
  /// selection and mix state carry over. Returns the camera id. The camera
  /// is auto-selected like a manual camera.
  Future<String> addPeerCamera({
    required String hostId,
    required String url,
    String? name,
    List<String> addresses = const [],
  }) async {
    final trimmedName = name?.trim();
    final displayName =
        (trimmedName == null || trimmedName.isEmpty) ? 'Phone camera' : trimmedName;
    final existingIdx = _peerCameras.indexWhere((c) => c.peerHostId == hostId);
    final id = existingIdx >= 0
        ? _peerCameras[existingIdx].id
        : 'peer-${DateTime.now().microsecondsSinceEpoch}';
    final camera = ProtectCamera.peer(
      id: id,
      url: url.trim(),
      hostId: hostId,
      name: displayName,
      addresses: mergedAddresses(addresses,
          existingIdx >= 0 ? _peerCameras[existingIdx].peerAddresses : const []),
    );
    if (existingIdx >= 0) {
      _peerCameras = [..._peerCameras];
      _peerCameras[existingIdx] = camera;
      appLog('CAM', 'Re-paired phone camera "$displayName" ($hostId)');
    } else {
      _peerCameras = [..._peerCameras, camera];
      appLog('CAM', 'Added phone camera "$displayName" ($hostId)');
    }
    _selectedIds = {..._selectedIds, id};
    await _savePeerCameras();
    await ref.read(storageProvider).saveSelectedCameraIds(_selectedIds.toList());
    _publish();
    return id;
  }

  /// A paired phone told where else it can be reached. No-op for unknown ids
  /// and when that is no news.
  Future<void> updatePeerAddresses(String id, List<String> addresses) async {
    final idx = _peerCameras.indexWhere((c) => c.id == id);
    if (idx < 0 || addresses.isEmpty) return;
    final known = _peerCameras[idx].peerAddresses;
    final merged = mergedAddresses(addresses, known);
    if (listEquals(merged, known)) return;
    _peerCameras = [..._peerCameras];
    _peerCameras[idx] = _peerCameras[idx].copyWith(peerAddresses: merged);
    appLog('CAM', 'Phone camera $id can be reached at ${merged.join(', ')}');
    await _savePeerCameras();
    _publish();
  }

  /// Re-point a paired phone camera at a new stream URL (it answered at another
  /// address). No-op for unknown ids or an unchanged URL.
  Future<void> updatePeerCameraUrl(String id, String url) async {
    final idx = _peerCameras.indexWhere((c) => c.id == id);
    if (idx < 0) return;
    final existing = _peerCameras[idx];
    if (existing.rtspsStreamUrls['stream'] == url) return;
    _peerCameras = [..._peerCameras];
    _peerCameras[idx] = existing.copyWith(rtspsStreamUrls: {'stream': url});
    appLog('CAM', 'Phone camera $id re-pointed at a new address');
    await _savePeerCameras();
    _publish();
  }

  /// The paired phone camera for [hostId], if any.
  ProtectCamera? peerCameraForHost(String hostId) {
    for (final c in _peerCameras) {
      if (c.peerHostId == hostId) return c;
    }
    return null;
  }

  /// Remove a paired phone camera. No-op for other sources.
  Future<void> removePeerCamera(String cameraId) async {
    if (!_peerCameras.any((c) => c.id == cameraId)) return;
    _peerCameras = _peerCameras.where((c) => c.id != cameraId).toList();
    _selectedIds = {..._selectedIds}..remove(cameraId);
    appLog('CAM', 'Removed phone camera $cameraId');
    await _savePeerCameras();
    await ref.read(storageProvider).saveSelectedCameraIds(_selectedIds.toList());
    _publish();
  }

  /// Remove any locally-managed camera (manual URL or paired phone). Unifi
  /// cameras are owned by the console and cannot be removed here.
  Future<void> removeLocalCamera(String cameraId) async {
    if (_peerCameras.any((c) => c.id == cameraId)) {
      return removePeerCamera(cameraId);
    }
    return removeManualCamera(cameraId);
  }

  Future<List<ProtectCamera>> _loadPeerCameras(dynamic storage) async {
    try {
      final list = await storage.loadPeerCameras() as List<Map<String, dynamic>>;
      return list
          .map(ProtectCamera.fromJson)
          .where((c) => c.isPeer && c.peerHostId != null)
          .toList();
    } catch (e) {
      appLog('CAM', 'Failed to load phone cameras: $e');
      return [];
    }
  }

  Future<void> _savePeerCameras() async {
    try {
      await ref
          .read(storageProvider)
          .savePeerCameras(_peerCameras.map((c) => c.toJson()).toList());
    } catch (e) {
      appLog('CAM', 'Failed to save phone cameras: $e');
    }
  }

  Future<List<ProtectCamera>?> _loadCachedCameras(dynamic storage) async {
    try {
      final raw = await storage.read('cached_cameras');
      if (raw == null) return null;
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((j) => ProtectCamera.fromJson(j as Map<String, dynamic>)).toList();
    } catch (e) {
      appLog('CAM', 'Failed to load camera cache: $e');
      return null;
    }
  }

  Future<void> _saveCachedCameras(dynamic storage, List<ProtectCamera> cameras) async {
    try {
      await storage.write('cached_cameras', jsonEncode(cameras.map((c) => c.toJson()).toList()));
    } catch (e) {
      appLog('CAM', 'Failed to save camera cache: $e');
    }
  }

  Future<List<ProtectCamera>> _loadManualCameras(dynamic storage) async {
    try {
      final list = await storage.loadManualCameras() as List<Map<String, dynamic>>;
      return list.map(ProtectCamera.fromJson).toList();
    } catch (e) {
      appLog('CAM', 'Failed to load manual cameras: $e');
      return [];
    }
  }

  Future<void> _saveManualCameras() async {
    try {
      await ref
          .read(storageProvider)
          .saveManualCameras(_manualCameras.map((c) => c.toJson()).toList());
    } catch (e) {
      appLog('CAM', 'Failed to save manual cameras: $e');
    }
  }
}

final cameraNotifierProvider =
    AsyncNotifierProvider<CameraNotifier, CameraState>(CameraNotifier.new);
