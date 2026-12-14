import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const bg = Color(0xFF090C12);
  static const surface = Color(0xFF11161F);
  static const surface2 = Color(0xFF181F2B);
  static const surface3 = Color(0xFF212A39);
  static const border = Color(0xFF242D3D);
  static const text = Color(0xFFF2F5FA);
  static const textDim = Color(0xFF8A94A8);
  static const textFaint = Color(0xFF5A6478);
  static const accent = Color(0xFF00E58F);
  static const accentDeep = Color(0xFF00A86B);
  static const blue = Color(0xFF3D7BFF);
  static const live = Color(0xFFFF3D5A);
  static const yellow = Color(0xFFFFD23F);
  static const red = Color(0xFFFF3D5A);
  static const win = Color(0xFF00C97B);
  static const draw = Color(0xFF8A94A8);
  static const loss = Color(0xFFFF4D67);

  static const brandGradient = LinearGradient(
    colors: [Color(0xFF00E58F), Color(0xFF3D7BFF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

TextStyle scoreStyle(double size, {Color color = AppColors.text}) => GoogleFonts.spaceGrotesk(
  fontSize: size,
  fontWeight: FontWeight.w700,
  color: color,
  fontFeatures: const [FontFeature.tabularFigures()],
  height: 1,
);

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.accent,
      onPrimary: Color(0xFF00170D),
      secondary: AppColors.blue,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      error: AppColors.red,
    ),
  );
  final text = GoogleFonts.manropeTextTheme(base.textTheme)
      .apply(bodyColor: AppColors.text, displayColor: AppColors.text);
  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.manrope(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.accent.withValues(alpha: 0.14),
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => GoogleFonts.manrope(
          fontSize: 11.5,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
          color: s.contains(WidgetState.selected) ? AppColors.accent : AppColors.textDim,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? AppColors.accent : AppColors.textDim),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: AppColors.bg,
      unselectedLabelColor: AppColors.textDim,
      // Filled pill on the selected tab instead of an underline.
      indicator: const ShapeDecoration(gradient: AppColors.brandGradient, shape: StadiumBorder()),
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      overlayColor: WidgetStateProperty.all(Colors.transparent),
      labelStyle: GoogleFonts.manrope(fontWeight: FontWeight.w800, fontSize: 14),
      unselectedLabelStyle: GoogleFonts.manrope(fontWeight: FontWeight.w600, fontSize: 14),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border, space: 1, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface2,
      hintStyle: const TextStyle(color: AppColors.textFaint),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.surface3,
      contentTextStyle: TextStyle(color: AppColors.text),
      behavior: SnackBarBehavior.floating,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
