import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/look/app_look.dart';
import '../../../core/theme/spacing.dart';
import '../helpers/camera_subtitle.dart';
import '../models/protect_camera.dart';
import 'room_row.dart';

/// Every room between [header] and [footer]: one column, two when wide. [onReorder] adds
/// handles, and then it is one column at any width, because dragging needs
/// that.
class RoomList extends StatelessWidget {
  const RoomList({
    super.key,
    required this.look,
    required this.header,
    required this.footer,
    required this.rooms,
    required this.skinOf,
    required this.selectedIds,
    required this.showSource,
    required this.onToggle,
    required this.onFix,
    required this.onRemove,
    required this.onReorder,
  });

  final AppLook look;
  final Widget header;
  final Widget footer;
  final List<ProtectCamera> rooms;
  final RoomRowSkin Function(ProtectCamera camera) skinOf;
  final Set<String> selectedIds;
  final bool showSource;
  final void Function(ProtectCamera camera) onToggle;
  final void Function(ProtectCamera camera) onFix;
  final void Function(ProtectCamera camera) onRemove;
  final void Function(int from, int to)? onReorder;

  static const _oneColumn = 640.0, _twoColumns = 960.0;

  /// Width from which there are two columns, at normal text size.
  static const _wideFrom = 600.0;

  bool get _toy => look == AppLook.toy;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final scaler = MediaQuery.textScalerOf(context);
          final margin = _toy ? 12.0 : 0.0;
          final gap = _toy ? 10.0 : 24.0;
          final reorder = onReorder;
          final wide = box.maxWidth >=
              _wideFrom * math.max(1, scaler.scale(16) / 16);
          final columns = reorder == null && wide && rooms.length > 1 ? 2 : 1;
          final room = box.maxWidth - 2 * margin;
          final width = math.max(
              0.0, math.min(room, columns == 2 ? _twoColumns : _oneColumn));
          final side = margin + math.max(0, room - width) / 2;
          final padding = EdgeInsets.fromLTRB(side, 0, side, 8);
          final cell = (width - (columns - 1) * gap) / columns;

          if (reorder != null) {
            return ReorderableListView.builder(
              padding: padding,
              header: header,
              footer: footer,
              buildDefaultDragHandles: false,
              proxyDecorator: (child, _, _) => _Lifted(toy: _toy, child: child),
              itemCount: rooms.length,
              onReorderItem: reorder,
              itemBuilder: (context, i) => Padding(
                key: ValueKey(rooms[i].id),
                padding: EdgeInsets.only(bottom: _toy ? gap : 0),
                child: _row(rooms[i], cell, scaler,
                    handle: _Handle(index: i, camera: rooms[i])),
              ),
            );
          }
          final lines = (rooms.length / columns).ceil();
          return ListView.builder(
            padding: padding,
            itemCount: lines + 2,
            itemBuilder: (context, line) {
              if (line == 0) return header;
              if (line > lines) return footer;
              final first = (line - 1) * columns;
              Widget at(int i) => i < rooms.length
                  ? _row(rooms[i], cell, scaler)
                  : const SizedBox.shrink();
              return Padding(
                padding: EdgeInsets.only(bottom: _toy ? gap : 0),
                child: columns == 1
                    ? at(first)
                    : IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: gap,
                          children: [
                            Expanded(child: at(first)),
                            Expanded(child: at(first + 1)),
                          ],
                        ),
                      ),
              );
            },
          );
        },
      );

  Widget _row(
    ProtectCamera camera,
    double width,
    TextScaler scaler, {
    Widget? handle,
  }) {
    final removable = camera.isLocallyManaged;
    return RoomRow(
      key: ValueKey('room-${camera.id}'),
      camera: camera,
      skin: skinOf(camera),
      selected: selectedIds.contains(camera.id),
      showSource: showSource,
      stacked: RoomRow.stacks(
        width,
        handle: handle != null,
        remove: removable,
        trouble: cameraTrouble(camera) != null,
        scaler: scaler,
      ),
      onToggle: () => onToggle(camera),
      onFix: () => onFix(camera),
      onRemove: removable ? () => onRemove(camera) : null,
      handle: handle,
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle({required this.index, required this.camera});

  final int index;
  final ProtectCamera camera;

  @override
  Widget build(BuildContext context) => ReorderableDragStartListener(
        index: index,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          // Without this a tap here would switch the room.
          onTap: () {},
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: SizedBox.square(
              dimension: Touch.target,
              child: Icon(
                Icons.drag_indicator,
                semanticLabel: 'Move ${cameraName(camera)}',
              ),
            ),
          ),
        ),
      );
}

/// The row under the finger. Plain rows are lines on the page and need a
/// ground of their own once they leave it.
class _Lifted extends StatelessWidget {
  const _Lifted({required this.toy, required this.child});

  final bool toy;
  final Widget child;

  @override
  Widget build(BuildContext context) => Transform.scale(
        scale: MediaQuery.disableAnimationsOf(context) ? 1 : 1.02,
        child: toy
            ? Material(type: MaterialType.transparency, child: child)
            : Material(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                elevation: 4,
                child: child,
              ),
      );
}
