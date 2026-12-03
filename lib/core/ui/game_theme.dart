import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared colour palette for the game look (night sky + candy accents).
class GameColors {
  GameColors._();

  static const bgTop = Color(0xFF3A1C9C);
  static const bgMid = Color(0xFF2A1474);
  static const bgBottom = Color(0xFF150B3D);

  static const panel = Color(0xFF2C1A78);
  static const panelLight = Color(0xFF4630B0);
  static const panelDark = Color(0xFF1C1052);
  static const panelBorder = Color(0x2EFFFFFF);

  static const ink = Color(0xFF1E1240);
  static const text = Colors.white;
  static const textSoft = Color(0xD9FFFFFF);
  static const textMuted = Color(0x99FFFFFF);

  static const pink = Color(0xFFFF4FA3);
  static const orange = Color(0xFFFF9F1C);
  static const yellow = Color(0xFFFFD23F);
  static const gold = Color(0xFFFFB800);
  static const mint = Color(0xFF2EE6A6);
  static const green = Color(0xFF3DDC5F);
  static const cyan = Color(0xFF22D3EE);
  static const sky = Color(0xFF38BDF8);
  static const blue = Color(0xFF4F7BFF);
  static const purple = Color(0xFF9B6BFF);
  static const red = Color(0xFFFF4D5E);

  /// Darker shade used for the "3D" bottom edge of buttons and tiles.
  static Color edgeOf(Color color, [double amount = 0.28]) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness - amount).clamp(0.0, 1.0))
        .withSaturation((hsl.saturation * 0.95).clamp(0.0, 1.0))
        .toColor();
  }

  /// Lighter shade used for highlights.
  static Color lightOf(Color color, [double amount = 0.14]) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
  }

  /// Colour for each zone of ten campaign levels.
  static const zoneColors = [
    Color(0xFF3DDC5F),
    Color(0xFF22D3EE),
    Color(0xFFFF9F1C),
    Color(0xFF38BDF8),
    Color(0xFF9B6BFF),
    Color(0xFF2EE6A6),
    Color(0xFFFF4FA3),
    Color(0xFF7C8CFF),
    Color(0xFFFF6B3D),
    Color(0xFFFFD23F),
  ];

  static Color zoneColor(int level) =>
      zoneColors[((level - 1) ~/ 10).clamp(0, zoneColors.length - 1)];
}

class GameFonts {
  GameFonts._();

  static const display = 'Baloo2';
  static const body = 'Nunito';
}

/// Text styles used across the game screens.
class GameText {
  GameText._();

  static TextStyle display(double size, {Color color = Colors.white}) =>
      TextStyle(
        fontFamily: GameFonts.display,
        fontWeight: FontWeight.w800,
        fontSize: size,
        height: 1.05,
        color: color,
      );

  static TextStyle title(double size, {Color color = Colors.white}) => TextStyle(
        fontFamily: GameFonts.body,
        fontWeight: FontWeight.w900,
        fontSize: size,
        color: color,
      );

  static TextStyle label(double size, {Color color = Colors.white}) => TextStyle(
        fontFamily: GameFonts.body,
        fontWeight: FontWeight.w800,
        fontSize: size,
        color: color,
      );

  static TextStyle body(double size, {Color color = GameColors.textSoft}) =>
      TextStyle(
        fontFamily: GameFonts.body,
        fontWeight: FontWeight.w700,
        fontSize: size,
        color: color,
      );
}

const gameOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: GameColors.bgBottom,
  systemNavigationBarIconBrightness: Brightness.light,
);

ThemeData buildGameTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: GameColors.purple,
    brightness: Brightness.dark,
  ).copyWith(
    primary: GameColors.yellow,
    onPrimary: GameColors.ink,
    primaryContainer: GameColors.panelLight,
    onPrimaryContainer: Colors.white,
    secondary: GameColors.pink,
    onSecondary: Colors.white,
    secondaryContainer: const Color(0xFF5A2A8A),
    onSecondaryContainer: Colors.white,
    tertiary: GameColors.cyan,
    onTertiary: GameColors.ink,
    surface: GameColors.panel,
    onSurface: Colors.white,
    surfaceContainerLowest: GameColors.panelDark,
    surfaceContainerLow: const Color(0xFF26166C),
    surfaceContainer: GameColors.panel,
    surfaceContainerHigh: const Color(0xFF3A2696),
    surfaceContainerHighest: const Color(0xFF4630B0),
    outline: const Color(0x66FFFFFF),
    outlineVariant: const Color(0x33FFFFFF),
    error: GameColors.red,
    onError: Colors.white,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: GameFonts.body,
  );

  final textTheme = base.textTheme.apply(
    bodyColor: Colors.white,
    displayColor: Colors.white,
    fontFamily: GameFonts.body,
  );

  return base.copyWith(
    scaffoldBackgroundColor: GameColors.bgBottom,
    textTheme: textTheme.copyWith(
      headlineLarge: GameText.display(32),
      headlineMedium: GameText.display(28),
      headlineSmall: GameText.display(24),
      titleLarge: GameText.title(20),
      titleMedium: GameText.label(16),
      titleSmall: GameText.label(14),
      bodyLarge: GameText.body(16, color: Colors.white),
      bodyMedium: GameText.body(14, color: GameColors.textSoft),
      bodySmall: GameText.body(12, color: GameColors.textMuted),
      labelLarge: GameText.label(15),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: true,
      systemOverlayStyle: gameOverlayStyle,
      titleTextStyle: GameText.display(24),
    ),
    cardTheme: CardThemeData(
      color: GameColors.panel,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: GameColors.panelBorder),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: GameColors.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: const BorderSide(color: GameColors.panelBorder, width: 1.5),
      ),
      titleTextStyle: GameText.display(24),
      contentTextStyle: GameText.body(15),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: GameColors.panel,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: Color(0x66FFFFFF),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: GameColors.panelLight,
      contentTextStyle: GameText.label(14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: GameColors.yellow,
        foregroundColor: GameColors.ink,
        disabledBackgroundColor: const Color(0x33FFFFFF),
        disabledForegroundColor: const Color(0x80FFFFFF),
        textStyle: GameText.label(16),
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Color(0x66FFFFFF), width: 1.5),
        textStyle: GameText.label(15),
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: GameColors.yellow,
        textStyle: GameText.label(15),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0x1FFFFFFF),
      labelStyle: GameText.body(15, color: GameColors.textMuted),
      hintStyle: GameText.body(15, color: GameColors.textMuted),
      prefixIconColor: GameColors.textSoft,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Color(0x26FFFFFF)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: GameColors.yellow, width: 2),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: GameColors.yellow,
      textColor: Colors.white,
      titleTextStyle: GameText.label(16),
      subtitleTextStyle: GameText.body(13, color: GameColors.textMuted),
    ),
    dividerTheme: const DividerThemeData(color: Color(0x1FFFFFFF)),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? GameColors.ink
            : Colors.white,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? GameColors.mint
            : const Color(0x33FFFFFF),
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? GameColors.yellow
            : GameColors.textMuted,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? GameColors.yellow
            : Colors.transparent,
      ),
      checkColor: WidgetStateProperty.all(GameColors.ink),
      side: const BorderSide(color: GameColors.textMuted, width: 2),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: GameColors.yellow,
      linearTrackColor: Color(0x26FFFFFF),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: GameColors.panelLight,
      surfaceTintColor: Colors.transparent,
      textStyle: GameText.label(15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: GameColors.ink,
      unselectedLabelColor: GameColors.textSoft,
      labelStyle: GameText.label(14),
      unselectedLabelStyle: GameText.label(14),
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      indicator: BoxDecoration(
        color: GameColors.yellow,
        borderRadius: BorderRadius.circular(14),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: ZoomPageTransitionsBuilder(),
      },
    ),
  );
}
