import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/widgets/look_page.dart';
import '../../landing/models/start_page.dart';

const startPageTexts = [
  (StartPage.cameras, 'Home cameras', 'With the rooms of last time'),
  (StartPage.phones, 'Paired phones', 'To listen to a phone, also far away'),
  (StartPage.microphone, 'Microphone', 'To leave this phone in the room'),
  (StartPage.landing, 'Landing page', 'To choose each time'),
];

/// Settings: what the app opens with.
class StartSettingsScreen extends ConsumerWidget {
  const StartSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return LookPage(
      title: 'When Roomtone opens',
      children: [
        LookGroup(
          note: 'It opens ready and waits for you to start. If it was '
              'listening or sharing when it closed, it goes on with that.',
          children: [
            RadioGroup<StartPage>(
              groupValue: settings.startPage,
              onChanged: (page) {
                if (page != null) notifier.setStartPage(page);
              },
              child: Column(
                children: [
                  for (final (page, title, line) in startPageTexts)
                    RadioListTile(
                      value: page,
                      title: Text(title),
                      subtitle: Text(line),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
