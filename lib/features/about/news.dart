import '../../core/services/update_checker.dart' show isNewerVersion;
import 'changelog.dart';

/// What people are told about after an update, in the order it is shown.
enum NewsKind {
  changed('Works differently now'),
  added('New'),
  fixed('Fixed'),
  faster('Faster');

  const NewsKind(this.title);

  final String title;

  /// Null for what only matters to those who build the app.
  static NewsKind? _of(String heading) {
    if (heading.contains('BREAKING')) return changed;
    return switch (heading) {
      'Features' => added,
      'Bug Fixes' => fixed,
      'Performance' => faster,
      _ => null,
    };
  }
}

/// What an update to [version] brought.
class News {
  const News({required this.version, required this.items});

  final String version;

  /// In the order of [NewsKind], newest first, and no kind without a line.
  final Map<NewsKind, List<String>> items;
}

/// `([#84](…))`, `([95f091b](…))` and `, closes [#2](…)` at the end of an entry.
final _references = RegExp(
  r'(?:\s*\((?:\[[^\]]*\]\([^)]*\)(?:,\s*)?)+\)'
  r'|,?\s*closes(?:\s+\[[^\]]*\]\([^)]*\))+)+\s*$',
);

/// An entry of the changelog as a sentence: no scope, no links.
String newsLine(String entry) {
  var parts = parseInlineMarkdown(entry.replaceFirst(_references, ''));
  if (parts.isNotEmpty && parts.first.isBold && parts.first.text.endsWith(':')) {
    parts = parts.sublist(1);
  }
  final text = parts.map((p) => p.text).join().trim();
  return text.isEmpty ? '' : text[0].toUpperCase() + text.substring(1);
}

/// What came after [seen], up to and including [running]. Without [seen] only
/// what [running] itself brought. Null when there is nothing to tell.
News? newsSince(
  List<ChangelogRelease> releases, {
  required String running,
  String? seen,
}) {
  final found = {for (final kind in NewsKind.values) kind: <String>[]};
  for (final release in releases) {
    final isNew = seen == null
        ? release.version == running
        : isNewerVersion(release.version, seen) &&
            !isNewerVersion(release.version, running);
    if (!isNew) continue;
    for (final section in release.sections) {
      final kind = NewsKind._of(section.heading);
      if (kind == null) continue;
      found[kind]!.addAll(
          section.entries.map(newsLine).where((line) => line.isNotEmpty));
    }
  }
  found.removeWhere((_, lines) => lines.isEmpty);
  return found.isEmpty ? null : News(version: running, items: found);
}
