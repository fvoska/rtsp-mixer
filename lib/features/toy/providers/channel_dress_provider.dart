import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/channel_dress.dart';

/// The dress of every camera someone has dressed up, by camera id. A camera
/// that is not in the map wears [ChannelDress.defaultFor] its place in the mix.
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
