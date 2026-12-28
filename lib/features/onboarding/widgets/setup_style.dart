import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/look/app_look.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/toy_theme.dart';

/// Colours and measures of the setup in one of the two looks, taken from the
/// theme so that day, night and OLED all work.
@immutable
class SetupStyle {
  const SetupStyle._({
    required this.isToy,
    required this.ground,
    required this.ink,
    required this.soft,
    required this.link,
    required this.error,
    required this.line,
    required this.field,
    required this.fieldInk,
    required this.fieldHint,
    required this.fieldBorder,
    required this.cta,
    required this.ctaEdge,
    required this.ctaInk,
    required this.dot,
    required this.dotOff,
    required this.panel,
    required this.panelEdge,
  });

  factory SetupStyle.of(BuildContext context, AppLook look) {
    final scheme = Theme.of(context).colorScheme;
    if (look == AppLook.toy) {
      final toy = context.toy;
      return SetupStyle._(
        isToy: true,
        ground: toy.ground,
        ink: toy.ink,
        soft: toy.soft,
        link: scheme.primary,
        error: scheme.error,
        line: scheme.outline,
        field: ToyColors.cream,
        fieldInk: ToyColors.black,
        fieldHint: const Color(0xFF6B5D54),
        fieldBorder: null,
        cta: ToyColors.yellow,
        ctaEdge: ToyColors.yellowEdge,
        ctaInk: ToyColors.black,
        dot: scheme.primary,
        dotOff: toy.key,
        panel: toy.panel,
        panelEdge: toy.panelEdge,
      );
    }
    return SetupStyle._(
      isToy: false,
      ground: Theme.of(context).scaffoldBackgroundColor,
      ink: scheme.onSurface,
      soft: scheme.onSurfaceVariant,
      link: scheme.primary,
      error: scheme.error,
      line: scheme.outlineVariant,
      field: scheme.surfaceContainerHigh,
      fieldInk: scheme.onSurface,
      fieldHint: scheme.onSurfaceVariant,
      fieldBorder: scheme.outline,
      cta: scheme.primary,
      ctaEdge: null,
      ctaInk: scheme.onPrimary,
      dot: scheme.primary,
      dotOff: scheme.outlineVariant,
      panel: Colors.transparent,
      panelEdge: null,
    );
  }

  /// The look the person chose, followed live.
  static SetupStyle watch(BuildContext context, WidgetRef ref) => SetupStyle.of(
      context, ref.watch(settingsProvider.select((s) => s.look)));

  final bool isToy;
  final Color ground, ink, soft, link, error;

  /// Hairlines between rows, and the frame of a quiet key.
  final Color line;
  final Color field, fieldInk, fieldHint;
  final Color? fieldBorder;
  final Color cta, ctaInk;

  /// The edge a moulded key stands on; none in the Plain look.
  final Color? ctaEdge;
  final Color dot, dotOff;
  final Color panel;
  final Color? panelEdge;

  static const gutter = 20.0;

  /// Rows are wider than text: moulded blocks stand out by 8, plain rows run
  /// from edge to edge.
  double get rowInset => isToy ? 12 : 0;
  double get rowGap => isToy ? 10 : 0;
  double get blockRadius => isToy ? 20 : 10;
  double get keyRadius => isToy ? 16 : 10;

  TextStyle get title => TextStyle(
        fontFamily: isToy ? ToyTheme.family : AppTypography.display,
        fontSize: 28,
        height: 1.12,
        letterSpacing: 0,
        fontWeight: isToy ? FontWeight.w900 : FontWeight.w600,
        color: ink,
      );

  TextStyle body(double size, {Color? color, double height = 1.4}) =>
      _text(size, FontWeight.w700, FontWeight.w400, color, height);

  TextStyle label(double size, {Color? color, double height = 1.2}) =>
      _text(size, FontWeight.w800, FontWeight.w600, color, height);

  TextStyle _text(double size, FontWeight toy, FontWeight plain, Color? color,
          double height) =>
      TextStyle(
        fontFamily: isToy ? ToyTheme.family : AppTypography.ui,
        fontSize: size,
        height: height,
        letterSpacing: 0,
        fontWeight: isToy ? toy : plain,
        color: color ?? ink,
      );
}

/// Large text on a narrow phone: things that stand side by side go below
/// each other.
bool setupStacks(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) / 16 > 1.35 &&
    MediaQuery.sizeOf(context).width < 520;
