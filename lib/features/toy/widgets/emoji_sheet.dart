import 'package:flutter/material.dart';

import '../../../core/theme/spacing.dart';
import '../../../core/theme/toy_theme.dart';
import '../models/channel_dress.dart';
import 'toy_channel_art.dart';

/// An emoji in the system's own style, drawn just as on the channel.
class EmojiView extends StatelessWidget {
  const EmojiView(this.emoji, {super.key, this.size = 28});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size * 1.25),
        painter: _EmojiPainter(emoji, size),
      );
}

class _EmojiPainter extends CustomPainter {
  const _EmojiPainter(this.emoji, this.size);

  final String emoji;
  final double size;

  @override
  void paint(Canvas canvas, Size box) {
    canvas.translate(box.width / 2, box.height / 2);
    paintEmoji(canvas, emoji, size);
  }

  @override
  bool shouldRepaint(_EmojiPainter old) =>
      emoji != old.emoji || size != old.size;
}

/// Choose any emoji of the system: some that suit a room, and the keyboard for
/// all the others. Null when nothing was chosen.
Future<String?> showEmojiSheet(BuildContext context, {String? worn}) =>
    showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => _EmojiSheet(worn: worn),
    );

class _EmojiSheet extends StatefulWidget {
  const _EmojiSheet({required this.worn});

  final String? worn;

  @override
  State<_EmojiSheet> createState() => _EmojiSheetState();
}

class _EmojiSheetState extends State<_EmojiSheet> {
  static const _some = [
    ('Fox', '🦊'), ('Bear', '🐻'), ('Rabbit', '🐰'), ('Lion', '🦁'), //
    ('Panda', '🐼'), ('Koala', '🐨'), ('Unicorn', '🦄'), ('Owl', '🦉'),
    ('Dinosaur', '🦖'), ('Octopus', '🐙'), ('Whale', '🐳'), ('Turtle', '🐢'),
    ('Dog', '🐶'), ('Cat', '🐱'), ('Bee', '🐝'), ('Butterfly', '🦋'),
    ('Baby', '👶'), ('Girl', '👧'), ('Boy', '👦'), ('Teddy bear', '🧸'),
    ('Rocket', '🚀'), ('Rainbow', '🌈'), ('Sun', '☀️'), ('Sleeping', '😴'),
    ('Bed', '🛏️'), ('Sofa', '🛋️'), ('Door', '🚪'), ('House', '🏠'),
    ('Car', '🚗'), ('Tractor', '🚜'), ('Football', '⚽'), ('Guitar', '🎸'),
    ('Strawberry', '🍓'), ('Avocado', '🥑'), ('Cactus', '🌵'), ('Flower', '🌻'),
  ];

  bool _refused = false;

  void _typed(String text) {
    if (text.isEmpty) return;
    final emoji = emojiIn(text);
    if (emoji != null) {
      Navigator.of(context).pop(emoji);
    } else if (!_refused) {
      setState(() => _refused = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      // Stays above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding:
            const EdgeInsets.fromLTRB(Spacing.lg, 0, Spacing.lg, Spacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Emoji sticker', style: theme.textTheme.titleLarge),
            const SizedBox(height: Spacing.md),
            // First, so that it is not under the keyboard it opens.
            TextField(
              onChanged: _typed,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Any emoji from your keyboard',
                errorText: _refused ? 'That is not an emoji.' : null,
                errorMaxLines: 2,
              ),
            ),
            const SizedBox(height: Spacing.md),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                for (final (name, emoji) in _some)
                  Semantics(
                    button: true,
                    label: name,
                    selected: emoji == widget.worn,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.of(context).pop(emoji),
                      child: Container(
                        width: 52,
                        height: 52,
                        alignment: Alignment.center,
                        decoration: emoji == widget.worn
                            ? BoxDecoration(
                                border: Border.all(
                                    width: 3, color: context.toy.ink),
                                borderRadius: BorderRadius.circular(14),
                              )
                            : null,
                        child: EmojiView(emoji),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
