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
    this.count = 0,
    this.tooltip = 'فلتر',
  });

  final VoidCallback onPressed;

  /// عدد الفلاتر الشغّالة. بيظهر كبادج صغير على الزرار لما يبقى أكبر من صفر —
  /// «٣» بتقول للمستخدم كام فلتر شغّال، النقطة ما كانتش بتقول.
  final int count;

  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AppColors.sizeFilterButton,
      height: AppColors.sizeFilterButton,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: <Widget>[
          Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppColors.radiusFilterButton),
            child: InkWell(
              onTap: onPressed,
              borderRadius:
                  BorderRadius.circular(AppColors.radiusFilterButton),
              child: Tooltip(
                message: tooltip,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius:
                        BorderRadius.circular(AppColors.radiusFilterButton),
                    border: Border.all(color: AppColors.navy, width: 1.8),
                  ),
                  // الأيقونة في نص الزرار بالظبط — البادج ما بيزحلهاش.
                  child: const Center(
                    child: Icon(
                      Icons.filter_alt_outlined,
                      size: 21,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ),
            ),
          ),
          // البادج على الكورنر الخارجي (شمال في RTL): نصّه جوّه ونصّه برّه،
          // وبحلقة بيضا تفصله عن حدود الزرار.
          if (count > 0)
            PositionedDirectional(
              top: -7,
              start: -7,
              child: Container(
                constraints: const BoxConstraints(minWidth: 17),
                height: 17,
                padding: const EdgeInsets.symmetric(horizontal: 3),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.surface, width: 1.5),
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(
                    fontSize: AppFontSize.f9,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onBrand,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
