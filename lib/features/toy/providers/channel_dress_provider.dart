import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../cameras/providers/camera_state.dart';
import '../models/channel_dress.dart';

/// The dress of every camera someone has dressed up, by camera id. To show a
/// camera, use [WornDresses.watchDresses] instead.
class ChannelDressNotifier extends Notifier<Map<String, ChannelDress>> {
  static const storageKey = 'channel_dress';

  /// Dressed before the stored dresses arrived; those choices win.
  final Set<String> _touched = {};
  Future<void>? _loading;

  @override
  Map<String, ChannelDress> build() {
    _loading = _load();
    return const {};
  }

  Future<void> _load() async {
    try {
      final raw = await ref.read(storageProvider).read(storageKey);
      if (raw == null) return;
      final json = jsonDecode(raw);
      if (json is! Map) return;
      final stored = <String, ChannelDress>{
        for (final e in json.entries)
          if (e.key is String && !_touched.contains(e.key))
            e.key as String: ChannelDress.fromJson(e.value),
      };
      state = {...stored, ...state};
    } catch (e) {
      appLog('LOOK', 'Could not load channel dress: $e');
    }
  }

  void setDress(String cameraId, ChannelDress dress) {
    _touched.add(cameraId);
    if (state[cameraId] == dress) return;
    state = {...state, cameraId: dress};
    _save();
  }

  /// The dresses of another phone. Cameras it does not know keep theirs.
  Future<void> adopt(Map<String, ChannelDress> dresses) async {
    if (dresses.isEmpty) return;
    _touched.addAll(dresses.keys);
    state = {...state, ...dresses};
    await _save();
  }

  Future<void> _save() async {
    try {
      // Saving writes every camera, so wait for the stored ones first.
      await _loading;
      await ref.read(storageProvider).write(
            storageKey,
            jsonEncode({
              for (final e in state.entries) e.key: e.value.toJson(),
            }),
          );
    } catch (e) {
      appLog('LOOK', 'Could not save channel dress: $e');
    }
  }
}

final channelDressProvider =
    NotifierProvider<ChannelDressNotifier, Map<String, ChannelDress>>(
  ChannelDressNotifier.new,
);

/// What every known camera wears, by camera id. A camera nobody has dressed up
/// gets a plastic by its place among all cameras, not in the session, so it
/// looks the same in the picker, on the desk and on last night's tapes.
///
/// Not a provider of its own: a computed one is refreshed by the first widget
/// that rebuilds and then marks the others in the middle of that build.
extension WornDresses on WidgetRef {
  Map<String, ChannelDress> watchDresses() => _worn(
        watch(channelDressProvider),
        watch(cameraNotifierProvider.select(_ids)),
      );

  Map<String, ChannelDress> readDresses() => _worn(
        read(channelDressProvider),
        _ids(read(cameraNotifierProvider)),
      );

  static String _ids(AsyncValue<CameraState> cameras) =>
      cameras.value?.cameras.map((c) => c.id).join('\n') ?? '';

  static Map<String, ChannelDress> _worn(
          Map<String, ChannelDress> chosen, String ids) =>
      {
        if (ids.isNotEmpty)
          for (final (i, id) in ids.split('\n').indexed)
            id: ChannelDress.defaultFor(i),
        ...chosen,
      };
}
