import 'package:flutter/material.dart';

/// One line that shrinks a little before it is cut off.
class FittedLine extends StatelessWidget {
  const FittedLine(this.text, this.style, {super.key, this.end = false});

  final String text;
  final TextStyle style;

  /// Stands at the right end of its space.
  final bool end;

  static const _smallest = 0.8;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: end ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth / _smallest),
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ),
      );
}
