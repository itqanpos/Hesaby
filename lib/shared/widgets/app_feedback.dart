// lib/shared/widgets/app_feedback.dart

import 'dart:async';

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

/// نوع الرسالة اللي بتظهر فوق: كل نوع ليه أيقونته ولونه من توكنات التطبيق.
enum AppMessageKind { success, info, warning, error }

Color _messageBackground(AppMessageKind kind, ColorScheme scheme) {
  switch (kind) {
    case AppMessageKind.success:
      return AppColors.success;
    case AppMessageKind.warning:
      return AppColors.warning;
    case AppMessageKind.info:
      return AppColors.info;
    case AppMessageKind.error:
      return scheme.error;
  }
}

Color _messageForeground(AppMessageKind kind, ColorScheme scheme) {
  return kind == AppMessageKind.error ? scheme.onError : AppColors.onBrand;
}

IconData _messageIcon(AppMessageKind kind) {
  switch (kind) {
    case AppMessageKind.success:
      return Icons.check_circle_outline;
    case AppMessageKind.warning:
      return Icons.warning_amber_rounded;
    case AppMessageKind.info:
      return Icons.info_outline;
    case AppMessageKind.error:
      return Icons.error_outline;
  }
}

/// الشكل الواحد لأي رسالة فوق الشاشة: أيقونة + عنوان اختياري + نص + زر إغلاق.
///
/// نفس الشكل بيستخدم في مكانين: البانر اللي فوق الصفحة (`showAppMessage`)،
/// والرسالة اللي جوه شيت/ديالوج (`SheetErrorHost`). الألوان كلها من
/// [AppColors] أو `colorScheme` — مفيش لون جديد.
class AppMessageBanner extends StatelessWidget {
  const AppMessageBanner({
    super.key,
    required this.message,
    this.title,
    this.kind = AppMessageKind.info,
    this.onDismiss,
  });

  final String message;
  final String? title;
  final AppMessageKind kind;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color background = _messageBackground(kind, scheme);
    final Color foreground = _messageForeground(kind, scheme);

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.s12,
          AppSpacing.s10,
          AppSpacing.s8,
          AppSpacing.s10,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(_messageIcon(kind), size: 18, color: foreground),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (title != null)
                    Text(
                      title!,
                      style: TextStyle(
                        color: foreground,
                        fontSize: AppFontSize.f13,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  Text(
                    message,
                    style: TextStyle(
                      color: foreground,
                      fontSize: AppFontSize.f13,
                      height: 1.35,
                      fontWeight: title == null ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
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
                    padding: const EdgeInsets.all(AppSpacing.s4),
                    child: Icon(Icons.close, size: 16, color: foreground),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// مؤقت إخفاء آخر رسالة غير خطأ — رسالة جديدة بتلغي مؤقت اللي قبلها.
Timer? _appMessageTimer;

/// يعرض رسالة فوق الشاشة (تحت الهيدر) عبر `MaterialBanner`.
///
/// البانر جزء من تخطيط الصفحة: بياخد مكانه في أعلى جسم الصفحة فبيدفع المحتوى
/// تحته، يعني مستحيل يغطي خانة إدخال أو زر. الرسائل غير الخطأ بتختفي لوحدها
/// بعد [duration] (افتراضي 3 ثواني)، والأخطاء بتفضل لحد «إغلاق».
void showAppMessage(
  BuildContext context,
  String message, {
  String? title,
  AppMessageKind kind = AppMessageKind.info,
  Duration duration = const Duration(seconds: 3),
}) {
  showAppMessageWith(
    ScaffoldMessenger.of(context),
    Theme.of(context).colorScheme,
    message,
    title: title,
    kind: kind,
    duration: duration,
  );
}

/// نفس [showAppMessage] بس لما الـmessenger والألوان يكونوا متمسكين قبل await.
void showAppMessageWith(
  ScaffoldMessengerState messenger,
  ColorScheme scheme,
  String message, {
  String? title,
  AppMessageKind kind = AppMessageKind.info,
  Duration duration = const Duration(seconds: 3),
}) {
  final bool isError = kind == AppMessageKind.error;
  final Color foreground = _messageForeground(kind, scheme);

  _appMessageTimer?.cancel();
  _appMessageTimer = null;

  messenger
    ..hideCurrentMaterialBanner()
    ..showMaterialBanner(
      MaterialBanner(
        backgroundColor: _messageBackground(kind, scheme),
        surfaceTintColor: AppColors.transparent,
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.s16,
          AppSpacing.s10,
          AppSpacing.s8,
          AppSpacing.s10,
        ),
        leading: Icon(_messageIcon(kind), color: foreground),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (title != null)
              Text(
                title,
                style: TextStyle(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
            Text(
              message,
              style: TextStyle(color: foreground, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        actions: <Widget>[
          if (isError)
            TextButton(
              onPressed: messenger.hideCurrentMaterialBanner,
              style: TextButton.styleFrom(foregroundColor: foreground),
              child: const Text('إغلاق'),
            )
          else
            IconButton(
              onPressed: messenger.hideCurrentMaterialBanner,
              tooltip: 'إغلاق',
              icon: Icon(Icons.close, color: foreground, size: 18),
            ),
        ],
      ),
    );

  if (!isError) {
    _appMessageTimer = Timer(duration, () {
      messenger.hideCurrentMaterialBanner();
    });
  }
}

/// مكان خطأ موحّد لأي شيت أو ديالوج.
///
/// البانر العلوي بتاع [showAppError] بيطلع في أعلى الصفحة، ولما يكون فيه شيت
/// مفتوح بيبقى **ورا** حاجزه. الشيتات اللي بتطلع أخطاء (زي شيت الوحدات في
/// نقطة البيع) بتستخدم الـmixin ده: بتحتفظ بآخر رسالة وبتعرضها فوق **جوّه**
/// الشيت، فوق أي حقل إدخال، ولوحة المفاتيح مش بتوصلها.
mixin SheetErrorHost<T extends StatefulWidget> on State<T> {
  String? _sheetMessage;
  String? _sheetTitle;
  AppMessageKind _sheetKind = AppMessageKind.error;
  Timer? _sheetTimer;

  /// آخر رسالة معروضة جوّه الشيت (null = مفيش).
  String? get sheetError => _sheetMessage;

  /// يعرض رسالة خطأ في أعلى الشيت — بيستبدل اللي قبلها.
  void showSheetError(String message) {
    showSheetMessage(message, kind: AppMessageKind.error);
  }

  /// يعرض أي نوع رسالة في أعلى الشيت/الديالوج.
  ///
  /// البانر بتاع الصفحة (`showAppMessage`) بيطلع في أعلى الصفحة، ولما يكون
  /// فيه شيت أو ديالوج مفتوح بيبقى وراه، فالشيتات بتعرض رسايلها جواها.
  /// الرسائل غير الخطأ بتختفي لوحدها بعد 3 ثواني.
  void showSheetMessage(
    String message, {
    AppMessageKind kind = AppMessageKind.info,
    String? title,
  }) {
    if (!mounted) return;
    _sheetTimer?.cancel();
    _sheetTimer = null;
    setState(() {
      _sheetMessage = message;
      _sheetTitle = title;
      _sheetKind = kind;
    });
    if (kind != AppMessageKind.error) {
      _sheetTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) clearSheetError();
      });
    }
  }

  /// يقفل الرسالة.
  void clearSheetError() {
    if (!mounted) return;
    _sheetTimer?.cancel();
    _sheetTimer = null;
    setState(() {
      _sheetMessage = null;
      _sheetTitle = null;
    });
  }

  /// الشكل الجاهز: يتنادى في أول عمود الشيت.
  Widget buildSheetError() {
    final String? message = _sheetMessage;
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _sheetKind == AppMessageKind.error
          ? AppErrorBanner(message: message, onDismiss: clearSheetError)
          : AppMessageBanner(
              message: message,
              title: _sheetTitle,
              kind: _sheetKind,
              onDismiss: clearSheetError,
            ),
    );
  }

  @override
  void dispose() {
    _sheetTimer?.cancel();
    super.dispose();
  }
}
