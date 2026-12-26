// lib/features/visits/presentation/widgets/visit_actions.dart
//
// الحركتين المشتركتين بين شاشة الزيارات على الموبايل وعلى الديسكتوب:
// «أضف عميل للخطة» و«شيل صف من الخطة». الكود واحد في المكانين — نفس
// الرسائل ونفس إعادة التحميل — عشان الشاشتين ما يفترقوش في السلوك.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../employees/domain/entities/sales_rep.dart';
import '../../../employees/presentation/providers/sales_rep_providers.dart';
import '../../domain/entities/visit_entities.dart';
import '../providers/visits_providers.dart';
import 'add_to_plan_sheet.dart';
import 'remove_from_plan_dialog.dart';

/// شيل صف من خطة يوم: تأكيد → RPC → إعادة تحميل صريحة.
///
/// مش `invalidate` وخلاص: بنستنى القراءة الجديدة ترجع قبل ما نقول للمستخدم
/// إن العملية نجحت، عشان الصف مايفضلش معروض بعد «تم».
Future<void> removeVisitPlanRow(
  BuildContext context,
  WidgetRef ref,
  VisitPlanRow row,
) async {
  final bool confirmed = await confirmRemoveFromPlan(
    context,
    customerName: row.customerName,
    repName: row.salesRepName.isEmpty ? 'المندوب' : row.salesRepName,
    dateLabel: AppFormatters.date(row.planDate),
  );
  if (!confirmed || !context.mounted) {
    return;
  }

  try {
    await ref.read(visitsRepositoryProvider).removePlanRow(row.planId);
    // القايمة والعدادات حاجتين مختلفين: الصف بييجي من visitsPlanProvider،
    // والرقم فوق (شيب اليوم + كارت «الخطة») بييجي من visitsWeekProvider.
    // تنضيف واحد بس كان بيخلي الصف يختفي والرقم يفضل قديم — «الزرار شغال»
    // بس الرقم بيقول العكس.
    ref.invalidate(visitsPlanProvider);
    ref.invalidate(visitsWeekProvider);
    ref.invalidate(visitsWeekPlanProvider);
    await Future.wait(<Future<void>>[
      ref.read(visitsPlanProvider.future),
      ref.read(visitsWeekProvider.future),
    ]);
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اتشال من الخطة')),
    );
  } on Object catch (error) {
    if (!context.mounted) {
      return;
    }
    showAppError(context, '$error');
  }
}

/// اسم المندوب المختار في فلتر الشاشة، أو `null` لو الفلتر على «كل المناديب».
String? selectedRepName(WidgetRef ref) {
  final String? repId = ref.read(visitsRepFilterProvider);
  if (repId == null) return null;
  final List<SalesRep> reps =
      ref.read(salesRepsProvider).valueOrNull ?? const <SalesRep>[];
  for (final SalesRep rep in reps) {
    if (rep.id == repId) return rep.fullName;
  }
  return null;
}

/// «أضف عميل للخطة»: محتاج مندوب مختار، لأن الصف بيتحط في خطة مندوب واحد.
Future<void> addCustomerToPlan(BuildContext context, WidgetRef ref) async {
  final String? repId = ref.read(visitsRepFilterProvider);
  final String? repName = selectedRepName(ref);
  if (repId == null || repName == null) {
    showAppMessage(
      context,
      'اختار مندوب الأول عشان تضيف العميل لخطته.',
      kind: AppMessageKind.error,
    );
    return;
  }
  await showAddToPlanSheet(
    context,
    salesRepId: repId,
    salesRepName: repName,
    day: ref.read(visitsDayProvider),
  );
}

/// «أضف للخطة» من تاب المتابعة: الشيت بياخد المندوب من الصف نفسه.
///
/// بعد الإضافة بنستنى قراءة المتابعة الجديدة، عشان شارة «في خطة اليوم» تبان
/// على طول بدل ما المدير يعمل refresh بنفسه.
Future<void> addFollowupToPlan(
  BuildContext context,
  WidgetRef ref,
  VisitFollowupRow row,
) async {
  await showAddToPlanSheet(
    context,
    salesRepId: row.salesRepId,
    salesRepName: row.salesRepName,
    day: ref.read(visitsDayProvider),
  );
  if (!context.mounted) return;
  ref.invalidate(visitsFollowupsProvider);
  try {
    await ref.read(visitsFollowupsProvider.future);
  } on Object {
    // الفشل هنا مش مهم: التاب بيعرض القايمة القديمة والـrefresh اليدوي متاح.
  }
}
