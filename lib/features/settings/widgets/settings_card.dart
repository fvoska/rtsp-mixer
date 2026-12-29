import 'package:flutter/material.dart';

import '../../../core/widgets/look_page.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/models/channel_palette.dart';

/// The cards of the first level: moulded panels in Playful, rows between
/// hairlines in Plain, like the ways on the landing page.
class SettingsCards extends StatelessWidget {
  const SettingsCards({super.key, required this.children});

  final List<SettingsCard> children;

  @override
  Widget build(BuildContext context) => context.isToy
      ? Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [for (final card in children) LookPanel(child: card)],
          ),
        )
      : LookGroup(children: children);
}

/// Leads to a page of settings and says how they are set.
class SettingsCard extends StatelessWidget {
  const SettingsCard({
    super.key,
    required this.icon,
    required this.plastic,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;

  /// Of the tile under the icon. Playful only.
  final ToyPlastic plastic;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        minTileHeight: 72,
        leading: context.isToy ? _tile(context) : Icon(icon, size: 28),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      );

  Widget _tile(BuildContext context) {
    final p = ChannelPalette.of(plastic, ToyMode.of(context));
    return Container(
      width: 44,
      height: 44,
      padding: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: p.dark,
        borderRadius: BorderRadius.circular(13),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.base,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, size: 24, color: p.ink),
      ),
    );
  }
}
