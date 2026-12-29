import 'package:flutter/material.dart';

import 'setup_style.dart';

/// Where a step stands in the flow.
typedef SetupPlace = ({int number, int total});

/// What every step after the first has around it: the way back, how far it
/// is, the question, and the button at the bottom.
///
/// The body keeps its state when the window turns or the keyboard comes up.
class SetupFrame extends StatefulWidget {
  const SetupFrame({
    super.key,
    required this.style,
    required this.place,
    required this.onBack,
    required this.title,
    required this.lead,
    required this.body,
    this.art,
    this.footer,
  });

  final SetupStyle style;
  final SetupPlace place;
  final VoidCallback onBack;
  final String title;
  final String lead;

  /// A picture above the body, where there is room for it.
  final Widget? art;

  /// Runs from edge to edge; brings its own margins.
  final Widget body;
  final Widget? footer;

  @override
  State<SetupFrame> createState() => _SetupFrameState();
}

class _SetupFrameState extends State<SetupFrame> {
  final _body = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    // Of the whole window, so the keyboard does not change the arrangement.
    final window = MediaQuery.sizeOf(context);
    final beside = window.width >= 640 && window.height < 560;
    final body = KeyedSubtree(key: _body, child: widget.body);
    final heading = _Heading(
      style: style,
      title: widget.title,
      lead: widget.lead,
    );

    return Scaffold(
      backgroundColor: style.ground,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: beside ? 1000 : 520),
            child: Column(
              children: [
                _Header(
                  style: style,
                  place: widget.place,
                  onBack: widget.onBack,
                ),
                Expanded(
                  child: beside
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 4,
                              child: SingleChildScrollView(
                                primary: false,
                                child: Column(children: [
                                  heading,
                                  if (window.height >= 360) ?widget.art,
                                ]),
                              ),
                            ),
                            Expanded(
                              flex: 5,
                              child: _Column(
                                style: style,
                                pinFrom: 300,
                                footer: widget.footer,
                                children: [const SizedBox(height: 14), body],
                              ),
                            ),
                          ],
                        )
                      : _Column(
                          style: style,
                          pinFrom: 440,
                          footer: widget.footer,
                          children: [
                            heading,
                            if (window.height -
                                    MediaQuery.viewInsetsOf(context).bottom >=
                                700)
                              ?widget.art,
                            body,
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Scrolls [children]. The footer stays in sight where there is room, and
/// goes along with them where there is not.
class _Column extends StatelessWidget {
  const _Column({
    required this.style,
    required this.pinFrom,
    required this.children,
    required this.footer,
  });

  final SetupStyle style;

  /// Height from which the footer stays in sight, at normal text size.
  final double pinFrom;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final scale =
        (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 2.0);
    return LayoutBuilder(builder: (context, box) {
      final pinned = box.maxHeight >= pinFrom * scale;
      final bottom = Padding(
        padding: const EdgeInsets.fromLTRB(
            SetupStyle.gutter, 12, SetupStyle.gutter, 20),
        child: footer ?? const SizedBox(width: double.infinity),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
                if (!pinned)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: bottom,
                    ),
                  ),
              ],
            ),
          ),
          if (pinned) bottom,
        ],
      );
    });
  }
}

class _Heading extends StatelessWidget {
  const _Heading({
    required this.style,
    required this.title,
    required this.lead,
  });

  final SetupStyle style;
  final String title;
  final String lead;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
            SetupStyle.gutter, 14, SetupStyle.gutter, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: style.title),
            ),
            const SizedBox(height: 8),
            Text(lead, style: style.body(17, color: style.soft, height: 1.45)),
          ],
        ),
      );
}

class SetupBackButton extends StatelessWidget {
  const SetupBackButton({
    super.key,
    required this.color,
    required this.onPressed,
  });

  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onPressed,
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        color: color,
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 24),
      );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.style,
    required this.place,
    required this.onBack,
  });

  final SetupStyle style;
  final SetupPlace place;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final toy = style.isToy;
    // The first step has no header, so its dot is left out.
    final dots = [
      for (var i = 2; i <= place.total; i++)
        i <= place.number ? style.dot : style.dotOff,
    ];
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.only(left: 6, right: SetupStyle.gutter),
        child: Row(
          children: [
            SetupBackButton(color: style.ink, onPressed: onBack),
            const SizedBox(width: 10),
            Expanded(
              child: ExcludeSemantics(
                child: Row(
                  spacing: toy ? 8 : 4,
                  children: [
                    for (final color in dots)
                      if (toy)
                        Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        )
                      else
                        Expanded(
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${place.number} of ${place.total}',
              semanticsLabel: 'Step ${place.number} of ${place.total}',
              style: style.body(15).copyWith(
                    fontWeight: toy ? FontWeight.w700 : FontWeight.w500,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
