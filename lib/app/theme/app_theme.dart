// lib/app/theme/app_theme.dart

import 'package:flutter/material.dart';

import '../../shared/widgets/app_input_theme.dart';
import 'app_colors.dart';

/// Central Material 3 theme definition for HESABI.
abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final bool isLight = brightness == Brightness.light;

    final ColorScheme colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.brandPrimary,
      brightness: brightness,
    ).copyWith(
      // البراند = الهيدر والسايد بار، والأكسنت = الأزرار والروابط. من غير
      // السطر ده الـseed بيطلّع درجة مشتقة مش اللون المعتمد.
      primary: AppColors.accent,
      onPrimary: const Color(0xFFFFFFFF),
      error: AppColors.danger,
      surface: isLight ? AppColors.lightSurface : AppColors.darkSurface,
    );

    // `Typography.material2021()` is a factory constructor and therefore
    // cannot be used with `const`. It is invoked once per theme build, so
    // the absence of `const` has no measurable cost.
    final TextTheme baseTextTheme = isLight
        ? Typography.material2021().black
        : Typography.material2021().white;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: isLight
          ? AppColors.lightBackground
          : AppColors.darkBackground,
      // الخط من الأصول (family: Cairo في pubspec) مش من الشبكة.
      textTheme: baseTextTheme.apply(fontFamily: 'Cairo'),
      // ستايل واحد لكل أماكن الإدخال: نفس الارتفاع ونصف القطر والخلفية
      // والحدود وحالة التركيز في كل التطبيق.
      inputDecorationTheme: AppInputs.theme(colorScheme),
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        backgroundColor: isLight
            ? AppColors.lightSurface
            : AppColors.darkSurface,
        foregroundColor: colorScheme.onSurface,
      ),
    );
  }
}
