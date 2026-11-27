import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// Brand palette (same as v1): ink teal, brass accent, paper text.
abstract final class AppColors {
  static const ink = Color(0xFF0F2A2B);
  static const ink2 = Color(0xFF17393A);
  static const brass = Color(0xFFC8A35A);
  static const paper = Color(0xFFF1EBDD);
  static const mist = Color(0xFFA9B8B3);
  static const danger = Color(0xFFE08A7A);
}

/// Bundled font families (OFL, see assets/fonts/OFL.txt).
abstract final class AppText {
  static const naskh = 'NotoNaskhArabic';
  static const sans = 'NotoSansArabic';
}

const appLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.brass,
    onPrimary: AppColors.ink,
    secondary: AppColors.brass,
    surface: AppColors.ink,
    onSurface: AppColors.paper,
    surfaceContainerHighest: AppColors.ink2,
    error: AppColors.danger,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: AppText.sans);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.ink,
    textTheme: base.textTheme
        .apply(bodyColor: AppColors.paper, displayColor: AppColors.paper, fontFamily: AppText.sans)
        .copyWith(
          headlineSmall: const TextStyle(fontFamily: AppText.naskh, fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.paper),
          titleLarge: const TextStyle(fontFamily: AppText.naskh, fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.paper),
        ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.ink,
      indicatorColor: AppColors.ink2,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: AppText.sans,
          fontSize: 12.5,
          color: s.contains(WidgetState.selected) ? AppColors.brass : AppColors.mist,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? AppColors.brass : AppColors.mist),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    ),
  );
}
