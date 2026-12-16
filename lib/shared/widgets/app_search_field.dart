// lib/shared/widgets/app_search_field.dart

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// خانة البحث + زرار الفلتر في **صف واحد** (من المواصفات v2، قسم ٦).
///
/// قبل كده كل شاشة كانت بتحط خانة البحث لوحدها والفلتر تحتها في سطر تاني،
/// فالمساحة كانت بتضيع. هنا الاتنين في صف واحد: الخانة بتاخد المساحة الباقية
/// وزرار الفلتر مربع ثابت 46×46 على شمالها.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.onClear,
    this.filter,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;

  /// زرار الفلتر — بيتحط جنب الخانة في نفس الصف لو موجود.
  final Widget? filter;

  @override
  Widget build(BuildContext context) {
    final bool hasText = controller.text.isNotEmpty;
    return Row(
      children: <Widget>[
        Expanded(
          child: SizedBox(
            height: AppColors.sizeSearchField,
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              textAlignVertical: TextAlignVertical.center,
              style: const TextStyle(
                fontSize: AppColors.typeSearchText,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: AppColors.surface,
                hintText: hint,
                hintStyle: const TextStyle(
                  fontSize: AppColors.typeSearchText,
                  fontWeight: FontWeight.w600,
                  color: AppColors.meta,
                ),
                prefixIcon: const Icon(
                  Icons.search,
                  size: 19,
                  color: AppColors.navy,
                ),
                suffixIcon: hasText
                    ? IconButton(
                        tooltip: 'مسح البحث',
                        icon: const Icon(
                          Icons.close,
                          size: 18,
                          color: AppColors.meta,
                        ),
                        onPressed: onClear,
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                enabledBorder: _border,
                focusedBorder: _border,
                border: _border,
              ),
            ),
          ),
        ),
        if (filter != null) ...<Widget>[
          const SizedBox(width: AppColors.spaceChipGap),
          filter!,
        ],
      ],
    );
  }

  static final OutlineInputBorder _border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppColors.radiusSearch),
    borderSide: const BorderSide(color: AppColors.navy, width: 1.8),
  );
}

/// زرار الفلتر: مربع 46×46 أبيض بإطار كحلي وأيقونة كحلي 21.
///
/// لما يكون فيه فلتر شغّال بيظهر نقطة كحلية صغيرة تحت الأيقونة، عشان المستخدم
/// يعرف إن القايمة مفلترة وهو مش فاتح القايمة.
class AppFilterButton extends StatelessWidget {
  const AppFilterButton({
    super.key,
    required this.onPressed,
    this.isActive = false,
    this.tooltip = 'فلتر',
  });

  final VoidCallback onPressed;
  final bool isActive;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AppColors.sizeFilterButton,
      height: AppColors.sizeFilterButton,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppColors.radiusFilterButton),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(AppColors.radiusFilterButton),
          child: Tooltip(
            message: tooltip,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppColors.radiusFilterButton),
                border: Border.all(color: AppColors.navy, width: 1.8),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  const Icon(
                    Icons.filter_alt_outlined,
                    size: 21,
                    color: AppColors.navy,
                  ),
                  if (isActive)
                    Positioned(
                      bottom: 7,
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: AppColors.navy,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
