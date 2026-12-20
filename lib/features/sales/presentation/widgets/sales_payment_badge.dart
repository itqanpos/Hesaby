// lib/features/sales/presentation/widgets/sales_payment_badge.dart

import 'package:flutter/painting.dart';

import '../../../../shared/desktop/desktop_kit.dart';
import '../../domain/entities/sale_entities.dart';

/// شارة عمود «الدفع» في جدول الفواتير على الديسكتوب.
///
/// الفاتورة الملغاة مالها حالة سداد معنى: القاعدة بتحتفظ بـ`payment_status`
/// زي ما كان وقت ما الفاتورة كانت سارية (مثلًا `paid` لأنها اندفعت فعلًا)،
/// فالجدول كان بيعرض لنفس الصف «ملغاة» في عمود الحالة و«مدفوعة» في عمود
/// الدفع. الملغاة بقت «—» بدل ما تناقض نفسها.
///
/// المسودة سايبينها زي ما هي («غير مدفوعة»): دي معلومة مفيدة قبل ما تتأكد.
({String label, Color foreground, Color background}) salesPaymentBadge(Sale sale) {
  if (sale.isCancelled) {
    return (
      label: '—',
      foreground: DeskColors.neutral,
      background: DeskColors.neutralBg,
    );
  }
  if (sale.isFullyPaid) {
    return (
      label: 'مدفوعة',
      foreground: DeskColors.success,
      background: DeskColors.successBg,
    );
  }
  if (sale.isPartiallyPaid) {
    return (
      label: 'جزئية',
      foreground: DeskColors.warning,
      background: DeskColors.warningBg,
    );
  }
  return (
    label: 'غير مدفوعة',
    foreground: DeskColors.info,
    background: DeskColors.infoBg,
  );
}
