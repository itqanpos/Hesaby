// lib/shared/widgets/app_input_theme.dart

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// الستايل الواحد لكل أماكن الإدخال في التطبيق.
///
/// قبل كده كل شاشة كانت بتعمل شكلها: خانة العميل مستطيل رملي مدوّر، خانة
/// المبلغ مستطيل فاضي بحد رمادي رفيع، وقائمة طريقة الدفع پيل ملوّن — في نفس
/// الشاشة. الأرقام كلها من توكنز نظام التصميم، مش مخترعة هنا:
/// * الارتفاع `sizeSearchField` = 46
/// * نصف القطر `radiusFilterButton` = 15
/// * الخط `typeListRow` = 13.5 (الليبل/الهنت) و`typeItemMeta` = 11 (المساعد)
///
/// [theme] بيتحط في `ThemeData.inputDecorationTheme`، فأي `TextField` مش
/// بيحدد ديكور خاص بياخد الشكل ده تلقائيًا. و[decoration] للخانات اللي محتاجة
/// تزويد حقل واحد (زي label أو suffixText) من غير ما تكرر الحدود والحشو.
abstract final class AppInputs {
  static const double height = AppColors.sizeSearchField; // 46
  static const double radius = AppColors.radiusFilterButton; // 15

  static const EdgeInsets contentPadding =
      EdgeInsets.symmetric(horizontal: 12, vertical: 11);

  static OutlineInputBorder _border(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: color, width: width),
      );

  static InputDecorationTheme theme(ColorScheme scheme) => InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        isDense: true,
        contentPadding: contentPadding,
        constraints: const BoxConstraints(minHeight: height),
        labelStyle: TextStyle(
          fontSize: AppColors.typeListRow,
          color: scheme.onSurfaceVariant,
        ),
        floatingLabelStyle: TextStyle(
          fontSize: AppColors.typeListRow,
          fontWeight: FontWeight.w700,
          color: scheme.primary,
        ),
        hintStyle: TextStyle(
          fontSize: AppColors.typeListRow,
          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
        ),
        helperStyle: TextStyle(
          fontSize: AppColors.typeItemMeta,
          color: scheme.onSurfaceVariant,
        ),
        helperMaxLines: 2,
        errorStyle: TextStyle(
          fontSize: AppColors.typeItemMeta,
          color: scheme.error,
        ),
        errorMaxLines: 2,
        border: _border(scheme.outlineVariant),
        enabledBorder: _border(scheme.outlineVariant),
        disabledBorder: _border(scheme.outlineVariant.withValues(alpha: 0.6)),
        focusedBorder: _border(scheme.primary, width: 1.6),
        errorBorder: _border(scheme.error),
        focusedErrorBorder: _border(scheme.error, width: 1.6),
      );

  /// ديكور حقل واحد فوق الستايل المشترك.
  ///
  /// مفيش حدود ولا حشو ولا ألوان هنا — كلها بتيجي من `theme`، فالخانة تفضل
  /// بنفس الشكل مهما زوّدت label أو suffix أو helper.
  static InputDecoration decoration({
    String? label,
    String? hint,
    String? helper,
    String? error,
    Widget? suffix,
    String? suffixText,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        errorText: error,
        suffix: suffix,
        suffixText: suffixText,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
      );
}
