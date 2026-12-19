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
    final String? hint = error.hint;
    if (hint == null || !hint.startsWith('PLAN_LIMIT:')) return null;
    final String kind = hint.substring('PLAN_LIMIT:'.length).trim();
    final String message = error.message.trim();
    return PlanLimitError(
      kind: kind,
      message: message.isEmpty
          ? 'وصلت للحد الأقصى في باقتك — احذف عناصر أو رقّي الباقة.'
          : message,
    );
  }
}
