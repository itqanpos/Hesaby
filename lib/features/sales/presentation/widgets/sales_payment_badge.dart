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
///
/// و«مرتجع»: فاتورة اترجعت كلها بإشعار دائن بتبقى `payment_status` لسه
/// `unpaid` (المرتجع مش بيعمل دفعة)، فكانت بتطلع «غير مدفوعة» جنب صافي
/// مستحق صفر — والاتنين مش متفقين. لما [remaining] صفر أو أقل، الشارة بتقول
/// «مسددة بمرتجع».
///
/// و«—» لما [remaining] يكون `null`: يعني خرائط المدفوعات والمرتجعات لسه
/// ما وصلتش. «غير مدفوعة» وقتها ادّعاء غلط (نفس الفاتورة اللي اتغطت بمرتجع
/// بتطلع «غير مدفوعة»)، فالشارة بتقول «مش معروف» لحد ما الرقم يوصل.
({String label, Color foreground, Color background}) salesPaymentBadge(
  Sale sale, {
  double? remaining,
}) {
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
  // الأرقام لسه بتحمّل: «غير مدفوعة»/«جزئية» ممكن تكون غلط، فبنقول «—»
  // بدل ما ندّعي حالة سداد. المسودة مستثناة: حالتها من المستند نفسه مش من
  // المرتجعات.
  if (remaining == null && !sale.isDraft) {
    return (
      label: '—',
      foreground: DeskColors.neutral,
      background: DeskColors.neutralBg,
    );
  }
  // مش مدفوعة في القاعدة، بس صافي المستحق صفر أو أقل = المرتجعات غطتها.
  if (remaining != null && !sale.isDraft && remaining <= 0.005) {
    return (
      label: 'مسددة بمرتجع',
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
