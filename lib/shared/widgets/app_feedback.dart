// lib/shared/widgets/app_feedback.dart

import 'package:flutter/material.dart';
import '../../../app/theme/app_colors.dart';

/// رسايل الخطأ في مكان واحد، في أعلى الشاشة.
///
/// قبل كده كل شاشة كانت بتبعت `SnackBar` أحمر تحت: على الموبايل لوحة
/// المفاتيح بتغطيه، والرسالة بتختفي بعد ٥ ثواني قبل ما تتقري.
///
/// [AppErrorBanner] هو الشكل الواحد (نفس أحمر `scheme.error` وحبر
/// `onError` اللي كان في الـSnackBar)، و[showAppError] بيحطه **فوق** تحت
/// الهيدر عبر `MaterialBanner`: جزء من تخطيط الصفحة، فمش بيغطي أي حقل إدخال،
/// وبيفضل لحد ما المستخدم يقفله.
///
/// رسايل النجاح/المعلومات سايبينها على حالها (SnackBar تحت) — التغيير
/// للخطأ بس.
class AppErrorBanner extends StatelessWidget {
  const AppErrorBanner({
    super.key,
    required this.message,
    this.onDismiss,
  });

  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Material(
      color: scheme.error,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.error_outline, size: 18, color: scheme.onError),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: scheme.onError,
                  fontSize: AppFontSize.f13,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (onDismiss != null)
              Semantics(
                button: true,
                label: 'إغلاق الرسالة',
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: onDismiss,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(Icons.close, size: 16, color: scheme.onError),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// يعرض رسالة خطأ في أعلى الشاشة (تحت الهيدر) — وبيقفل أي رسالة سابقة.
///
/// `MaterialBanner` مش عائم: بياخد مكانه في أعلى جسم الصفحة فبيدفع المحتوى
/// تحته، فمستحيل يغطي حقل إدخال. وبيفضل معروض لحد ما المستخدم يدوس «إغلاق».
void showAppError(BuildContext context, String message) {
  showAppErrorWith(
    ScaffoldMessenger.of(context),
    Theme.of(context).colorScheme,
    message,
  );
}

/// نفس [showAppError] بس لما الـmessenger والألوان يكونوا متمسكين **قبل** await.
///
/// الشاشات اللي بتاخد `ScaffoldMessengerState` في الأول (لأن الـcontext ممكن
/// يبقى مش مضمون بعد الـawait) بتستخدم دي.
void showAppErrorWith(
  ScaffoldMessengerState messenger,
  ColorScheme scheme,
  String message,
) {
  messenger
    ..hideCurrentMaterialBanner()
    ..showMaterialBanner(
      MaterialBanner(
        backgroundColor: scheme.error,
        surfaceTintColor: AppColors.transparent,
        padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 8, 10),
        leading: Icon(Icons.error_outline, color: scheme.onError),
        content: Text(
          message,
          style: TextStyle(color: scheme.onError, fontWeight: FontWeight.w600),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: messenger.hideCurrentMaterialBanner,
            style: TextButton.styleFrom(foregroundColor: scheme.onError),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
}

/// يقفل رسالة الخطأ العلوية لو مفتوحة.
void hideAppError(BuildContext context) {
  ScaffoldMessenger.of(context).hideCurrentMaterialBanner();
}

/// مكان خطأ موحّد لأي شيت أو ديالوج.
///
/// البانر العلوي بتاع [showAppError] بيطلع في أعلى الصفحة، ولما يكون فيه شيت
/// مفتوح بيبقى **ورا** حاجزه. الشيتات اللي بتطلع أخطاء (زي شيت الوحدات في
/// نقطة البيع) بتستخدم الـmixin ده: بتحتفظ بآخر رسالة وبتعرضها فوق **جوّه**
/// الشيت، فوق أي حقل إدخال، ولوحة المفاتيح مش بتوصلها.
mixin SheetErrorHost<T extends StatefulWidget> on State<T> {
  String? _sheetError;

  /// آخر رسالة خطأ معروضة جوّه الشيت (null = مفيش).
  String? get sheetError => _sheetError;

  /// يعرض رسالة في أعلى الشيت — بيستبدل اللي قبلها.
  void showSheetError(String message) {
    if (!mounted) return;
    setState(() => _sheetError = message);
  }

  /// يقفل رسالة الخطأ.
  void clearSheetError() {
    if (!mounted) return;
    setState(() => _sheetError = null);
  }

  /// الشكل الجاهز: يتنادى في أول عمود الشيت.
  Widget buildSheetError() {
    final String? message = _sheetError;
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppErrorBanner(message: message, onDismiss: clearSheetError),
    );
  }
}
