import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/services/external_link_launcher.dart'
    show openExternalLink, openMailtoLink, tryParseLaunchableLink;
import '../../../core/services/update_watch.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/widgets/look_page.dart';
import '../changelog.dart';

/// Version, author, licences and changelog, reachable from Settings.
///
/// Every runtime read (package info, bundled CHANGELOG asset) degrades
/// gracefully per CLAUDE.md — a failure resolves to a fallback state, never
/// an exception, so the page always renders and can never crash the app.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const String _contactEmail = 'filip@voska.tech';
  static const String _appName = 'Roomtone';

  /// Reads package info, swallowing any failure into null so the caller can
  /// render an "unavailable" state instead of throwing.
  Future<PackageInfo?> _loadPackageInfo() async {
    try {
      return await PackageInfo.fromPlatform();
    } catch (_) {
      return null;
    }
  }

  /// Loads the bundled CHANGELOG, resolving load failures to null.
  ///
  /// Reads through [bundle] — `DefaultAssetBundle.of(context)`, which falls
  /// back to [rootBundle] in the app and lets tests supply a fixed changelog
  /// instead of asserting against the repo's real one.
  Future<String?> _loadChangelog(AssetBundle bundle) async {
    try {
      return await bundle.loadString('CHANGELOG.md');
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LookPage(
      title: 'About',
      children: [
        // Resolves to "unavailable" if package_info fails.
        FutureBuilder<PackageInfo?>(
          future: _loadPackageInfo(),
          builder: (context, snapshot) {
            final info = snapshot.data;
            return _NamePlate(
              name: _appName,
              version: snapshot.connectionState != ConnectionState.done
                  ? 'Version …'
                  : info == null
                      ? 'Version unavailable'
                      : 'Version ${info.version} (build ${info.buildNumber})',
            );
          },
        ),
        const LookGroup(children: [_UpdateRow()]),
        LookGroup(
          title: 'Made by',
          children: [
            _Padded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Filip Voska',
                      style: ListTileTheme.of(context).titleTextStyle),
                  SelectableText(
                    _contactEmail,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 15,
                      height: 1.6,
                      color: theme.colorScheme.primary,
                      decoration: TextDecoration.underline,
                      decorationColor: theme.colorScheme.primary,
                    ),
                    // Fire-and-forget: openMailtoLink never throws and never
                    // rejects, so there is nothing to await here.
                    onTap: () => openMailtoLink(_contactEmail),
                  ),
                ],
              ),
            ),
            FutureBuilder<PackageInfo?>(
              future: _loadPackageInfo(),
              builder: (context, snapshot) => LookLink(
                icon: Icons.gavel_rounded,
                title: 'Open-source licenses',
                subtitle: 'Of the libraries inside Roomtone.',
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: _appName,
                  applicationVersion: snapshot.data?.version,
                ),
              ),
            ),
          ],
        ),
        // Bundled asset; null or empty shows a fallback line.
        FutureBuilder<String?>(
          future: _loadChangelog(DefaultAssetBundle.of(context)),
          builder: (context, snapshot) => LookGroup(
            title: 'What is new',
            children: _changelog(
              context,
              snapshot.connectionState == ConnectionState.done,
              snapshot.data?.trim() ?? '',
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _changelog(BuildContext context, bool loaded, String text) {
    Widget line(String words) =>
        _Padded(child: Text(words, style: _soft(context)));
    if (!loaded) return [line('Loading…')];
    if (text.isEmpty) return [line('The changelog is not available.')];
    // Parse the release-please subset by hand (no markdown renderer
    // dependency). An unexpected shape degrades to plain text so the page
    // never loses the changelog.
    final releases = parseChangelog(text);
    if (releases.isEmpty) {
      return [
        _Padded(
          child: SelectableText(
            text,
            style: _soft(context)?.copyWith(fontFamily: AppTypography.mono),
          ),
        ),
      ];
    }
    return [for (final release in releases) _ReleaseTile(release: release)];
  }
}

/// Looks for a newer version now, and leads to it when there is one.
class _UpdateRow extends ConsumerStatefulWidget {
  const _UpdateRow();

  @override
  ConsumerState<_UpdateRow> createState() => _UpdateRowState();
}

class _UpdateRowState extends ConsumerState<_UpdateRow> {
  bool _checking = false;

  /// How the last check from here went.
  UpdateAnswer? _answer;

  Future<void> _check() async {
    setState(() => _checking = true);
    final answer = await ref.read(updateWatchProvider.notifier).check();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _answer = answer;
    });
  }

  @override
  Widget build(BuildContext context) {
    final newer = ref.watch(updateWatchProvider.select((s) => s.newer));
    final link =
        newer == null ? null : tryParseLaunchableLink(newer.downloadUrl);
    return LookLink(
      icon: Icons.system_update_rounded,
      title: 'Check for updates',
      subtitle: _checking
          ? 'Checking…'
          : newer != null
              ? 'Roomtone ${newer.version} is available.'
                  '${link == null ? '' : ' Tap to download.'}'
              : switch (_answer) {
                  UpdateAnswer.failed =>
                    'Could not check. Is this phone online?',
                  UpdateAnswer.current => 'This is the newest version',
                  _ => 'See if there is a newer version',
                },
      trailing: null,
      onTap: _checking
          ? null
          : link != null
              ? () => openExternalLink(link)
              : _check,
    );
  }
}

/// The quieter ink on the ground of a group.
TextStyle? _soft(BuildContext context) => lookSoft(context)
    ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

class _Padded extends StatelessWidget {
  const _Padded({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(
            horizontal: context.isToy ? 16 : 20, vertical: 14),
        child: child,
      );
}

/// The app's name and version on the display of the desk.
class _NamePlate extends StatelessWidget {
  const _NamePlate({required this.name, required this.version});

  final String name;
  final String version;

  @override
  Widget build(BuildContext context) => LookDisplay(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    height: 1.15,
                    color: LookDisplay.strong(context),
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              version,
              style: Theme.of(context)
                  .textTheme
                  .bodyLarge
                  ?.copyWith(color: LookDisplay.soft(context)),
            ),
          ],
        ),
      );
}

/// One release of the changelog. Starts closed, so the page stays easy to scan
/// as history grows.
class _ReleaseTile extends StatelessWidget {
  const _ReleaseTile({required this.release});

  final ChangelogRelease release;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = release.date;
    final compareUrl = release.compareUrl;
    final releaseUri = compareUrl == null
        ? null
        : _releasePageUri(compareUrl, release.version);
    final inset =
        EdgeInsets.symmetric(horizontal: context.isToy ? 16 : 20);
    return ExpansionTile(
      iconColor: theme.colorScheme.onSurface,
      collapsedIconColor: theme.colorScheme.onSurface,
      tilePadding: inset,
      shape: const Border(),
      collapsedShape: const Border(),
      title: Text(
        release.version,
        style: ListTileTheme.of(context)
            .titleTextStyle
            ?.copyWith(color: theme.colorScheme.onSurface),
      ),
      subtitle: date == null ? null : Text(date, style: _soft(context)),
      childrenPadding: inset.copyWith(bottom: 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (release.sections.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Spacing.sm),
            child: Text(
              'No details recorded for this release.',
              style: _soft(context),
            ),
          )
        else
          for (final section in release.sections)
            _ReleaseSection(section: section),
        // The release page derived from the compare URL in the release
        // header, as a real link. Kept out of the ExpansionTile header on
        // purpose — a tappable span up there would compete with the tile's
        // own expand/collapse tap target.
        if (releaseUri != null) _ReleaseLink(url: releaseUri),
      ],
    );
  }
}

/// Derives the GitHub release page URL from a release-please compare URL and
/// version, e.g. `.../compare/v1.9.1...v1.9.2` + `1.9.2` becomes
/// `.../releases/tag/v1.9.2`.
///
/// Falls back to null when [rawCompareUrl] isn't a launchable link or doesn't
/// have the expected `owner/repo/compare/...` shape, so the row is simply
/// omitted rather than linking somewhere wrong.
Uri? _releasePageUri(String rawCompareUrl, String version) {
  final compareUri = tryParseLaunchableLink(rawCompareUrl);
  if (compareUri == null) return null;
  final segments = compareUri.pathSegments;
  final compareIndex = segments.indexOf('compare');
  if (compareIndex < 2) return null;
  final repoSegments = segments.sublist(0, compareIndex);
  return compareUri.replace(
    pathSegments: [...repoSegments, 'releases', 'tag', 'v$version'],
  );
}

/// "View release on GitHub" row linking a release to its GitHub release page.
class _ReleaseLink extends StatelessWidget {
  const _ReleaseLink({required this.url});

  final Uri url;

  @override
  Widget build(BuildContext context) {
    final label = url.host.endsWith('github.com')
        ? 'View release on GitHub'
        : 'View release';
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () {
          // Fire-and-forget: openExternalLink never throws and never rejects,
          // so there is nothing to await or handle here.
          openExternalLink(url);
        },
        icon: const Icon(Icons.open_in_new, size: 16),
        label: Text(label),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
          minimumSize: const Size(48, 48),
        ),
      ),
    );
  }
}

/// A grouped change section (Features, Bug Fixes, …) with its bullets.
class _ReleaseSection extends StatelessWidget {
  const _ReleaseSection({required this.section});

  final ChangelogSection section;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Spacing.xs, bottom: Spacing.xs),
          child: Text(
            section.heading,
            style: theme.textTheme.titleSmall,
          ),
        ),
        for (final entry in section.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: Spacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: theme.textTheme.bodyMedium),
                Expanded(child: _BulletText(raw: entry)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Renders one release-please bullet without a markdown package: `**scope:**`
/// renders bold, and `[text](url)` renders as a tappable link that opens in the
/// external browser.
///
/// Stateful because each link span needs a [TapGestureRecognizer], and those
/// must be disposed — a `TextSpan.recognizer` built inline in `build()` leaks
/// one recognizer per rebuild. They are rebuilt only when [raw] changes, so a
/// theme change or a parent rebuild cannot dispose a recognizer mid-gesture.
class _BulletText extends StatefulWidget {
  const _BulletText({required this.raw});

  /// The raw bullet text, markdown intact.
  final String raw;

  @override
  State<_BulletText> createState() => _BulletTextState();
}

class _BulletTextState extends State<_BulletText> {
  late List<ChangelogInline> _parts;

  /// Recognizers by index into [_parts]. Only launchable links get one.
  final Map<int, TapGestureRecognizer> _recognizers = {};

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(covariant _BulletText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.raw != widget.raw) _parse();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  /// Splits the bullet and wires a recognizer to each launchable link.
  ///
  /// Defensive per CLAUDE.md: a link whose target does not parse to an
  /// http(s) URL gets no recognizer and renders as plain text, so nothing on
  /// screen looks tappable while being inert.
  void _parse() {
    _disposeRecognizers();
    _parts = parseInlineMarkdown(widget.raw);
    for (var i = 0; i < _parts.length; i++) {
      final part = _parts[i];
      if (!part.isLink) continue;
      final uri = tryParseLaunchableLink(part.url!);
      if (uri == null) continue;
      _recognizers[i] = TapGestureRecognizer()
        ..onTap = () {
          // Fire-and-forget: openExternalLink never throws and never rejects,
          // so there is nothing to await or handle here.
          openExternalLink(uri);
        };
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bodyStyle =
        theme.textTheme.bodyLarge?.copyWith(fontSize: 15, height: 1.45);

    // Underline as well as tint: colour alone is not an accessible affordance,
    // and these links sit inline in body text.
    final linkStyle = TextStyle(
      color: theme.colorScheme.primary,
      decoration: TextDecoration.underline,
      decorationColor: theme.colorScheme.primary,
    );

    final spans = <InlineSpan>[];
    for (var i = 0; i < _parts.length; i++) {
      final part = _parts[i];
      final recognizer = _recognizers[i];
      spans.add(
        TextSpan(
          // TextSpan already derives the hover cursor from `recognizer`
          // (SystemMouseCursors.click when set), so it is not passed here.
          text: part.text,
          recognizer: recognizer,
          style: part.isBold
              ? const TextStyle(fontWeight: FontWeight.bold)
              : (recognizer == null ? null : linkStyle),
        ),
      );
    }

    return Text.rich(TextSpan(children: spans), style: bodyStyle);
  }
}
