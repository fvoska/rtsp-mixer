import 'package:flutter/material.dart';

import '../../../core/look/app_look.dart';
import '../../../core/theme/toy_theme.dart';
import '../../../core/widgets/look_icons.dart';
import '../../toy/models/channel_dress.dart';
import 'cassette_painter.dart';
import 'tape_colors.dart';

/// Before the first session: a blank cassette, or its plain counterpart.
class NoSessions extends StatelessWidget {
  const NoSessions({super.key, required this.look});

  final AppLook look;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final toy = look == AppLook.toy;
    final quiet = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 12,
        children: [
          if (toy)
            const _BlankTape()
          else
            IconTheme(
              data: IconThemeData(size: 48, color: quiet),
              child: LookIcon(LookGlyph.sessions, look: look),
            ),
          Text(
            toy ? 'No tapes yet' : 'No sessions yet',
            textAlign: TextAlign.center,
            style: toy
                ? theme.textTheme.headlineSmall
                    ?.copyWith(color: context.toy.ink)
                : theme.textTheme.titleMedium,
          ),
          Text(
            toy
                ? 'Start listening on the Monitor tab. '
                    'Every session ends up here as a tape.'
                : 'Start monitoring on the Monitor tab. '
                    'Your sessions will appear here.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: toy ? context.toy.soft : quiet),
          ),
        ],
      ),
    );
  }
}

class _BlankTape extends StatelessWidget {
  const _BlankTape();

  @override
  Widget build(BuildContext context) {
    final colors = TapeColors.of(
        context, const TapePlastics(ToyPlastic.tomato, ToyPlastic.sky));
    return ExcludeSemantics(
      child: SizedBox(
        width: 240,
        child: AspectRatio(
          aspectRatio: CassettePainter.grid.aspectRatio,
          child: CustomPaint(painter: CassettePainter(colors)),
        ),
      ),
    );
  }
}
