import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/widgets/look_page.dart';
import '../helpers/on_android.dart';
import '../widgets/colors_group.dart';
import '../widgets/look_picker.dart';

/// Settings: the look of the app and its colours.
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final theme = Theme.of(context);
    return LookPage(
      title: 'Appearance',
      children: [
        LookGroup(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  LookPicker(look: settings.look, onPick: notifier.setLook),
                  // Labels only: with icons the three segments overflow on a
                  // ~320dp phone.
                  SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                          value: ThemeMode.system, label: Text('System')),
                      ButtonSegment(
                          value: ThemeMode.light, label: Text('Light')),
                      ButtonSegment(
                          value: ThemeMode.dark, label: Text('Dark')),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (selection) {
                      if (selection.isEmpty) return;
                      notifier.setThemeMode(selection.first);
                    },
                  ),
                ],
              ),
            ),
            SwitchListTile(
              title: const Text('OLED black'),
              subtitle:
                  Text(_oledSubtitle(theme.brightness, settings.oledDark)),
              value: settings.oledDark,
              onChanged: notifier.setOledDark,
            ),
          ],
        ),
        ColorsGroup(
          look: settings.look,
          colors: settings.colors,
          onChanged: notifier.setColors,
        ),
        if (onAndroid)
          LookGroup(
            children: [
              SwitchListTile(
                title: const Text('App icon and splash match'),
                subtitle: Text(settings.matchLauncher
                    ? 'Both follow Playful or Plain, in their own colours. The icon changes after you leave '
                        'the app, not while it is listening, and may move on '
                        'your home screen.'
                    : 'Always the Playful icon and splash.'),
                value: settings.matchLauncher,
                onChanged: notifier.setMatchLauncher,
              ),
            ],
          ),
      ],
    );
  }

  /// Copy for the OLED switch.
  ///
  /// The toggle stays usable in light mode — it is a property of the dark
  /// theme, not a mode of its own — so when light is on screen the subtitle has
  /// to say the flip won't show yet. [brightness] is the *rendered* brightness,
  /// which is what makes this honest under System: it reads light or dark from
  /// the OS rather than guessing from the stored ThemeMode.
  String _oledSubtitle(Brightness brightness, bool enabled) {
    final base = enabled
        ? 'Pure-black backgrounds — a black pixel emits no light on OLED'
        : 'Dark mode uses its normal dark backgrounds';
    if (brightness == Brightness.dark) return base;
    return '$base. Applies once dark mode is active.';
  }
}
