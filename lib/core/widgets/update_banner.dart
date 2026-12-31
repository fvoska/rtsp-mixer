import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/external_link_launcher.dart';
import '../services/update_watch.dart';
import 'look_page.dart';

/// Strip telling the parent a newer Roomtone build is on GitHub, with a
/// one-tap route to the download.
///
/// Self-hiding like `ActiveSessionBar`: it renders `SizedBox.shrink` — taking
/// no layout space at all — whenever there is nothing to say. The update
/// check's loading and error states both collapse to "nothing to say", so a
/// slow or failed check is visually identical to today's app.
///
/// Dismissal is per version: hiding 1.15.0 stays hidden across relaunches,
/// but 1.16.0 re-arms the strip.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(updateWatchProvider.select((s) => s.offered));
    if (update == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    // A non-http(s) target renders no action at all rather than a button that
    // silently does nothing — the same rule the changelog links follow.
    final link = tryParseLaunchableLink(update.downloadUrl);
    final words = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        // Where it takes two lines, the second is not a lone "available".
        'Roomtone ${update.version} is\u00A0available',
        style:
            theme.textTheme.titleSmall?.copyWith(fontSize: 15, height: 1.3),
      ),
    );
    final keys = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (link != null)
          TextButton(
            // openExternalLink logs, refuses non-http(s) schemes and
            // never throws, so there is nothing to await or catch here.
            onPressed: () => openExternalLink(link),
            child: const Text('Download'),
          ),
        IconButton(
          icon: const Icon(Icons.close_rounded),
          tooltip: 'Dismiss',
          onPressed: ref.read(updateWatchProvider.notifier).dismiss,
        ),
      ],
    );
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    final strip = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      child: LayoutBuilder(
        // With large text on a small phone the keys go below the words. The
        // words start on the left either way.
        builder: (context, box) => box.maxWidth < 270 * scale
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // As far from this edge as from the other.
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: words,
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: keys,
                  ),
                ],
              )
            : Row(children: [Expanded(child: words), keys]),
      ),
    );
    // A panel, never the yellow of the display: a new build is information,
    // not a fault.
    if (context.isToy) {
      return Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 4),
        child: LookPanel(child: strip),
      );
    }
    return Material(
      color: LookDisplay.ground(context),
      shape: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
      child: strip,
    );
  }
}
