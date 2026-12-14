// lib/features/reports/presentation/widgets/report_page_title.dart

import 'package:flutter/material.dart';

/// عنوان صفحة تقرير في شريط التطبيق.
///
/// الشريط فيه زرار الطباعة وزر المدى («هذا الشهر»)، فالمساحة الفاضلة للعنوان
/// بتضيق على الموبايل: على عرض 390 كان «المنتجات الأكثر مبيعًا» بيتقص
/// («المنتجات الأكثر م...»). النص هنا بيتصغّر للمساحة المتاحة بدل ما يتقطع،
/// فالعنوان الكامل بيفضل مقروء، والعناوين القصيرة زي ما هي.
class ReportPageTitle extends StatelessWidget {
  const ReportPageTitle(this.text, {super.key, this.style});

  final String text;

  /// لما الشريط بيستخدم ستايل مخصص (زي الهيدر المصغّر داخل الشاشة).
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(text, style: style),
    );
  }
}
