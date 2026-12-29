import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/video_view.dart';

/// The zoom and position of each camera's picture, by camera id, kept across
/// sessions and app restarts. A camera that is not in the map shows its whole
/// picture.
class VideoViewsNotifier extends Notifier<Map<String, VideoView>> {
  static const storageKey = 'video_views';

  /// Cameras the user already touched before the stored views arrived; what
  /// they just did wins over what was saved.
  final Set<String> _touched = {};

  Future<void>? _loading;

  @override
  Map<String, VideoView> build() {
    _loading = _load();
    return const {};
  }

  Future<void> _load() async {
    try {
      final raw = await ref.read(storageProvider).read(storageKey);
      if (raw == null) return;
      final json = jsonDecode(raw);
      if (json is! Map) return;
      final stored = <String, VideoView>{};
      json.forEach((id, value) {
        final view = VideoView.fromJson(value);
        if (id is String && view.isZoomed && !_touched.contains(id)) {
          stored[id] = view;
        }
      });
      state = {...stored, ...state};
    } catch (e) {
      appLog('VIDEO', 'Could not load picture zoom: $e');
    }
  }

  void setView(String cameraId, VideoView view) {
    _touched.add(cameraId);
    if ((state[cameraId] ?? VideoView.whole) == view) return;
    final next = {...state};
    if (view.isZoomed) {
      next[cameraId] = view;
    } else {
      next.remove(cameraId);
    }
    state = next;
    _save();
  }

  /// The crops of another phone. Cameras it does not know keep theirs.
  Future<void> adopt(Map<String, VideoView> views) async {
    if (views.isEmpty) return;
    _touched.addAll(views.keys);
    state = {...state, ...views}..removeWhere((_, view) => !view.isZoomed);
    await _save();
  }

  Future<void> _save() async {
    try {
      // Saving writes every camera, so wait until the stored ones are in the
      // map: a zoom made in the first moments must not erase the others.
      await _loading;
      await ref.read(storageProvider).write(
            storageKey,
            jsonEncode({
              for (final e in state.entries) e.key: e.value.toJson(),
            }),
          );
    } catch (e) {
      appLog('VIDEO', 'Could not save picture zoom: $e');
    }
  }
}

final videoViewsProvider =
    NotifierProvider<VideoViewsNotifier, Map<String, VideoView>>(
  VideoViewsNotifier.new,
);
