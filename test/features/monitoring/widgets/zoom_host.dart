import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rtsp_mixer/core/logging/app_logger.dart';
import 'package:rtsp_mixer/core/theme/spacing.dart';
import 'package:rtsp_mixer/features/monitoring/models/video_view.dart';
import 'package:rtsp_mixer/features/monitoring/providers/video_views_provider.dart';
import 'package:rtsp_mixer/features/monitoring/widgets/zoom_surface.dart';

export 'package:rtsp_mixer/features/monitoring/widgets/zoom_surface.dart' show kDoubleTapZoom;

/// Hosts [ZoomSurface] the way a card in a scrolling page would, which is the
/// hardest place for its gestures.
///
/// A camera's picture with its zoom remembered under [cameraId].
class CameraPicture extends ConsumerWidget {
  const CameraPicture({super.key, required this.cameraId, required this.child});

  final String cameraId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(
      videoViewsProvider.select((views) => views[cameraId] ?? VideoView.whole),
    );
    return ZoomablePicture(
      // A card can be handed another camera when the list changes.
      key: ValueKey('picture-$cameraId'),
      view: view,
      onViewChanged: (next) {
        try {
          ref.read(videoViewsProvider.notifier).setView(cameraId, next);
        } catch (e) {
          appLog('VIDEO', 'Could not remember picture zoom: $e');
        }
      },
      child: child,
    );
  }
}

/// A 16:9 picture that zooms and pans (see [ZoomSurface]), made for a page
/// that scrolls. The buttons sit under the picture, so nothing covers it.
class ZoomablePicture extends StatelessWidget {
  const ZoomablePicture({
    super.key,
    required this.view,
    required this.onViewChanged,
    required this.child,
  });

  final VideoView view;

  /// Called once per finished change, not for every frame of a gesture.
  final ValueChanged<VideoView> onViewChanged;
  final Widget child;

  @override
  Widget build(BuildContext context) => ZoomSurface(
        view: view,
        onViewChanged: onViewChanged,
        builder: (context, zoom, picture) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              // Nested inside a 20px card, so this rounds less.
              borderRadius: BorderRadius.circular(Radii.inner),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    picture,
                    if (zoom.heading.isZoomed)
                      Positioned(
                        left: Spacing.sm,
                        top: Spacing.sm,
                        child: IgnorePointer(
                          child: PictureMap(view: zoom.shown),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            _controls(context, zoom),
          ],
        ),
        child: child,
      );

  Widget _controls(BuildContext context, ZoomHandle zoom) {
    final theme = Theme.of(context);
    final times = zoomTimes(zoom.heading.scale);
    return SizedBox(
      height: Touch.target,
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: zoom.canZoomOut
                  ? TextButton.icon(
                      onPressed: zoom.showAll,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsetsDirectional.only(end: 12),
                      ),
                      icon: const Icon(Icons.fit_screen, size: 20),
                      label: const Text('Show all', maxLines: 1),
                    )
                  : Text(
                      'Double-tap to zoom',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
          ),
          _HoldButton(
            icon: Icons.remove,
            label: 'Zoom out',
            onTap: zoom.canZoomOut ? zoom.stepOut : null,
            onHoldStart: zoom.startZoomOut,
            onHoldEnd: zoom.stopZoom,
          ),
          SizedBox(
            width: 40,
            child: Text(
              '$times×',
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              semanticsLabel: 'Zoom $times times',
            ),
          ),
          _HoldButton(
            icon: Icons.add,
            label: 'Zoom in',
            onTap: zoom.canZoomIn ? zoom.stepIn : null,
            onHoldStart: zoom.startZoomIn,
            onHoldEnd: zoom.stopZoom,
          ),
        ],
      ),
    );
  }
}

/// An icon button that also repeats while held down.
class _HoldButton extends StatelessWidget {
  const _HoldButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.onHoldStart,
    required this.onHoldEnd,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        // Long-press belongs to holding; a mouse still gets the tooltip.
        triggerMode: TooltipTriggerMode.manual,
        child: GestureDetector(
          onLongPressStart: onTap == null ? null : (_) => onHoldStart(),
          onLongPressEnd: (_) => onHoldEnd(),
          onLongPressCancel: onHoldEnd,
          child: IconButton(
            onPressed: onTap,
            icon: Icon(icon),
            constraints: const BoxConstraints.tightFor(
              width: Touch.target,
              height: Touch.target,
            ),
          ),
        ),
      );
}
