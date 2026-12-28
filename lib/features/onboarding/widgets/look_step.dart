import 'package:flutter/material.dart';

import '../../../core/look/app_look.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/toy_theme.dart';
import 'look_art.dart';
import 'setup_frame.dart' show SetupBackButton;

/// Step 1: which of the two looks. Drawn in the same colours whatever the
/// theme, because nothing is chosen yet.
class LookStep extends StatelessWidget {
  const LookStep({
    super.key,
    required this.onPick,
    this.onBack,
    this.updated = false,
  });

  final ValueChanged<AppLook> onPick;

  /// Null where there is nothing to go back to.
  final VoidCallback? onBack;

  /// For someone whose rooms are set up already.
  final bool updated;

  static const _ground = Color(0xFF10181A);
  static const _ink = Color(0xFFE8F0EF);
  static const _soft = Color(0xFFC6D3D2);

  static TextStyle _plain(double size, FontWeight weight, Color color,
          [double height = 1.35]) =>
      TextStyle(
        fontFamily: AppTypography.ui,
        fontSize: size,
        fontWeight: weight,
        height: height,
        letterSpacing: 0,
        color: color,
      );

  static TextStyle _toy(double size, FontWeight weight) => TextStyle(
        fontFamily: ToyTheme.family,
        fontSize: size,
        fontWeight: weight,
        height: 1.2,
        letterSpacing: 0,
        color: ToyColors.black,
      );

  @override
  Widget build(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    final beside = window.width >= 600 && window.width > window.height;
    final cards = [
      Expanded(
        child: _LookCard(
          look: AppLook.toy,
          onPick: onPick,
          paper: ToyColors.cream,
          art: const CustomPaint(painter: FadersPainter()),
          title: 'Playful',
          titleStyle: _toy(24, FontWeight.w900),
          text: 'A toy mixing desk, with movement',
          textStyle: _toy(15, FontWeight.w700),
        ),
      ),
      const SizedBox.square(dimension: 12),
      Expanded(
        child: _LookCard(
          look: AppLook.plain,
          onPick: onPick,
          paper: const Color(0xFF0B1618),
          border: const Color(0xFF3A5254),
          art: const Padding(
            padding: EdgeInsets.fromLTRB(20, 26, 20, 6),
            child: CustomPaint(painter: ChartPainter()),
          ),
          title: 'Plain',
          titleStyle: _plain(23, FontWeight.w700, _ink, 1.2),
          text: 'Charts and faders, nothing moves by itself',
          textStyle: _plain(15, FontWeight.w400, _soft),
        ),
      ),
    ];
    return Scaffold(
        backgroundColor: _ground,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: beside ? 1000 : 520),
              child: CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (onBack case final back?)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: SetupBackButton(
                                color: _ink,
                                onPressed: back,
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    updated
                                        ? 'Roomtone has two new looks'
                                        : 'Hear every room from this phone',
                                    style: _plain(
                                            31, FontWeight.w600, _ink, 1.12)
                                        .copyWith(
                                            fontFamily: AppTypography.display),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  updated
                                      ? 'Pick one. Your rooms and settings '
                                          'stay as they are, and you can '
                                          'change it later in Settings.'
                                      : 'Pick a look to start. You can change '
                                          'it later in Settings.',
                                  style: _plain(
                                      17, FontWeight.w400, _soft, 1.45),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: beside
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: cards,
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: cards,
                                  ),
                          ),
                        ],
                      ),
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

class _LookCard extends StatelessWidget {
  const _LookCard({
    required this.look,
    required this.onPick,
    required this.paper,
    required this.art,
    required this.title,
    required this.titleStyle,
    required this.text,
    required this.textStyle,
    this.border,
  });

  final AppLook look;
  final ValueChanged<AppLook> onPick;
  final Color paper;
  final Color? border;
  final Widget art;
  final String title;
  final TextStyle titleStyle;
  final String text;
  final TextStyle textStyle;

  @override
  Widget build(BuildContext context) {
    final edge = border;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          color: paper,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
            side: edge == null ? BorderSide.none : BorderSide(color: edge),
          ),
          child: InkWell(
            onTap: () => onPick(look),
            focusColor: const Color(0x553FBFAD),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 96),
                    child: art,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(title, style: titleStyle),
                      Text(text, style: textStyle),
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
