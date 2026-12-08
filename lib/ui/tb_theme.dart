import 'package:flutter/material.dart';

class Tb {
  static const blue = Color(0xFF0060DF);
  static const blueDark = Color(0xFF0250BB);
  static const blueLight = Color(0xFF45A1FF);
  static const star = Color(0xFFFFA436);
  static const danger = Color(0xFFD70022);
  static const success = Color(0xFF058B00);
  static const info = Color(0xFF0090ED);

  static const lBg = Color(0xFFF0F0F4);
  static const lSurface = Color(0xFFFFFFFF);
  static const lPane = Color(0xFFEDEDF0);
  static const lRail = Color(0xFFE0E0E6);
  static const lBorder = Color(0xFFCFCFD8);
  static const lText = Color(0xFF15141A);
  static const lMuted = Color(0xFF5B5B66);

  static const dBg = Color(0xFF1C1B22);
  static const dSurface = Color(0xFF2B2A33);
  static const dPane = Color(0xFF23222B);
  static const dRail = Color(0xFF17161C);
  static const dBorder = Color(0xFF4A4A55);
  static const dText = Color(0xFFFBFBFE);
  static const dMuted = Color(0xFFBFBFC9);

  static bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  static Color bg(BuildContext c) => isDark(c) ? dBg : lBg;
  static Color surface(BuildContext c) => isDark(c) ? dSurface : lSurface;
  static Color pane(BuildContext c) => isDark(c) ? dPane : lPane;
  static Color rail(BuildContext c) => isDark(c) ? dRail : lRail;
  static Color border(BuildContext c) => isDark(c) ? dBorder : lBorder;
  static Color text(BuildContext c) => isDark(c) ? dText : lText;
  static Color muted(BuildContext c) => isDark(c) ? dMuted : lMuted;
  static Color accent(BuildContext c) => isDark(c) ? blueLight : blue;

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final isD = b == Brightness.dark;
    final scheme = ColorScheme(
      brightness: b,
      primary: isD ? blueLight : blue,
      onPrimary: Colors.white,
      secondary: isD ? blueLight : blueDark,
      onSecondary: Colors.white,
      error: danger,
      onError: Colors.white,
      surface: isD ? dSurface : lSurface,
      onSurface: isD ? dText : lText,
      surfaceContainerHighest: isD ? dPane : lPane,
      surfaceContainerHigh: isD ? dPane : lPane,
      surfaceContainer: isD ? dBg : lBg,
      outline: isD ? dBorder : lBorder,
      outlineVariant: isD ? dBorder : lBorder,
      tertiary: star,
      onTertiary: const Color(0xFF15141A),
      scrim: Colors.black,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: isD ? dBg : lBg,
      canvasColor: isD ? dSurface : lSurface,
      dividerColor: isD ? dBorder : lBorder,
      dividerTheme: DividerThemeData(color: isD ? dBorder : lBorder, thickness: 1, space: 1),
      fontFamily: 'Roboto',
      textTheme: Typography.material2021(platform: TargetPlatform.linux)
          .black
          .apply(bodyColor: isD ? dText : lText, displayColor: isD ? dText : lText)
          .copyWith(
            bodyMedium: TextStyle(fontSize: 13, color: isD ? dText : lText, height: 1.35),
            bodySmall: TextStyle(fontSize: 12, color: isD ? dMuted : lMuted),
            titleMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: isD ? dText : lText),
            titleLarge: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: isD ? dText : lText),
            headlineSmall: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: isD ? dText : lText),
          ),
      appBarTheme: AppBarTheme(
        backgroundColor: isD ? dPane : lPane,
        foregroundColor: isD ? dText : lText,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 44,
        titleTextStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: isD ? dText : lText),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: isD ? dSurface : lSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        hintStyle: TextStyle(fontSize: 12.5, color: isD ? dMuted : lMuted),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: isD ? dBorder : lBorder)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: isD ? dBorder : lBorder)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: isD ? blueLight : blue, width: 2)),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStateProperty.all(9),
        radius: const Radius.circular(5),
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.hovered)
            ? (isD ? blueLight : blue).withValues(alpha: .85)
            : (isD ? dBorder : const Color(0xFFB1B1BD))),
        trackColor: WidgetStateProperty.all(isD ? dBg : lBg),
        trackBorderColor: WidgetStateProperty.all(isD ? dBorder : lBorder),
        crossAxisMargin: 2,
        mainAxisMargin: 2,
      ),
      listTileTheme: ListTileThemeData(
        dense: true,
        minVerticalPadding: 4,
        horizontalTitleGap: 8,
        iconColor: isD ? dMuted : lMuted,
        textColor: isD ? dText : lText,
        selectedTileColor: isD ? blueDark : blue,
        selectedColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: isD ? dSurface : lSurface,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(color: isD ? dBorder : lBorder),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: isD ? blueLight : blue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: isD ? dText : lText,
          side: BorderSide(color: isD ? dBorder : lBorder),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          textStyle: const TextStyle(fontSize: 13),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: isD ? blueLight : blue,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          textStyle: const TextStyle(fontSize: 12.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isD ? dPane : lPane,
        selectedColor: (isD ? blueLight : blue).withValues(alpha: .18),
        side: BorderSide(color: isD ? dBorder : lBorder),
        labelStyle: TextStyle(fontSize: 12, color: isD ? dText : lText),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isD ? dSurface : lSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(color: isD ? dBorder : lBorder),
        ),
        textStyle: TextStyle(fontSize: 13, color: isD ? dText : lText),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isD ? dSurface : lSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isD ? dSurface : const Color(0xFF2B2A33),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: const Color(0xFF2B2A33), borderRadius: BorderRadius.circular(4)),
        textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      ),
      navigationRailTheme: NavigationRailThemeData(backgroundColor: isD ? dRail : lRail),
    );
  }
}
