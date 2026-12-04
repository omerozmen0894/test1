import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Colour tokens for the game: a deep space backdrop, glass surfaces and a
/// small set of luminous signal colours. Screens should use one accent at a
/// time (usually the current region's) and keep everything else neutral.
class GameColors {
  GameColors._();

  // Backdrop
  static const bgTop = Color(0xFF0D1428);
  static const bgMid = Color(0xFF080D1B);
  static const bgBottom = Color(0xFF04060E);

  // Surfaces
  static const panel = Color(0xFF0F1629);
  static const panelLight = Color(0xFF18213A);
  static const panelDark = Color(0xFF090E1C);
  static const panelBorder = Color(0x1CFFFFFF);
  static const line = Color(0x14FFFFFF);

  // Text
  static const ink = Color(0xFF050912);
  static const text = Color(0xFFF2F5FC);
  static const textSoft = Color(0xFFB3BCD2);
  static const textMuted = Color(0xFF6E7993);

  // Signal colours
  static const pink = Color(0xFFFF4D9D);
  static const orange = Color(0xFFFF8A3D);
  static const yellow = Color(0xFFFFC94D);
  static const gold = Color(0xFFFFB524);
  static const mint = Color(0xFF35F2B3);
  static const green = Color(0xFF4CE38A);
  static const cyan = Color(0xFF3BE3FF);
  static const sky = Color(0xFF4AA8FF);
  static const blue = Color(0xFF5B7CFF);
  static const purple = Color(0xFF9D7BFF);
  static const red = Color(0xFFFF4D6A);

  /// Brand accent used when no region applies.
  static const accent = cyan;
  static const accent2 = blue;

  /// Darker shade of [color].
  static Color edgeOf(Color color, [double amount = 0.28]) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness - amount).clamp(0.0, 1.0))
        .withSaturation((hsl.saturation * 0.95).clamp(0.0, 1.0))
        .toColor();
  }

  /// Lighter shade of [color].
  static Color lightOf(Color color, [double amount = 0.14]) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
  }

  /// Accent of each campaign region (ten levels each).
  static final zoneColors = [for (final r in GameRegion.all) r.accent];

  static Color zoneColor(int level) => GameRegion.forLevel(level).accent;
}

/// A campaign region: ten levels that share a name and a colour story.
class GameRegion {
  final int index;
  final String nameTr;
  final String nameEn;
  final String taglineTr;
  final String taglineEn;
  final Color accent;
  final Color accent2;

  const GameRegion(
    this.index,
    this.nameTr,
    this.nameEn,
    this.taglineTr,
    this.taglineEn,
    this.accent,
    this.accent2,
  );

  String name(bool tr) => tr ? nameTr : nameEn;
  String tagline(bool tr) => tr ? taglineTr : taglineEn;

  int get firstLevel => index * 10 + 1;
  int get lastLevel => index * 10 + 10;

  LinearGradient get gradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [accent, accent2],
      );

  static const all = [
    GameRegion(0, 'Başlangıç', 'Origin', 'İlk devreler uyanıyor',
        'The first circuits wake up', Color(0xFF3BE3FF), Color(0xFF5B7CFF)),
    GameRegion(1, 'Zümrüt Vadi', 'Emerald Vale', 'Yeşil ışığın izinde',
        'Follow the green light', Color(0xFF35F2B3), Color(0xFF1FB2D6)),
    GameRegion(2, 'Güneş Çekirdeği', 'Solar Core', 'Sıcak ve hızlı akış',
        'Hot, fast currents', Color(0xFFFFC94D), Color(0xFFFF8A3D)),
    GameRegion(3, 'Kor Hattı', 'Ember Line', 'Tuzaklar uyanık',
        'The traps are awake', Color(0xFFFF7A45), Color(0xFFFF3D6E)),
    GameRegion(4, 'Neon Bahçe', 'Neon Garden', 'Kapılar ve anahtarlar',
        'Gates and keys', Color(0xFFFF4D9D), Color(0xFFB45CFF)),
    GameRegion(5, 'Mor Sis', 'Violet Haze', 'Portallar arasında',
        'Between portals', Color(0xFFA47BFF), Color(0xFF5B6CFF)),
    GameRegion(6, 'Derin Akıntı', 'Deep Current', 'Tek yönlü yollar',
        'One-way roads', Color(0xFF2F8CFF), Color(0xFF23E0C8)),
    GameRegion(7, 'Buz Kristali', 'Frost Crystal', 'Sırayla topla',
        'Collect in order', Color(0xFFA8EEFF), Color(0xFFC7B8FF)),
    GameRegion(8, 'Kutup Işığı', 'Aurora', 'Gözcüler devriyede',
        'Sentinels on patrol', Color(0xFF5BFFB5), Color(0xFF7A7CFF)),
    GameRegion(9, 'Tekillik', 'Singularity', 'Her şey bir arada',
        'Everything at once', Color(0xFFFFE08A), Color(0xFFFF5CA8)),
  ];

  static GameRegion forLevel(int level) =>
      all[((level - 1) ~/ 10).clamp(0, all.length - 1)];
}

/// Upper-cases [text]; in Turkish, i/ı become İ/I instead of I/I.
String upperCase(String text, bool turkish) {
  if (!turkish) return text.toUpperCase();
  return text.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();
}

class GameFonts {
  GameFonts._();

  static const display = 'Sora';
  static const body = 'Sora';
}

/// Text styles used across the game screens.
class GameText {
  GameText._();

  static const _tabular = [FontFeature.tabularFigures()];

  /// Big headings and hero numbers.
  static TextStyle display(double size, {Color color = GameColors.text}) =>
      TextStyle(
        fontFamily: GameFonts.display,
        fontWeight: FontWeight.w800,
        fontSize: size,
        height: 1.08,
        letterSpacing: size >= 26 ? -0.04 * size / 2 : -0.2,
        color: color,
      );

  /// Card titles, values.
  static TextStyle title(double size, {Color color = GameColors.text}) =>
      TextStyle(
        fontFamily: GameFonts.body,
        fontWeight: FontWeight.w700,
        fontSize: size,
        height: 1.2,
        letterSpacing: -0.1,
        color: color,
      );

  /// Buttons, short labels.
  static TextStyle label(double size, {Color color = GameColors.text}) =>
      TextStyle(
        fontFamily: GameFonts.body,
        fontWeight: FontWeight.w600,
        fontSize: size,
        height: 1.2,
        letterSpacing: 0.1,
        color: color,
      );

  /// Running text.
  static TextStyle body(double size, {Color color = GameColors.textSoft}) =>
      TextStyle(
        fontFamily: GameFonts.body,
        fontWeight: FontWeight.w400,
        fontSize: size,
        height: 1.4,
        color: color,
      );

  /// Small upper-case captions with wide tracking.
  static TextStyle caps(double size, {Color color = GameColors.textMuted}) =>
      TextStyle(
        fontFamily: GameFonts.body,
        fontWeight: FontWeight.w700,
        fontSize: size,
        height: 1.2,
        letterSpacing: size * 0.16,
        color: color,
      );

  /// Numbers that change while you look at them (timers, counters).
  static TextStyle number(double size,
          {Color color = GameColors.text,
          FontWeight weight = FontWeight.w700}) =>
      TextStyle(
        fontFamily: GameFonts.display,
        fontWeight: weight,
        fontSize: size,
        height: 1.1,
        color: color,
        fontFeatures: _tabular,
      );
}

const gameOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: GameColors.bgBottom,
  systemNavigationBarIconBrightness: Brightness.light,
);

/// Fade with a slight lift: calmer than the default zoom.
class _FadeLiftTransitionsBuilder extends PageTransitionsBuilder {
  const _FadeLiftTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final enter = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final leave = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOut);
    return FadeTransition(
      opacity: Tween<double>(begin: 1, end: 0.0).animate(leave),
      child: FadeTransition(
        opacity: enter,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.025),
            end: Offset.zero,
          ).animate(enter),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.985, end: 1).animate(enter),
            child: child,
          ),
        ),
      ),
    );
  }
}

ThemeData buildGameTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: GameColors.accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: GameColors.accent,
    onPrimary: GameColors.ink,
    primaryContainer: GameColors.panelLight,
    onPrimaryContainer: GameColors.text,
    secondary: GameColors.purple,
    onSecondary: GameColors.ink,
    secondaryContainer: const Color(0xFF231E45),
    onSecondaryContainer: GameColors.text,
    tertiary: GameColors.mint,
    onTertiary: GameColors.ink,
    surface: GameColors.panel,
    onSurface: GameColors.text,
    onSurfaceVariant: GameColors.textSoft,
    surfaceContainerLowest: GameColors.bgBottom,
    surfaceContainerLow: GameColors.panelDark,
    surfaceContainer: GameColors.panel,
    surfaceContainerHigh: GameColors.panelLight,
    surfaceContainerHighest: const Color(0xFF1F2A47),
    outline: const Color(0x40FFFFFF),
    outlineVariant: GameColors.line,
    error: GameColors.red,
    onError: GameColors.ink,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: GameFonts.body,
  );

  final textTheme = base.textTheme.apply(
    bodyColor: GameColors.text,
    displayColor: GameColors.text,
    fontFamily: GameFonts.body,
  );

  final radius14 = BorderRadius.circular(14);

  return base.copyWith(
    scaffoldBackgroundColor: GameColors.bgBottom,
    textTheme: textTheme.copyWith(
      headlineLarge: GameText.display(30),
      headlineMedium: GameText.display(26),
      headlineSmall: GameText.display(22),
      titleLarge: GameText.title(19),
      titleMedium: GameText.label(16),
      titleSmall: GameText.label(14),
      bodyLarge: GameText.body(16, color: GameColors.text),
      bodyMedium: GameText.body(14),
      bodySmall: GameText.body(12, color: GameColors.textMuted),
      labelLarge: GameText.label(15),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: GameColors.text,
      elevation: 0,
      centerTitle: true,
      systemOverlayStyle: gameOverlayStyle,
      titleTextStyle: GameText.caps(15, color: GameColors.text),
    ),
    cardTheme: CardThemeData(
      color: GameColors.panel,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: GameColors.panelBorder),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: const Color(0xFF0E1527),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: GameColors.panelBorder),
      ),
      titleTextStyle: GameText.title(20),
      contentTextStyle: GameText.body(15),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Color(0xFF0E1527),
      surfaceTintColor: Colors.transparent,
      dragHandleColor: Color(0x40FFFFFF),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF1A2440),
      contentTextStyle: GameText.label(14),
      shape: RoundedRectangleBorder(
        borderRadius: radius14,
        side: const BorderSide(color: GameColors.panelBorder),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: GameColors.accent,
        foregroundColor: GameColors.ink,
        disabledBackgroundColor: const Color(0x14FFFFFF),
        disabledForegroundColor: GameColors.textMuted,
        textStyle: GameText.label(16),
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: radius14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: GameColors.text,
        side: const BorderSide(color: Color(0x33FFFFFF)),
        textStyle: GameText.label(15),
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: radius14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: GameColors.accent,
        textStyle: GameText.label(15),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0x0DFFFFFF),
      labelStyle: GameText.body(15, color: GameColors.textMuted),
      hintStyle: GameText.body(15, color: GameColors.textMuted),
      prefixIconColor: GameColors.textSoft,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: radius14,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius14,
        borderSide: const BorderSide(color: GameColors.panelBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius14,
        borderSide: const BorderSide(color: GameColors.accent, width: 1.5),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: GameColors.accent,
      textColor: GameColors.text,
      titleTextStyle: GameText.label(16),
      subtitleTextStyle: GameText.body(13, color: GameColors.textMuted),
    ),
    dividerTheme: const DividerThemeData(color: GameColors.line, thickness: 1),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? GameColors.ink
            : GameColors.textSoft,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? GameColors.accent
            : const Color(0x1FFFFFFF),
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? GameColors.accent
            : GameColors.textMuted,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? GameColors.accent
            : Colors.transparent,
      ),
      checkColor: WidgetStateProperty.all(GameColors.ink),
      side: const BorderSide(color: GameColors.textMuted, width: 1.5),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: GameColors.accent,
      linearTrackColor: Color(0x14FFFFFF),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: const Color(0xFF131C33),
      surfaceTintColor: Colors.transparent,
      textStyle: GameText.label(15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: GameColors.panelBorder),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: GameColors.text,
      unselectedLabelColor: GameColors.textMuted,
      labelStyle: GameText.label(14),
      unselectedLabelStyle: GameText.label(14),
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      indicator: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GameColors.accent.withValues(alpha: 0.5)),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: const Color(0xFF1A2440),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: GameColors.panelBorder),
      ),
      textStyle: GameText.label(13),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: _FadeLiftTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: _FadeLiftTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: _FadeLiftTransitionsBuilder(),
      },
    ),
  );
}
