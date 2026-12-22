// lib/features/sales/domain/sales_kpi_error.dart

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, PostgrestException;

/// سبب فشل كارت في شاشة الفواتير، بكلمة واحدة تتعرض للمستخدم.
///
/// الفكرة: «تعذّر التحميل» مش بتقول حاجة، والـconsole مش مع حد في المحل.
/// الكارت بيقول السبب في كلمتين، والسطر الكامل (الرسالة الأصلية + الوقت +
/// رقم المحاولة) بيتكتب في اللوج عشان أي حد يقراه بعدين.
enum SalesKpiErrorKind {
  /// الاستعلام عدّى الوقت المسموح.
  timeout,

  /// صلاحيات: المستخدم مش عضو، أو الدالة مش متاحة له.
  forbidden,

  /// الشبكة: انقطاع أو تعذّر الوصول للسيرفر.
  network,

  /// أي سبب تاني — الرسالة الأصلية في اللوج.
  unknown,
}

/// غلاف حول خطأ الكارت، فيه السبب والنص الأصلي.
class SalesKpiError implements Exception {
  const SalesKpiError({
    required this.kind,
    required this.raw,
    required this.at,
    required this.attempt,
  });

  final SalesKpiErrorKind kind;
  final String raw;
  final DateTime at;

  /// رقم المحاولة المتتالية اللي فشلت (1 = أول فشل من آخر تحميل ناجح).
  final int attempt;

  /// كلمتين تتعرض في الكارت.
  String get label => switch (kind) {
        SalesKpiErrorKind.timeout => 'انتهت المدة',
        SalesKpiErrorKind.forbidden => 'مش مسموح',
        SalesKpiErrorKind.network => 'الشبكة',
        SalesKpiErrorKind.unknown => 'خطأ',
      };

  /// سطر اللوج: وقت + محاولة + سبب + الرسالة الأصلية.
  String get logLine =>
      'at=${at.toIso8601String()} attempt=$attempt kind=${kind.name} raw=$raw';

  @override
  String toString() => 'SalesKpiError(${kind.name}): $raw';
}

/// يحوّل أي خطأ لسبب معروف. مفيش dart:io هنا — التطبيق بيشتغل على الويب كمان.
SalesKpiError classifySalesKpiError(Object error, {required int attempt}) {
  final String message = error.toString();
  final String type = error.runtimeType.toString();
  final String lower = message.toLowerCase();

  SalesKpiErrorKind kind = SalesKpiErrorKind.unknown;

  if (error is TimeoutException) {
    kind = SalesKpiErrorKind.timeout;
  } else if (error is AuthException) {
    kind = SalesKpiErrorKind.forbidden;
  } else if (error is PostgrestException) {
    final String code = error.code ?? '';
    if (code == '42501') {
      kind = SalesKpiErrorKind.forbidden;
    } else if (code == '57014' || lower.contains('timeout')) {
      kind = SalesKpiErrorKind.timeout;
    } else if (lower.contains('permission') || lower.contains('not a member')) {
      kind = SalesKpiErrorKind.forbidden;
    }
  } else if (type.contains('SocketException') ||
      type.contains('ClientException') ||
      lower.contains('failed host lookup') ||
      lower.contains('xmlhttprequest error') ||
      lower.contains('connection closed') ||
      lower.contains('network')) {
    kind = SalesKpiErrorKind.network;
  } else if (lower.contains('timeout') || lower.contains('timed out')) {
    kind = SalesKpiErrorKind.timeout;
  }

  return SalesKpiError(
    kind: kind,
    raw: message,
    at: DateTime.now(),
    attempt: attempt,
  );
}
