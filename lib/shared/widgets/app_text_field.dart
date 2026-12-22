// lib/shared/widgets/app_text_field.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_input_theme.dart';

/// Standard text input used across HESABI.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.helperText,
    this.errorText,
    this.validator,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.maxLines = 1,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.prefixIcon,
    this.suffixIcon,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.inputFormatters,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? helperText;
  final String? errorText;
  final FormFieldValidator<String>? validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final int maxLines;
  final bool enabled;

  /// خانة للعرض بس — بتفضل بشكلها العادي لكن مش بتتقري.
  final bool readOnly;
  final bool autofocus;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final IconData? prefixIconData = prefixIcon;

    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      readOnly: readOnly,
      autofocus: autofocus,
      obscureText: obscureText,
      maxLines: obscureText ? 1 : maxLines,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      validator: validator,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      // الشكل (الحدود، نصف القطر، الخلفية، الحشو، حالة التركيز) من
      // InputDecorationTheme المشترك — نفس شكل أي خانة في التطبيق.
      decoration: AppInputs.decoration(
        label: label,
        hint: hint,
        helper: helperText,
        error: errorText,
        prefixIcon: prefixIconData == null ? null : Icon(prefixIconData),
        suffixIcon: suffixIcon,
      ),
    );
  }
}
