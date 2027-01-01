// lib/features/cash/presentation/widgets/data_as_of_banner.dart

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';

/// سطر صغير بيقول البيانات اللي على الشاشة من إمتى.
///
/// محمد طلب إن الشاشة تشتغل أوفلاين — وده معناه إن الرقم اللي قدامه ممكن
/// يكون من آخر مرة كان فيه نت. من غير السطر ده، الكاشير يفتكر رقم الخزنة
/// لحظي وهو مش لحظي، ويقفل الوردية على رقم قديم.
///
/// `null` = مفيش نسخة محفوظة، فمفيش حاجة نقولها.
class DataAsOfBanner extends StatelessWidget {
  const DataAsOfBanner({
    super.key,
    required this.asOf,
    this.label = 'بيانات آخر تحديث',
    this.now,
  });

  final DateTime? asOf;
  final String label;

  /// «النهاردة» — بيتحدد في الاختبار عشان الشكل يبقى ثابت.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final DateTime? value = asOf;
    if (value == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(
            Icons.history,
            size: AppSpacing.s14,
            color: AppColors.mutedSlate,
          ),
          const SizedBox(width: AppSpacing.s4),
          Flexible(
            child: Text(
              '$label: ${asOfText(value, now: now)}',
              style: const TextStyle(
                fontSize: AppFontSize.f11,
                color: AppColors.mutedSlate,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// وقت النسخة كما يقرأه الكاشير: الساعة بس لو النهاردة، والتاريخ كمان لو
/// أقدم. «09:15 م» أسرع في القراءة من تاريخ كامل، لكن من غير التاريخ رقم
/// أمس يبان لحظي.
String asOfText(DateTime value, {DateTime? now}) {
  final DateTime reference = now ?? DateTime.now();
  final bool sameDay = value.year == reference.year &&
      value.month == reference.month &&
      value.day == reference.day;
  return sameDay
      ? AppFormatters.time(value)
      : AppFormatters.dateTime(value);
}
