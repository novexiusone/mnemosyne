import 'package:flutter/material.dart';

/// The Mnemosyne color tokens shared with the desktop app (docs/COLORS.md).
@immutable
final class MnemosyneColors extends ThemeExtension<MnemosyneColors> {
  const MnemosyneColors({
    required this.page,
    required this.background,
    required this.surface,
    required this.foreground,
    required this.muted,
    required this.border,
    required this.highlight,
    required this.track,
    required this.accent,
    required this.onAccent,
    required this.success,
    required this.successSoft,
    required this.danger,
    required this.dangerSoft,
    required this.warning,
    required this.heat,
  });

  static const light = MnemosyneColors(
    page: Color(0xFFE4E4E7),
    background: Color(0xFFF4F4F5),
    surface: Color(0xFFFAFAFA),
    foreground: Color(0xFF18181B),
    muted: Color(0xFF52525C),
    border: Color(0xFFD4D4D8),
    highlight: Color(0xFFFFFFFF),
    track: Color(0xFFDEDEE0),
    accent: Color(0xFF2063B0),
    onAccent: Color(0xFFFAFAFA),
    success: Color(0xFF005F5A),
    successSoft: Color(0xFFF0FDFA),
    danger: Color(0xFFC10007),
    dangerSoft: Color(0xFFFEF2F2),
    warning: Color(0xFF973C00),
    heat: [
      Color(0xFFDEDEE0),
      Color(0xFFBCD3F2),
      Color(0xFF74A7E8),
      Color(0xFF3A7BCB),
      Color(0xFF07519D),
    ],
  );

  static const dark = MnemosyneColors(
    page: Color(0xFF090909),
    background: Color(0xFF101010),
    surface: Color(0xFF1A1A1A),
    foreground: Color(0xFFF4F4F5),
    muted: Color(0xFF9F9FA9),
    border: Color(0xFF262626),
    highlight: Color(0xFF2E2E2E),
    track: Color(0xFF1F1F1F),
    accent: Color(0xFF81B4F6),
    onAccent: Color(0xFF091018),
    success: Color(0xFF00D5BE),
    successSoft: Color(0xFF022F2E),
    danger: Color(0xFFFF6467),
    dangerSoft: Color(0xFF460809),
    warning: Color(0xFFFFB900),
    heat: [
      Color(0xFF1C1C1C),
      Color(0xFF1D395B),
      Color(0xFF345F95),
      Color(0xFF5D8ECE),
      Color(0xFF92C1FD),
    ],
  );

  final Color page;
  final Color background;
  final Color surface;
  final Color foreground;
  final Color muted;
  final Color border;
  final Color highlight;
  final Color track;
  final Color accent;
  final Color onAccent;
  final Color success;
  final Color successSoft;
  final Color danger;
  final Color dangerSoft;
  final Color warning;

  /// Heatmap levels from no reviews (0) to many reviews (4).
  final List<Color> heat;

  static MnemosyneColors of(BuildContext context) =>
      Theme.of(context).extension<MnemosyneColors>()!;

  @override
  MnemosyneColors copyWith() => this;

  @override
  MnemosyneColors lerp(MnemosyneColors? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

const radiusSurface = 34.0;
const radiusControl = 18.0;

ThemeData buildTheme(Brightness brightness) {
  final colors = brightness == Brightness.dark
      ? MnemosyneColors.dark
      : MnemosyneColors.light;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: colors.accent,
        brightness: brightness,
      ).copyWith(
        primary: colors.accent,
        onPrimary: colors.onAccent,
        surface: colors.page,
        onSurface: colors.foreground,
        onSurfaceVariant: colors.muted,
        outline: colors.border,
        error: colors.danger,
      );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
  );
  return base.copyWith(
    scaffoldBackgroundColor: colors.page,
    extensions: [colors],
    textTheme: base.textTheme.apply(
      bodyColor: colors.foreground,
      displayColor: colors.foreground,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.background,
      indicatorColor: colors.accent.withValues(alpha: 0.14),
      surfaceTintColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? colors.accent
              : colors.muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? colors.accent
              : colors.muted,
        ),
      ),
    ),
  );
}
