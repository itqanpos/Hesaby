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
