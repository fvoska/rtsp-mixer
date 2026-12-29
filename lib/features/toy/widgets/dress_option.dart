import 'package:flutter/material.dart';

import '../../../core/theme/toy_theme.dart';
import 'dress_icons.dart';

/// Visible size of an option; the area that takes the tap is [DressOption.pitch]
/// and fills the gaps to its neighbours.
const kDressTile = 44.0;

/// One thing to pick, ringed while it is worn.
class DressOption extends StatelessWidget {
  const DressOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.pitch,
    this.glyph,
    this.color,
    this.child,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Distance from one option to the next, at least 50 to hold the ring.
  final double pitch;
  final DressGlyph? glyph;

  /// Stands on the tile instead of a [glyph].
  final Widget? child;

  /// The plastic itself; cream behind a [glyph] when null.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final toy = context.toy;
    // The main colour does not always stand out from the daylight table.
    final ring = Theme.of(context).brightness == Brightness.dark
        ? toy.link
        : toy.ink;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      child: _Press(
        onTap: onTap,
        builder: (context, pressed, focused) => SizedBox.square(
          dimension: pitch,
          child: Center(
            child: Container(
              width: kDressTile + 6,
              height: kDressTile + 6,
              padding: EdgeInsets.all(selected ? 4 : 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  width: 3,
                  color: selected
                      ? ring
                      : focused
                          ? toy.soft
                          : Colors.transparent,
                ),
              ),
              child: Transform.translate(
                offset: Offset(0, pressed ? 2 : 0),
                child: _tile(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile() {
    final base = color ?? ToyColors.cream;
    final radius = BorderRadius.circular(selected ? 9 : 13);
    final glyph = this.glyph;
    final child = this.child;
    if (glyph == null && child == null) {
      // Stands on a darker edge until it is ringed.
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Color.lerp(base, Colors.black, 0.25),
          borderRadius: radius,
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: selected ? 0 : 4),
          child: DecoratedBox(
            decoration: BoxDecoration(color: base, borderRadius: radius),
          ),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(color: base, borderRadius: radius),
      child: Center(
        child: child == null
            ? CustomPaint(
                size: const Size.square(DressGlyphPainter.field),
                painter: DressGlyphPainter(glyph!),
              )
            : ExcludeSemantics(child: child),
      ),
    );
  }
}

/// A headed block of options in rows of four.
class DressOptionGroup extends StatelessWidget {
  const DressOptionGroup({
    super.key,
    required this.title,
    required this.pitch,
    required this.children,
  });

  final String title;
  final double pitch;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: pitch * 4,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.only(left: (pitch - kDressTile) / 2),
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: context.toy.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Wrap(children: children),
          ],
        ),
      );
}

/// Tap, keyboard and focus.
class _Press extends StatefulWidget {
  const _Press({required this.onTap, required this.builder});

  final VoidCallback onTap;
  final Widget Function(BuildContext context, bool pressed, bool focused)
      builder;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _pressed = false;
  bool _focused = false;

  void _press(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (value) {
          if (mounted) setState(() => _focused = value);
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: widget.onTap,
          child: widget.builder(context, _pressed, _focused),
        ),
      );
}
