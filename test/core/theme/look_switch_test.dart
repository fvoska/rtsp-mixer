import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/theme/app_theme.dart';
import 'package:rtsp_mixer/core/theme/toy_theme.dart';

/// MaterialApp animates between themes. Text styles of the two looks that do
/// not mix would throw in the middle of that, right where people switch.
void main() {
  final looks = {
    'dark': (AppTheme.dark, ToyTheme.night),
    'light': (AppTheme.light, ToyTheme.day),
    'oled': (AppTheme.darkOled, ToyTheme.nightOled),
  };
  for (final MapEntry(key: name, value: (plain, toy)) in looks.entries) {
    testWidgets('switching looks and back works in $name', (tester) async {
      Future<void> show(ThemeData theme) async {
        await tester.pumpWidget(MaterialApp(theme: theme, home: const _All()));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          expect(tester.takeException(), isNull);
        }
        await tester.pumpAndSettle();
      }

      await show(plain);
      await show(toy);
      await show(plain);
    });
  }
}

class _All extends StatelessWidget {
  const _All();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ListView(children: [
          FilledButton(onPressed: () {}, child: const Text('a')),
          FilledButton.tonal(onPressed: () {}, child: const Text('b')),
          OutlinedButton(onPressed: () {}, child: const Text('c')),
          TextButton(onPressed: () {}, child: const Text('d')),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('e')),
              ButtonSegment(value: 1, label: Text('f')),
            ],
            selected: const {0},
            onSelectionChanged: (_) {},
          ),
          SwitchListTile(value: true, onChanged: (_) {}, title: const Text('g')),
          Slider(value: 0.5, onChanged: (_) {}),
          const Card(child: Text('h')),
          const TextField(decoration: InputDecoration(labelText: 'i')),
        ]),
        bottomNavigationBar: NavigationBar(destinations: const [
          NavigationDestination(icon: Icon(Icons.abc), label: 'j'),
          NavigationDestination(icon: Icon(Icons.abc), label: 'k'),
        ]),
      );
}
