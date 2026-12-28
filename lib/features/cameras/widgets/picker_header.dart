import 'package:flutter/material.dart';

import '../../../core/look/app_look.dart';
import '../../../core/theme/toy_theme.dart';
import 'add_camera_menu.dart';
import 'camera_sort_sheet.dart';
import '../../../core/theme/toy_plate.dart';

/// The black display of the desk while nothing runs, with the key that adds a
/// room next to it.
class IdleDisplay extends StatelessWidget {
  const IdleDisplay({super.key, required this.line});

  final String line;

  @override
  Widget build(BuildContext context) {
    final toy = context.toy;
    TextStyle style(double size, FontWeight weight, Color color) => TextStyle(
          fontFamily: ToyTheme.family,
          fontSize: size,
          height: 1.2,
          fontWeight: weight,
          color: color,
        );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Expanded(
          // As on the running desk: a display does not grow with the text.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: toy.display,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.centerLeft,
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Not listening',
                        style:
                            style(21, FontWeight.w900, toy.displayInk)),
                    Text(line,
                        style:
                            style(14, FontWeight.w800, toy.displaySoft)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const AddCameraMenu(look: AppLook.toy),
      ],
    );
  }
}

/// What the list is about, and the keys that change it. Scrolls with the
/// rooms, so a short screen still shows some of them.
class PickerHeader extends StatelessWidget {
  const PickerHeader({
    super.key,
    required this.look,
    required this.line,
    required this.sortLabel,
    required this.onRefresh,
    this.note,
  });

  final AppLook look;

  /// How many rooms are chosen.
  final String line;

  /// Null with a single room: there is nothing to sort.
  final String? sortLabel;

  /// Null without a console to ask.
  final VoidCallback? onRefresh;

  /// A [PickerNote] that found no room by the start button.
  final Widget? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final toy = look == AppLook.toy;
    final sortLabel = this.sortLabel, onRefresh = this.onRefresh;
    final title = Semantics(
      header: true,
      child: Text(
        'Which rooms?',
        // Large as it is, it must not push the rooms off a small screen.
        textScaler:
            MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
        style: toy
            ? theme.textTheme.headlineSmall
                ?.copyWith(color: context.toy.ink, height: 1.15)
            : theme.textTheme.headlineMedium?.copyWith(height: 1.15),
      ),
    );
    final keys = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        if (sortLabel != null)
          Flexible(child: CameraSortKey(look: look, label: sortLabel)),
        if (onRefresh != null) _RefreshKey(look: look, onPressed: onRefresh),
      ],
    );
    return Padding(
      padding: toy
          ? const EdgeInsets.only(top: 4, bottom: 10)
          : const EdgeInsets.fromLTRB(20, 12, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: toy ? 12 : 4,
        children: [
          if (toy)
            IdleDisplay(line: line)
          else
            Row(
              children: [
                Expanded(child: title),
                const AddCameraMenu(look: AppLook.plain),
              ],
            ),
          Padding(
            padding: EdgeInsets.only(left: toy ? 6 : 0),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                if (toy)
                  title
                else
                  Text(
                    line,
                    style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant),
                  ),
                keys,
              ],
            ),
          ),
          ?note,
        ],
      ),
    );
  }
}

/// Says how the rooms are ordered and opens the choice.
class CameraSortKey extends StatelessWidget {
  const CameraSortKey({super.key, required this.look, required this.label});

  final AppLook look;
  final String label;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Sort cameras',
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: 'Sort cameras, $label',
          excludeSemantics: true,
          onTap: () => showCameraSortSheet(context),
          child: TextButton.icon(
            style: look == AppLook.toy
                ? _toyKey(context)
                : TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => showCameraSortSheet(context),
            icon: const Icon(Icons.sort, size: 20),
            label: Text(label),
          ),
        ),
      );
}

class _RefreshKey extends StatelessWidget {
  const _RefreshKey({required this.look, required this.onPressed});

  final AppLook look;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        style: look == AppLook.toy ? _toyKey(context, tight: true) : null,
        tooltip: 'Refresh cameras',
        onPressed: onPressed,
        icon: const Icon(Icons.refresh),
      );
}

ButtonStyle _toyKey(BuildContext context, {bool tight = false}) {
  final toy = context.toy;
  return toyKeyStyle(
    face: toy.key,
    edge: toy.keyEdge,
    ink: toy.keyInk,
    lip: 4,
    radius: 14,
    padding: EdgeInsets.symmetric(horizontal: tight ? 0 : 10, vertical: 4),
    textStyle: Theme.of(context).textTheme.labelLarge,
  );
}

/// More rooms cost more battery; worth knowing before the night starts.
class PickerNote extends StatelessWidget {
  const PickerNote({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      spacing: 10,
      children: [
        Icon(Icons.battery_alert_outlined,
            size: 20, color: theme.colorScheme.tertiary),
        Expanded(
          child: Text(
            'More than two rooms uses more battery. Best on the charger.',
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.3),
          ),
        ),
      ],
    );
  }
}
