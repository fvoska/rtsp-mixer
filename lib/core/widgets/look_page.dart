import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/toy_plate.dart';
import '../theme/toy_theme.dart';

/// The pages around the monitor (settings, help, logs and so on) in the look of
/// the theme: moulded panels in Playful, rows on hairlines in Plain.
extension LookOfTheme on BuildContext {
  bool get isToy => Theme.of(this).extension<ToyColors>() != null;

  /// The ground of a page. Plain pages lie on paper, like the sessions.
  Color get pageGround {
    final theme = Theme.of(this);
    if (isToy) return theme.scaffoldBackgroundColor;
    return theme.brightness == Brightness.dark
        ? theme.colorScheme.surfaceContainerLowest
        : theme.colorScheme.surface;
  }
}

/// Between the edge of the screen and the words of a page.
const _gutter = 20.0;

/// Between the edge of the screen and a toy panel.
const _panelInset = 12.0;

/// A page with its title and, when there is a way back, a back key.
class LookPage extends StatelessWidget {
  /// Scrolls [children], in one column of a readable width.
  const LookPage({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
    this.maxWidth = 640,
  }) : body = null;

  /// [body] fills the page below the title and scrolls by itself.
  const LookPage.filled({
    super.key,
    required this.title,
    required Widget this.body,
    this.actions = const [],
    this.maxWidth = double.infinity,
  }) : children = const [];

  final String title;
  final List<Widget> actions;
  final List<Widget> children;
  final Widget? body;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final page = body ??
        SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: brightness,
        statusBarIconBrightness: brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: context.pageGround,
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(builder: (context, box) {
            // Padding rather than a centred box: the whole width scrolls.
            final side = math.max(0.0, (box.maxWidth - maxWidth) / 2);
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(title: title, actions: actions),
                  Expanded(child: page),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.actions});

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final back = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final toy = context.isToy;
    // Pages behind a back key have longer names than tabs.
    final style = toy
        ? theme.textTheme.headlineMedium?.copyWith(
            fontSize: back ? 24 : 34, height: 1.1, fontWeight: FontWeight.w900)
        : theme.textTheme.headlineSmall;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          back ? (toy ? _panelInset : 8) : _gutter, 10, _panelInset, 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            if (back) ...[
              LookIconKey(
                icon: Icons.arrow_back_rounded,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => Navigator.maybePop(context),
              ),
              SizedBox(width: toy ? 14 : 8),
            ],
            Expanded(
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.4,
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}

/// A small square key with a picture on it.
class LookIconKey extends StatelessWidget {
  const LookIconKey({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        icon: Icon(icon),
        tooltip: tooltip,
        onPressed: onPressed,
        style: lookIconKeyStyle(context),
      );
}

/// Null in Plain, where an icon needs no key around it.
ButtonStyle? lookIconKeyStyle(BuildContext context) {
  if (!context.isToy) return null;
  final toy = context.toy;
  return toyKeyStyle(
    face: toy.key,
    edge: toy.keyEdge,
    ink: toy.keyInk,
    lip: 4,
    radius: 14,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
  );
}

/// For buttons that take something away for good.
ButtonStyle lookDangerStyle(BuildContext context) {
  if (context.isToy) {
    return toyKeyStyle(
      face: ToyColors.tomato,
      edge: const Color(0xFF7D2418),
      ink: ToyColors.cream,
      lip: 5,
      radius: 16,
      minimumSize: const Size(64, 50),
    );
  }
  final scheme = Theme.of(context).colorScheme;
  return FilledButton.styleFrom(
    backgroundColor: scheme.error,
    foregroundColor: scheme.onError,
  );
}

/// Words that lie on the page itself.
class LookText extends StatelessWidget {
  const LookText(this.text, {super.key, this.bottom = 16});

  final String text;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(_gutter, 0, _gutter, bottom),
        child: Text(text, style: lookSoft(context)),
      );
}

/// Running text in the quieter ink.
TextStyle? lookSoft(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.bodyMedium?.copyWith(
    fontSize: 15,
    height: 1.4,
    color: context.isToy
        ? context.toy.soft
        : theme.colorScheme.onSurfaceVariant,
  );
}

/// Rows that belong together, under an optional [title] and over a [note].
class LookGroup extends StatelessWidget {
  const LookGroup({
    super.key,
    this.title,
    this.trailing,
    this.note,
    required this.children,
  });

  final String? title;

  /// At the other end of the title.
  final Widget? trailing;
  final String? note;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final toy = context.isToy;
    final line = Divider(
      height: 1,
      thickness: 1,
      color: theme.colorScheme.outlineVariant,
      indent: toy ? 16 : 0,
      endIndent: toy ? 16 : 0,
    );
    final rows = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, child) in children.indexed) ...[
          if (i > 0) line,
          child,
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?)
            Padding(
              padding: const EdgeInsets.fromLTRB(_gutter, 4, _gutter, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: toy
                            ? theme.textTheme.titleMedium?.copyWith(
                                fontSize: 18,
                                height: 1.25,
                                fontWeight: FontWeight.w900)
                            : theme.textTheme.titleSmall?.copyWith(
                                fontSize: 15,
                                color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          if (toy)
            LookPanel(child: rows)
          else
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.symmetric(
                  horizontal:
                      BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              // Row ink needs a Material of its own above the line.
              child: Material(type: MaterialType.transparency, child: rows),
            ),
          if (note case final note?)
            Padding(
              padding: const EdgeInsets.fromLTRB(_gutter, 8, _gutter, 0),
              child: Text(note,
                  style: lookSoft(context)?.copyWith(fontSize: 14)),
            ),
        ],
      ),
    );
  }
}

/// A moulded panel standing on its edge. Playful only.
class LookPanel extends StatelessWidget {
  const LookPanel({super.key, required this.child, this.face, this.edge});

  final Widget child;
  final Color? face;
  final Color? edge;

  static const _radius = 22.0;
  static const _lip = 6.0;

  @override
  Widget build(BuildContext context) {
    final toy = context.toy;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _panelInset),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: edge ?? toy.panelEdge,
          borderRadius: BorderRadius.circular(_radius),
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: _lip),
          child: Material(
            color: face ?? toy.panel,
            borderRadius: BorderRadius.circular(_radius),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A row that leads to another page.
class LookLink extends StatelessWidget {
  const LookLink({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing = Icons.chevron_right_rounded,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final IconData? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle!),
        trailing: trailing == null ? null : Icon(trailing),
        onTap: onTap,
      );
}

/// A row that only tells something.
class LookLine extends StatelessWidget {
  const LookLine(this.text, {super.key, this.icon}) : busy = false;

  /// Something is going on, and [text] says what.
  const LookLine.busy(this.text, {super.key})
      : icon = null,
        busy = true;

  final String text;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: busy
            // As much room as an icon takes.
            ? const SizedBox.square(
                dimension: 24, child: Center(child: LookSpinner()))
            : icon == null
                ? null
                : Icon(icon),
        title: Text(text, style: ListTileTheme.of(context).subtitleTextStyle),
      );
}

/// A small spinner to stand in a line of text or on a key. It takes the
/// colour of the words beside it.
class LookSpinner extends StatelessWidget {
  const LookSpinner({super.key});

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: IconTheme.of(context).color,
        ),
      );
}

/// The black display of the desk; in Plain a band that lifts off the page.
/// Everything inside is written in its ink.
class LookDisplay extends StatelessWidget {
  const LookDisplay({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final EdgeInsets padding;

  /// What the display writes large.
  static Color strong(BuildContext context) => context.isToy
      ? context.toy.displayInk
      : Theme.of(context).colorScheme.onSurface;

  static Color soft(BuildContext context) => context.isToy
      ? context.toy.displaySoft
      : Theme.of(context).colorScheme.onSurfaceVariant;

  static Color ground(BuildContext context) {
    if (context.isToy) return context.toy.display;
    final scheme = Theme.of(context).colorScheme;
    return scheme.brightness == Brightness.dark
        ? scheme.surface
        : scheme.surfaceContainerLowest;
  }

  @override
  Widget build(BuildContext context) {
    final toy = context.isToy;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          toy ? _panelInset : 0, 0, toy ? _panelInset : 0, 20),
      child: Material(
        color: ground(context),
        borderRadius: BorderRadius.circular(toy ? 20 : 0),
        child: Padding(
          padding: toy
              ? padding
              : padding.copyWith(left: _gutter, right: _gutter),
          child: child,
        ),
      ),
    );
  }
}

/// Something went wrong and wants a look: the yellow display, or a coloured
/// band in Plain.
class LookNotice extends StatelessWidget {
  const LookNotice(this.message, {super.key, this.onClose});

  final String message;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final toy = context.isToy;
    final ink = toy ? ToyColors.black : theme.colorScheme.onErrorContainer;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            toy ? _panelInset : _gutter, 0, toy ? _panelInset : _gutter, 20),
        child: Material(
          color: toy ? ToyColors.yellow : theme.colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(toy ? 18 : 10),
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 12, onClose == null ? 16 : 4, 12),
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, color: ink),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontSize: 16, height: 1.35, color: ink),
                  ),
                ),
                if (onClose != null)
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    color: ink,
                    tooltip: 'Close',
                    onPressed: onClose,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Holds a wide button, or anything else that keeps the page's margins.
class LookInset extends StatelessWidget {
  const LookInset({super.key, required this.child, this.bottom = 20});

  final Widget child;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(context.isToy ? _panelInset : _gutter, 0,
            context.isToy ? _panelInset : _gutter, bottom),
        child: child,
      );
}
