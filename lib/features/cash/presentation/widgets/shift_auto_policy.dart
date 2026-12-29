// lib/features/cash/presentation/widgets/shift_auto_policy.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../providers/cash_providers.dart';

/// سياسة الوردية اليومية: «فتح تلقائي» و«قفل إجباري» من إعدادات الشركة.
///
/// بتشتغل مرة واحدة في اليوم لكل شركة، أول ما التطبيق يفتح (قرار محمد،
/// 29 ديسمبر): الفتح أول ما الكاشير يفتح التطبيق، والقفل قبل اليوم الجديد.
///
/// * القفل: `close_stale_shifts` بتقفل أي وردية من يوم سابق بالمتوقع،
///   والمعدود بيفضل فاضي — الفرق ما بيتصفّرش، بيفضل مفتوح في التقرير.
/// * الفتح: `open_shift_auto` بتفتح وردية النهاردة «بالموجود» — المتوقع في
///   آخر وردية مقفولة — من غير زرار ومن غير كتابة رصيد.
///
/// لو أي نداء فشل (شبكة، صلاحيات)، الشغل بيكمّل عادي: نفس القفل والفتح
/// موجودين كمان جوه حارس حركة الكاش على مستوى القاعدة، فأول حركة نقدية
/// بتعمل اللي الإعداد بيقوله.
class ShiftAutoPolicy extends ConsumerStatefulWidget {
  const ShiftAutoPolicy({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ShiftAutoPolicy> createState() => _ShiftAutoPolicyState();
}

class _ShiftAutoPolicyState extends ConsumerState<ShiftAutoPolicy> {
  /// مفتاح آخر محاولة: شركة + يوم العمل. تغييره (شركة تانية أو يوم جديد)
  /// هو اللي بيسمح بمحاولة جديدة — مش كل rebuild.
  String? _appliedKey;
  bool _running = false;

  @override
  Widget build(BuildContext context) {
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final CompanySettings? settings =
        ref.watch(companySettingsProvider).valueOrNull;
    final String? companyId = ctx.currentCompany?.id;

    if (companyId != null &&
        settings != null &&
        (settings.shiftAutoOpen || settings.shiftAutoClose)) {
      final DateTime now = DateTime.now();
      final String key =
          '$companyId|${now.year}-${now.month}-${now.day}';
      if (key != _appliedKey && !_running) {
        _appliedKey = key;
        final String? branchId = ctx.currentBranch?.id;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _apply(companyId: companyId, branchId: branchId, settings: settings);
        });
      }
    }

    return widget.child;
  }

  Future<void> _apply({
    required String companyId,
    required String? branchId,
    required CompanySettings settings,
  }) async {
    _running = true;
    bool changed = false;
    try {
      final repo = ref.read(cashRepositoryProvider);
      if (settings.shiftAutoClose) {
        final int closed = await repo.closeStaleShifts(companyId);
        changed = changed || closed > 0;
      }
      if (settings.shiftAutoOpen) {
        await repo.openShiftAuto(companyId: companyId, branchId: branchId);
        changed = true;
      }
    } on Object {
      // مش بنوقف الشغل: الحارس على مستوى القاعدة بيعمل نفس الحاجة أول حركة
      // نقدية، والشاشات بتقرأ الوردية تاني لوحدها.
    } finally {
      _running = false;
      if (changed && mounted) {
        ref.invalidate(activeShiftProvider);
      }
    }
  }
}
