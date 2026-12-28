import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/spacing.dart';
import '../../../core/widgets/look_page.dart';
import '../../toy/providers/channel_dress_provider.dart';
import '../../toy/widgets/plastic_swatch.dart';

typedef OrderedRoom = ({String id, String name});

/// Puts the rooms of the session in another order, for those who do not drag
/// the channels themselves. [onReorder] gets the ids after every move.
Future<void> showRoomOrder(
  BuildContext context, {
  required List<OrderedRoom> rooms,
  required ValueChanged<List<String>> onReorder,
}) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => _RoomOrder(rooms: rooms, onReorder: onReorder),
    );

class _RoomOrder extends ConsumerStatefulWidget {
  const _RoomOrder({required this.rooms, required this.onReorder});

  final List<OrderedRoom> rooms;
  final ValueChanged<List<String>> onReorder;

  @override
  ConsumerState<_RoomOrder> createState() => _RoomOrderState();
}

class _RoomOrderState extends ConsumerState<_RoomOrder> {
  late final List<OrderedRoom> _rooms = [...widget.rooms];

  void _move(int from, int to) {
    setState(() => _rooms.insert(to, _rooms.removeAt(from)));
    widget.onReorder([for (final room in _rooms) room.id]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dresses = context.isToy ? ref.watchDresses() : null;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
            child: Text('Order of the rooms', style: theme.textTheme.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Spacing.lg, Spacing.xs, Spacing.lg, Spacing.sm),
            child: Text(
              'You can also hold a room on the monitor and drag it.',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          Flexible(
            child: ReorderableListView.builder(
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.only(bottom: Spacing.md),
              itemCount: _rooms.length,
              onReorderItem: _move,
              itemBuilder: (context, i) {
                final room = _rooms[i], dress = dresses?[room.id];
                return ListTile(
                  key: ValueKey(room.id),
                  contentPadding: const EdgeInsets.only(
                      left: Spacing.lg, right: Spacing.md),
                  leading: dress == null ? null : PlasticSwatch(dress.plastic),
                  title: Text(room.name,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: ReorderableDragStartListener(
                    index: i,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: SizedBox.square(
                        dimension: Touch.target,
                        child: Icon(Icons.drag_indicator,
                            semanticLabel: 'Move ${room.name}'),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
