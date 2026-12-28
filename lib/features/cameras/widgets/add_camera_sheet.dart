import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/status_colors.dart';
import '../../../core/theme/toy_plate.dart';
import '../../../core/widgets/look_page.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/models/channel_palette.dart';
import '../../toy/providers/channel_dress_provider.dart';
import '../helpers/camera_subtitle.dart';
import '../models/protect_camera.dart';
import 'camera_source_badge.dart';

/// Rooms that are not in the running session yet; a tap adds one to it. In
/// Playful each shows the plastic its channel is going to have.
class AddCameraSheet extends ConsumerWidget {
  const AddCameraSheet({
    super.key,
    required this.cameras,
    required this.showSource,
    required this.isThird,
    required this.onPick,
  });

  final List<ProtectCamera> cameras;
  final bool showSource;

  /// Two rooms play already.
  final bool isThird;
  final void Function(String cameraId) onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final toy = context.isToy;
    final dresses = toy
        ? ref.watchDresses()
        : const <String, ChannelDress>{};
    final edge = toy ? 16.0 : 20.0;
    final soft = lookSoft(context)
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(edge, 22, edge, 8),
            child: Semantics(
              header: true,
              child: Text(
                'Add camera to session',
                style: theme.textTheme.titleLarge?.copyWith(fontSize: 20),
              ),
            ),
          ),
          if (cameras.isEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(edge, 0, edge, 20),
              child: Text('All cameras are already in this session.',
                  style: soft),
            )
          else ...[
            if (isThird)
              Padding(
                padding: EdgeInsets.fromLTRB(edge, 0, edge, 8),
                child: Text(
                  'More than two rooms uses more battery.',
                  style: soft,
                ),
              ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: cameras.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, indent: edge, endIndent: edge),
                itemBuilder: (_, i) => _row(
                  context,
                  cameras[i],
                  dresses[cameras[i].id] ?? const ChannelDress(),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, ProtectCamera camera, ChannelDress dress) {
    // The same verdict as in the picker.
    final trouble = cameraTrouble(camera);
    return ListTile(
      enabled: trouble == null,
      leading: context.isToy
          ? _Swatch(dress.plastic, gone: trouble != null)
          : Icon(
              Icons.circle,
              size: 12,
              color: trouble == null && (!camera.isUnifi || camera.isConnected)
                  ? context.statusColors.live
                  : context.statusColors.offline,
            ),
      title: Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(cameraName(camera),
              maxLines: 2, overflow: TextOverflow.ellipsis),
          if (showSource) CameraSourceBadge(source: camera.source),
        ],
      ),
      subtitle: Text(
        trouble == null ? cameraSubtitle(camera) : cameraTroubleReason(trouble),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: trouble == null ? () => onPick(camera.id) : null,
    );
  }
}

/// A piece of the channel's plastic.
class _Swatch extends StatelessWidget {
  const _Swatch(this.plastic, {required this.gone});

  final ToyPlastic plastic;
  final bool gone;

  @override
  Widget build(BuildContext context) {
    final palette =
        ChannelPalette.of(plastic, ToyMode.of(context), gone: gone);
    return CustomPaint(
      size: const Size(34, 38),
      painter: ToyPlatePainter(
          face: palette.base, edge: palette.dark, radius: 10, lip: 4),
    );
  }
}
