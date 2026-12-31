import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/look_page.dart';
import '../providers/whats_new_provider.dart';

/// What an update brought. Lies over the app, which is ready behind it, so
/// every way out of here is one tap.
class WhatsNewScreen extends ConsumerWidget {
  const WhatsNewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final news = ref.watch(whatsNewProvider);
    void leave() => Navigator.maybePop(context);
    return LookPage.filled(
      title: news == null ? 'What\'s new' : 'What\'s new in ${news.version}',
      maxWidth: 640,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (news != null)
                    for (final MapEntry(key: kind, value: lines)
                        in news.items.entries)
                      LookGroup(
                        title: kind.title,
                        children: [for (final line in lines) _Line(line)],
                      ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              child: OverflowBar(
                spacing: 12,
                overflowSpacing: 4,
                overflowAlignment: OverflowBarAlignment.center,
                alignment: MainAxisAlignment.spaceBetween,
                children: [
                  FilledButton(
                    onPressed: leave,
                    child: const Text('Continue'),
                  ),
                  TextButton(onPressed: leave, child: const Text('Skip')),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(
            horizontal: context.isToy ? 16 : 20, vertical: 12),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(fontSize: 16, height: 1.35),
        ),
      );
}
