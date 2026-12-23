// lib/features/companies/presentation/widgets/plan_limit_dialog.dart

import 'package:flutter/material.dart';

/// صندوقين بيستخدموا نفس النص الجاي من السيرفر:
/// رسالة الحد (allowed=false من register_device أو exception من التريجر)،
/// وتأكيد حذف جهاز.
abstract final class PlanLimitDialog {
  /// رسالة الحد — العنوان ثابت، والجسم هو نص السيرفر بالحرف.
  static Future<void> showRejection(
    BuildContext context, {
    required String message,
    String title = 'وصلت إلى الحد الأقصى',
  }) {
    return showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ColorScheme scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          icon: Icon(Icons.lock_outline, color: scheme.error),
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('حسنًا'),
            ),
          ],
        );
      },
    );
  }

  /// رسالة عربية مفهومة لأي خطأ راجع من السيرفر.
  ///
  /// عمر النص الخام ما يظهر للمستخدم: `PostgresException(message: admin only,
  /// code: 42501, …)` مش رسالة، ده سطر من اللوج.
  static String messageFor(Object error) {
    final String raw = error.toString().toLowerCase();
    if (raw.contains('not_found') || raw.contains('p0002')) {
      return 'الجهاز مش موجود — يمكن يكون اتشال من جهاز تاني. حدّث القايمة.';
    }
    if (raw.contains('permission_denied') ||
        raw.contains('42501') ||
        raw.contains('admin only')) {
      return 'مش مسموح لك تشيل الجهاز ده. تقدر تشيل جهازك انت، '
          'أو كلّم مدير الشركة.';
    }
    if (raw.contains('socket') ||
        raw.contains('timeout') ||
        raw.contains('network') ||
        raw.contains('connection')) {
      return 'مفيش اتصال بالسيرفر. جرّب تاني.';
    }
    return 'مقدرناش نحذف الجهاز. جرّب تاني، ولو المشكلة فضلت كلّم الدعم.';
  }

  /// تأكيد حذف جهاز — الحذف بيفضّي المكان، ومفيش قائمة منع.
  static Future<bool> confirmRevoke(
    BuildContext context, {
    required String deviceName,
  }) async {
    final bool? answer = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('حذف الجهاز؟'),
          content: Text(
            'سيُحذف «$deviceName» من أجهزة الشركة، ويصبح مكانه متاحًا لجهاز آخر. '
            'يمكن للجهاز نفسه الدخول مرة أخرى إذا توفّر مكان.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('حذف'),
            ),
          ],
        );
      },
    );

    return answer ?? false;
  }
}
