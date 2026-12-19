// lib/features/product_import/data/import_error_text.dart

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// سقف الباقة: السيرفر بيرفض الإدخال بتريجر `guard_plan_limit` وبيرفع رسالة
/// عربية كاملة (الحد كام، إنت واصل كام، وباقة إيه ترفعك) وبتحط علامة
/// `PLAN_LIMIT:<kind>` في الـhint. الرسالة دي جاهزة للعرض زي ما هي — اللي
/// كان ناقص إن حد يقراها بدل ما يحوّلها لـ«خطأ من السيرفر».
class PlanLimitError {
  const PlanLimitError({required this.kind, required this.message});

  /// `products` / `users` / `branches` / `reps` / `devices`.
  final String kind;

  /// نص الرفض من السيرفر، جاهز للعرض.
  final String message;

  /// بيقرا خطأ سيرفر ويرجّع تفاصيل سقف الباقة، أو `null` لو الخطأ مش سقف.
  static PlanLimitError? from(Object? error) {
    if (error is! PostgrestException) return null;

    // العلامة ممكن توصل في `hint` (زي ما التريجر بيرفعها) أو في `details`.
    final String hint = (error.hint ?? '').trim();
    final String details = (error.details ?? '').toString().trim();
    final String message = error.message.trim();
    final String haystack = '$hint\n$details\n$message';

    String? kind;
    if (hint.startsWith('PLAN_LIMIT:')) {
      kind = hint.substring('PLAN_LIMIT:'.length).trim();
    } else if (haystack.contains('PLAN_LIMIT:')) {
      final int at = haystack.indexOf('PLAN_LIMIT:');
      kind = haystack
          .substring(at + 'PLAN_LIMIT:'.length)
          .split(RegExp(r'[^a-z_]'))
          .first
          .trim();
    } else if (error.code == '23514' && message.contains('باقة')) {
      // نفس القيد من غير العلامة: النص العربي بيقول «باقة».
      kind = 'products';
    }
    if (kind == null) return null;

    // النص العربي الجاهز من السيرفر هو الأفضل. لو مش راجع، بنقول الرسالة
    // العامة والواجهة بتضيف الأرقام اللي عندها من الفحص المسبق.
    final String text = message.isEmpty || message.contains('check constraint')
        ? 'وصلت للحد الأقصى في باقتك — احذف عناصر أو رقّي الباقة.'
        : message;
    return PlanLimitError(kind: kind, message: text);
  }
}
