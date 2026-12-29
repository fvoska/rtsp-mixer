import 'package:flutter/material.dart';

import '../../../core/theme/status_colors.dart';
import '../../../core/theme/toy_theme.dart';
import '../../peer/helpers/peer_urls.dart';
import '../../toy/models/channel_palette.dart';
import '../helpers/camera_subtitle.dart';
import '../models/protect_camera.dart';
import 'camera_source_badge.dart';
import '../../../core/theme/toy_plate.dart';

/// The colours of one room in the picker.
@immutable
class RoomRowSkin {
  const RoomRowSkin({
    required this.toy,
    required this.face,
    required this.edge,
    required this.ink,
    required this.soft,
    required this.key,
    required this.keyInk,
    required this.trackOn,
    required this.trackOff,
    required this.knobOn,
    required this.knobOff,
  });

  /// Moulded plastic, or a line on the page.
  final bool toy;
  final Color face;
  final Color edge;
  final Color ink;

  /// The second line of text.
  final Color soft;

  /// The badge that says where a camera comes from.
  final Color key;
  final Color keyInk;
  final Color trackOn;
  final Color trackOff;
  final Color knobOn;
  final Color knobOff;

  factory RoomRowSkin.toy(ChannelPalette p, ToyMode mode,
      {Color accent = ToyColors.yellow}) {
    // Plastic is almost black in this mode, and a black track would vanish.
    final oled = mode == ToyMode.oled;
    return RoomRowSkin(
      toy: true,
      face: p.base,
      edge: p.dark,
      ink: p.ink,
      soft: p.ink,
      key: ToyColors.black,
      keyInk: ToyColors.cream,
      trackOn: oled ? accent : ToyColors.black,
      trackOff: oled ? p.light : ToyColors.black.withValues(alpha: 0.35),
      knobOn: oled ? ToyColors.black : accent,
      knobOff: ToyColors.cream,
    );
  }

  /// [off]: a room that is switched off steps back.
  factory RoomRowSkin.plain(ThemeData theme, {bool off = false}) {
    final scheme = theme.colorScheme;
    return RoomRowSkin(
      toy: false,
      face: Colors.transparent,
      edge: scheme.outlineVariant,
      ink: off ? scheme.onSurfaceVariant : scheme.onSurface,
      soft: scheme.onSurfaceVariant,
      key: scheme.secondaryContainer,
      keyInk: scheme.onSecondaryContainer,
      trackOn: scheme.primary,
      trackOff: Color.lerp(
              theme.scaffoldBackgroundColor, scheme.onSurfaceVariant, 0.45) ??
          scheme.outline,
      knobOn: scheme.onPrimary,
      knobOff: scheme.surface,
    );
  }
}

/// One room to switch on or off. The whole row is the switch; the handle and
/// the bin are the only parts with a job of their own.
class RoomRow extends StatelessWidget {
  const RoomRow({
    super.key,
    required this.camera,
    required this.skin,
    required this.selected,
    required this.showSource,
    required this.stacked,
    required this.onToggle,
    required this.onFix,
    this.onRemove,
    this.handle,
  });

  final ProtectCamera camera;
  final RoomRowSkin skin;
  final bool selected;
  final bool showSource;

  /// Controls go below the words: there is no room beside them.
  final bool stacked;
  final VoidCallback onToggle;

  /// Called instead of [onToggle] while the camera has a [cameraTrouble].
  final VoidCallback onFix;
  final VoidCallback? onRemove;
  final Widget? handle;


  /// Whether a row [width] wide leaves too little for the words next to its
  /// controls.
  static bool stacks(
    double width, {
    required bool handle,
    required bool remove,
    required bool trouble,
    required TextScaler scaler,
  }) {
    final scale = scaler.scale(16) / 16;
    final controls = (trouble ? 78 * scale : 66.0) + (remove ? 48 : 0);
    final words = width - 40 - (handle ? 44 : 0) - controls - 12;
    return words < 116 * scale;
  }

  @override
  Widget build(BuildContext context) {
    final trouble = cameraTrouble(camera);
    final name = cameraName(camera);
    final status = trouble != null
        ? cameraTroubleReason(trouble)
        : selected
            ? 'Will listen'
            : 'Off';
    // "Connected" goes without saying.
    final detail = trouble != null || (camera.isUnifi && camera.isConnected)
        ? null
        // The badge already says that it is a phone.
        : camera.isPeer && showSource
            ? peerAddressLabel(camera.defaultStreamUrl)
            : cameraSubtitle(camera);
    final fix = switch (trouble) {
      CameraTrouble.rtspOff => 'Fix this',
      CameraTrouble.offline => 'Check again',
      CameraTrouble.addressLost || null => null,
    };
    final act = trouble == null
        ? onToggle
        : fix == null
            ? null
            : onFix;

    final words = _Words(
      name: name,
      status: status,
      detail: detail,
      offline: camera.isUnifi && !camera.isConnected && trouble == null,
      source: showSource ? camera.source : null,
      skin: skin,
    );
    final control = trouble == null
        ? RoomSwitch(on: selected, skin: skin)
        : fix == null
            ? null
            : _FixLabel(fix, color: skin.ink);
    final bin = onRemove == null
        ? null
        : IconButton(
            onPressed: onRemove,
            tooltip: 'Remove camera',
            color: skin.ink,
            constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            icon: const Icon(Icons.delete_outline),
          );

    final row = stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [?handle, Expanded(child: words)]),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ?bin,
                  const Spacer(),
                  ?control,
                ],
              ),
            ],
          )
        : Row(children: [
            ?handle,
            Expanded(child: words),
            const SizedBox(width: 12),
            ?bin,
            ?control,
          ]);

    final side = skin.toy ? 18.0 : 20.0;
    final radius = BorderRadius.circular(skin.toy ? 20 : 0);
    final body = Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: radius,
        onTap: act,
        excludeFromSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 78),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                handle == null ? side : 6, 10, side, skin.toy ? 14 : 10),
            child: IconTheme.merge(
              data: IconThemeData(color: skin.ink),
              child: Align(heightFactor: 1, child: row),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      toggled: trouble == null ? selected : null,
      button: trouble != null && act != null ? true : null,
      label: [
        name,
        status,
        ?detail,
        if (showSource) CameraSourceBadge.nameOf(camera.source),
        ?fix,
      ].join(', '),
      onTap: act,
      child: skin.toy
          ? CustomPaint(
              painter: ToyPlatePainter(face: skin.face, edge: skin.edge),
              child: body,
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: skin.edge)),
              ),
              child: body,
            ),
    );
  }
}

class _Words extends StatelessWidget {
  const _Words({
    required this.name,
    required this.status,
    required this.detail,
    required this.offline,
    required this.source,
    required this.skin,
  });

  final String name;
  final String status;
  final String? detail;
  final bool offline;
  final CameraSource? source;
  final RoomRowSkin skin;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final detail = this.detail, source = this.source;
    final small = text.bodyMedium?.copyWith(
      fontSize: 14,
      height: 1.3,
      color: skin.soft,
    );
    return ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.titleMedium?.copyWith(
              fontSize: 18,
              height: 1.2,
              color: skin.ink,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                status,
                style: text.bodyMedium?.copyWith(
                  fontSize: 15,
                  height: 1.3,
                  color: skin.soft,
                ),
              ),
              if (source != null)
                CameraSourceBadge(
                  source: source,
                  color: skin.key,
                  ink: skin.keyInk,
                ),
            ],
          ),
          if (detail != null)
            offline
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(
                        Icons.cloud_off_outlined,
                        size: 16,
                        color: skin.toy
                            ? skin.ink
                            : context.statusColors.offline,
                      ),
                      Flexible(child: Text(detail, style: small)),
                    ],
                  )
                : Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: small,
                  ),
        ],
      ),
    );
  }
}

class _FixLabel extends StatelessWidget {
  const _FixLabel(this.label, {required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    color: color,
                    decoration: TextDecoration.underline,
                    decorationColor: color,
                  ),
            ),
          ),
        ),
      );
}

/// Only the drawing: the row around it takes the tap.
class RoomSwitch extends StatelessWidget {
  const RoomSwitch({super.key, required this.on, required this.skin});

  final bool on;
  final RoomRowSkin skin;

  @override
  Widget build(BuildContext context) {
    final time = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 150);
    return ExcludeSemantics(
      child: SizedBox(
        width: 66,
        height: 48,
        child: Center(
          child: AnimatedContainer(
            duration: time,
            width: 62,
            height: 34,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: on ? skin.trackOn : skin.trackOff,
              borderRadius: BorderRadius.circular(17),
            ),
            child: AnimatedAlign(
              duration: time,
              alignment: on ? Alignment.centerRight : Alignment.centerLeft,
              child: AnimatedContainer(
                duration: time,
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? skin.knobOn : skin.knobOff,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
