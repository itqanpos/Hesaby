// lib/shared/widgets/shift_refresh_debug.dart
//
// عدّاد تشخيصي مؤقت: بيقول هل إشارة «التاب رجع ظاهر» وصلت ولا لأ.
//
// **مؤقت.** يتشال أول ما نعرف سبب مشكلة الوردية اللي مش بتتحدث على الويب.
// بيظهر بس لما اللينك يبقى فيه `?shiftdebug=1`، فمش بيبان لمستخدم عادي.

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// آخر ما حصل في التحديث، وأرقام كل مسار على حدة.
@immutable
class ShiftRefreshStats {
  const ShiftRefreshStats({
    this.visibilityHits = 0,
    this.resumedHits = 0,
    this.refreshHits = 0,
    this.lastAt,
  });

  /// عدد مرات `visibilitychange` اللي وصلت (الويب).
  final int visibilityHits;

  /// عدد مرات `AppLifecycleState.resumed` اللي وصلت (موبايل/ويب).
  final int resumedHits;

  /// عدد مرات تنفيذ `_refreshShift` (الابطال الفعلي).
  final int refreshHits;

  /// وقت آخر تحديث.
  final DateTime? lastAt;

  ShiftRefreshStats copyWith({
    int? visibilityHits,
    int? resumedHits,
    int? refreshHits,
    DateTime? lastAt,
  }) =>
      ShiftRefreshStats(
        visibilityHits: visibilityHits ?? this.visibilityHits,
        resumedHits: resumedHits ?? this.resumedHits,
        refreshHits: refreshHits ?? this.refreshHits,
        lastAt: lastAt ?? this.lastAt,
      );
}

/// الحالة المشتركة بين المستمع (refresher) والعدّاد المعروض.
class ShiftRefreshDebug {
  ShiftRefreshDebug._();

  static final ShiftRefreshDebug instance = ShiftRefreshDebug._();

  final ValueNotifier<ShiftRefreshStats> stats =
      ValueNotifier<ShiftRefreshStats>(const ShiftRefreshStats());

  /// الاختبارات بتفتحه من غير لينك.
  @visibleForTesting
  static bool forceEnabled = false;

  /// الاختبارات بتثبّت الوقت عشان الصورة تبقى ثابتة.
  @visibleForTesting
  static DateTime? fixedNow;

  static DateTime get _now => fixedNow ?? DateTime.now();

  /// بيقرا `?shiftdebug=1` من لينك الصفحة. على الموبايل مفيش لينك فبيرجع false.
  static bool get enabled {
    if (forceEnabled) return true;
    try {
      return Uri.base.queryParameters['shiftdebug'] == '1';
    } on Object {
      return false;
    }
  }

  void noteVisibility() {
    stats.value = stats.value.copyWith(
      visibilityHits: stats.value.visibilityHits + 1,
      lastAt: _now,
    );
  }

  /// بتتنادى من `_refreshShift` نفسها - الرقم ده اللي بيقول هل الدالة اتنفذت.
  void noteRefresh() {
    stats.value = stats.value.copyWith(
      refreshHits: stats.value.refreshHits + 1,
      lastAt: _now,
    );
  }

  void noteResumed() {
    stats.value = stats.value.copyWith(
      resumedHits: stats.value.resumedHits + 1,
      lastAt: _now,
    );
  }
}

/// سطر صغير فوق الشاشة، بيظهر بس لما التشخيص مفتوح.
class ShiftRefreshDebugBadge extends StatelessWidget {
  const ShiftRefreshDebugBadge({super.key, required this.shiftState});

  /// اللي الصفحة شايفاه دلوقتي من `activeShiftProvider`.
  final String shiftState;

  static String _time(DateTime? at) {
    if (at == null) return '—';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ShiftRefreshStats>(
      valueListenable: ShiftRefreshDebug.instance.stats,
      builder: (BuildContext context, ShiftRefreshStats s, Widget? _) {
        return IgnorePointer(
          child: Material(
            color: AppColors.ink.withValues(alpha: 0.9),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s8,
                vertical: AppSpacing.s2,
              ),
              child: Text(
                'vis:${s.visibilityHits} res:${s.resumedHits} '
                'ref:${s.refreshHits} $shiftState ${_time(s.lastAt)}',
                textDirection: TextDirection.ltr,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.onBrand,
                    ),
              ),
            ),
          ),
        );
      },
    );
  }
}
