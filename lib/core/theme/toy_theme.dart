import 'package:flutter/material.dart';

import 'status_colors.dart';

/// Colours of the toy mixing desk that a [ColorScheme] has no slot for.
/// Night, day and OLED each author their own; plastics live with the channel.
@immutable
class ToyColors extends ThemeExtension<ToyColors> {
  /// The table the desk stands on, and text on it.
  final Color ground;
  final Color ink;
  final Color soft;

  /// Moulded panels and keys, each with the darker edge they stand on.
  final Color panel;
  final Color panelEdge;
  final Color key;
  final Color keyEdge;
  final Color keyInk;

  /// The black display in the header.
  final Color display;
  final Color displayInk;
  final Color displaySoft;

  const ToyColors({
    required this.ground,
    required this.ink,
    required this.soft,
    required this.panel,
    required this.panelEdge,
    required this.key,
    required this.keyEdge,
    required this.keyInk,
    required this.display,
    required this.displayInk,
    required this.displaySoft,
  });

  /// The same in every mode.
  static const black = Color(0xFF1A1210);
  static const cream = Color(0xFFFFF4E0);
  static const creamEdge = Color(0xFFC9B791);
  static const yellow = Color(0xFFFFD25A);
  static const yellowEdge = Color(0xFFC99A1E);
  static const tomato = Color(0xFFBC3928);

  /// Masking tape: only ever "muted".
  static const tape = Color(0xFFF6E2A6);

  static const night = ToyColors(
    ground: Color(0xFF0C393D),
    ink: cream,
    soft: Color(0xFFC4DAD6),
    panel: Color(0xFF17565B),
    panelEdge: Color(0xFF0F4145),
    key: Color(0xFF1F6167),
    keyEdge: Color(0xFF123F44),
    keyInk: cream,
    display: black,
    displayInk: yellow,
    displaySoft: cream,
  );

  static const day = ToyColors(
    ground: Color(0xFF9FDAD2),
    ink: black,
    soft: Color(0xFF3B3430),
    panel: cream,
    panelEdge: creamEdge,
    key: cream,
    keyEdge: creamEdge,
    keyInk: black,
    display: black,
    displayInk: yellow,
    displaySoft: cream,
  );

  static const oled = ToyColors(
    ground: Color(0xFF000000),
    ink: cream,
    soft: Color(0xFFB9CBC8),
    panel: Color(0xFF0E1F21),
    panelEdge: Color(0xFF081415),
    key: Color(0xFF16292B),
    keyEdge: Color(0xFF0B1618),
    keyInk: cream,
    display: Color(0xFF14100E),
    displayInk: yellow,
    displaySoft: cream,
  );

  /// Never null, never throws: a widget under a foreign theme still draws.
  static ToyColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<ToyColors>() ??
        (theme.brightness == Brightness.dark ? night : day);
  }

  @override
  ToyColors copyWith() => this;

  @override
  ToyColors lerp(ThemeExtension<ToyColors>? other, double t) {
    if (other is! ToyColors) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return ToyColors(
      ground: mix(ground, other.ground),
      ink: mix(ink, other.ink),
      soft: mix(soft, other.soft),
      panel: mix(panel, other.panel),
      panelEdge: mix(panelEdge, other.panelEdge),
      key: mix(key, other.key),
      keyEdge: mix(keyEdge, other.keyEdge),
      keyInk: mix(keyInk, other.keyInk),
      display: mix(display, other.display),
      displayInk: mix(displayInk, other.displayInk),
      displaySoft: mix(displaySoft, other.displaySoft),
    );
  }
}

extension ToyColorsX on BuildContext {
  ToyColors get toy => ToyColors.of(this);
}

/// The Playful look as ordinary Material themes, so every screen without its
/// own toy widgets (settings, logs, help, dialogs) still belongs to it.
abstract final class ToyTheme {
  static const family = 'M PLUS Rounded 1c';

  static final day = _build(Brightness.light, ToyColors.day);
  static final night = _build(Brightness.dark, ToyColors.night);
  static final nightOled = _build(Brightness.dark, ToyColors.oled);

  static ThemeData darkFor({required bool oled}) => oled ? nightOled : night;

  static ColorScheme _scheme(Brightness brightness, ToyColors c) {
    final dark = brightness == Brightness.dark;
    Color step(double t) => Color.lerp(c.ground, c.panel, t)!;
    return ColorScheme(
      brightness: brightness,
      primary: dark ? ToyColors.yellow : const Color(0xFF8F2618),
      onPrimary: dark ? ToyColors.black : ToyColors.cream,
      primaryContainer: ToyColors.yellow,
      onPrimaryContainer: ToyColors.black,
      secondary: dark ? const Color(0xFF8CC4EA) : const Color(0xFF17506F),
      onSecondary: dark ? ToyColors.black : ToyColors.cream,
      secondaryContainer: dark ? c.key : const Color(0xFFE9DCBE),
      onSecondaryContainer: dark ? ToyColors.cream : ToyColors.black,
      tertiary: dark ? ToyColors.yellow : const Color(0xFF7A5200),
      onTertiary: dark ? ToyColors.black : ToyColors.cream,
      tertiaryContainer: ToyColors.yellow,
      onTertiaryContainer: ToyColors.black,
      error: dark ? const Color(0xFFFFB4A2) : const Color(0xFF8F2618),
      onError: dark ? ToyColors.black : ToyColors.cream,
      errorContainer: ToyColors.tomato,
      onErrorContainer: ToyColors.cream,
      surface: c.panel,
      onSurface: c.ink,
      surfaceContainerLowest: c.ground,
      surfaceContainerLow: step(0.35),
      surfaceContainer: step(0.6),
      surfaceContainerHigh: step(0.8),
      surfaceContainerHighest:
          dark ? c.panelEdge : const Color(0xFFE9DCBE),
      onSurfaceVariant: dark ? c.soft : const Color(0xFF5B4A42),
      outline: dark ? const Color(0xFF7FA5A8) : const Color(0xFF8A7A62),
      outlineVariant: dark
          ? Color.lerp(c.panel, ToyColors.cream, 0.14)!
          : const Color(0xFFD9CBA8),
      inverseSurface: dark ? ToyColors.cream : ToyColors.black,
      onInverseSurface: dark ? ToyColors.black : ToyColors.cream,
      inversePrimary: dark ? const Color(0xFF8F2618) : ToyColors.yellow,
      surfaceTint: Colors.transparent,
      shadow: Colors.black,
      scrim: Colors.black,
    );
  }

  static TextTheme _text(Brightness brightness, Color ink) {
    final base = (brightness == Brightness.dark
            ? Typography.material2021().white
            : Typography.material2021().black)
        .apply(fontFamily: family, bodyColor: ink, displayColor: ink);
    TextStyle? w(TextStyle? s, FontWeight weight) =>
        s?.copyWith(fontWeight: weight);
    const heavy = FontWeight.w900, strong = FontWeight.w800;
    const body = FontWeight.w700;
    return base.copyWith(
      displayLarge: w(base.displayLarge, heavy),
      displayMedium: w(base.displayMedium, heavy),
      displaySmall: w(base.displaySmall, heavy),
      headlineLarge: w(base.headlineLarge, heavy),
      headlineMedium: w(base.headlineMedium, heavy),
      headlineSmall: w(base.headlineSmall, heavy),
      titleLarge: w(base.titleLarge, heavy),
      titleMedium: w(base.titleMedium, strong),
      titleSmall: w(base.titleSmall, strong),
      bodyLarge: w(base.bodyLarge, body),
      bodyMedium: w(base.bodyMedium, body),
      bodySmall: w(base.bodySmall, body),
      labelLarge: w(base.labelLarge, strong),
      labelMedium: w(base.labelMedium, strong),
      labelSmall: w(base.labelSmall, strong),
    );
  }

  static StatusColors _status(Brightness brightness) =>
      brightness == Brightness.dark
          ? const StatusColors(
              live: Color(0xFF8FE0BE),
              connecting: Color(0xFF9CCDF0),
              reconnecting: ToyColors.yellow,
              offline: Color(0xFFFFB4A2),
              warning: ToyColors.yellow,
            )
          : const StatusColors(
              live: Color(0xFF1A5239),
              connecting: Color(0xFF17506F),
              reconnecting: Color(0xFF7A5200),
              offline: Color(0xFF8F2618),
              warning: Color(0xFF7A5200),
            );

  static ThemeData _build(Brightness brightness, ToyColors c) {
    final scheme = _scheme(brightness, c);
    final text = _text(brightness, c.ink);
    RoundedRectangleBorder round(double r) =>
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
    const buttonSize = Size(64, 48);
    return ThemeData(
      brightness: brightness,
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: c.ground,
      canvasColor: c.ground,
      dividerColor: scheme.outlineVariant,
      fontFamily: family,
      textTheme: text,
      extensions: <ThemeExtension<dynamic>>[_status(brightness), c],
      appBarTheme: AppBarTheme(
        backgroundColor: c.ground,
        foregroundColor: c.ink,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        space: 1,
        thickness: 1,
      ),
      cardTheme: CardThemeData(
        color: c.panel,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: round(24),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.panel,
        surfaceTintColor: Colors.transparent,
        shape: round(24),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.panel,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          shape: round(16),
          // Complete in itself, like Material's own default: when the look
          // changes the two are blended, and styles that inherit do not mix
          // with styles that do not.
          textStyle: const TextStyle(
            inherit: false,
            fontFamily: family,
            fontWeight: FontWeight.w800,
            fontSize: 16,
            height: 1.25,
            textBaseline: TextBaseline.alphabetic,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          shape: round(16),
          side: BorderSide(color: scheme.outline, width: 2),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: round(14)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: ToyColors.yellow,
          selectedForegroundColor: ToyColors.black,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? ToyColors.black
                : scheme.onSurfaceVariant),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? ToyColors.yellow
                : scheme.surfaceContainerHighest),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 8,
        activeTrackColor: ToyColors.yellow,
        inactiveTrackColor: ToyColors.black,
        thumbColor: ToyColors.cream,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: c.ground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: c.ink,
        indicatorShape: round(12),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? c.ground : c.ink)),
        labelTextStyle: WidgetStatePropertyAll(
          text.labelMedium?.copyWith(color: c.ink),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: c.ground,
        indicatorColor: c.ink,
        indicatorShape: round(14),
        selectedIconTheme: IconThemeData(color: c.ground),
        unselectedIconTheme: IconThemeData(color: c.ink),
        selectedLabelTextStyle: text.labelMedium?.copyWith(color: c.ink),
        unselectedLabelTextStyle: text.labelMedium?.copyWith(color: c.ink),
      ),
    );
  }
}
