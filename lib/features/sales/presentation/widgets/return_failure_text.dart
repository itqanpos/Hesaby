// lib/features/sales/presentation/widgets/return_failure_text.dart
//
// نص فشل المرتجع: جدول واحد لكل الشاشات.
//
// كان الجدول جوه ديالوج الإنشاء بس، وزرار «تأكيد المرتجع» في القايمة واللوحة
// بيمسك الخطأ ويكتب «تعذّر تأكيد المرتجع.» ويرميه. النتيجة إن القاعدة تقول
// السبب بالحرف والمستخدم مايشوفهوش — وده مسار فلوس.
//
// القاعدة هنا: أي فشل في مسار فلوس لازم يقول السبب. لو النوع معروف بنقول
// النص العربي المتفق عليه، ولو مش معروف بنقول رسالة القاعدة نفسها.

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/repositories/sales_repository.dart';

/// النص العربي للنوع المعروف من فشل المرتجع.
String returnFailureMessageFor(ReturnFailureType type) {
  switch (type) {
    case ReturnFailureType.network:
      return 'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.';
    case ReturnFailureType.unauthorized:
      return 'انتهت صلاحية الجلسة أو لا تملك صلاحية.';
    case ReturnFailureType.notFound:
      return 'المرتجع أو الفاتورة الأصلية غير موجودة.';
    case ReturnFailureType.saleNotConfirmed:
      return 'لا يمكن إنشاء مرتجع لفاتورة غير مؤكدة.';
    case ReturnFailureType.emptyReturn:
      return 'لا يمكن حفظ مرتجع بدون بنود.';
    case ReturnFailureType.excessiveQuantity:
      // نفس النوع بييجي من فحصين: بند الفاتورة، وسقف المنتج في الشركة.
      // الرسالة لازم تشتغل للحالتين وتقول السبب من غير أرقام خام.
      return 'الكمية المطلوبة أكبر من المتاح للإرجاع لهذا المنتج.';
    case ReturnFailureType.standaloneReturnRequiresCustomer:
      return 'اختر عميلًا للمرتجع المستقل.';
    case ReturnFailureType.refundExceedsCollected:
      return 'قيمة المرتجع أكبر من المدفوع على الفاتورة، ومفيش عميل يتقيّد على رصيده.';
    case ReturnFailureType.creditNoteRequiresCustomer:
      return 'خصم من الرصيد يتطلب عميلًا مسجلًا على الفاتورة.';
    case ReturnFailureType.invalidStatusTransition:
      return 'لا يمكن تعديل المرتجع في حالته الحالية.';
    case ReturnFailureType.immutableConfirmedReturn:
      return 'لا يمكن تعديل مرتجع مؤكد (باستثناء الملاحظات).';
    case ReturnFailureType.referenceNotFound:
      return 'أحد البنود المرجعية غير موجود.';
    case ReturnFailureType.shiftRequired:
      return 'لا يمكن تسجيل حركة كاش بدون وردية مفتوحة. افتح وردية وكمّل.';
    case ReturnFailureType.shiftPreviousDayOpen:
      return 'فيه وردية مفتوحة من يوم سابق. اقفلها الأول (المعدود والفرق).';
    case ReturnFailureType.invalidResponse:
      return 'تعذّر قراءة البيانات. يرجى المحاولة مجددًا.';
    case ReturnFailureType.unknown:
      return 'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.';
  }
}

/// النص اللي يتقال للمستخدم عن فشل المرتجع.
///
/// **قاعدة:** مفيش نص قاعدة خام على الشاشة. المستخدم بيشوف عربي مفهوم،
/// والتفصيل الكامل بيروح للوج (`AppLogger`) عشان إحنا نشوف الحقيقة.
String returnFailureText(Object error) {
  if (error is ReturnException) {
    return returnFailureMessageFor(error.type);
  }
  return returnFailureMessageFor(ReturnFailureType.unknown);
}

/// رسالة القاعدة/الشبكة كما هي — **للمطورين بس** (اللوج). متتعرضش للمستخدم.
String? serverDetail(Object? error) {
  final String? raw;
  if (error is PostgrestException) {
    raw = error.message;
  } else if (error is String) {
    raw = error;
  } else {
    raw = null;
  }
  if (raw == null) {
    return null;
  }
  final String line = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (line.isEmpty) {
    return null;
  }
  return line.length > 200 ? '${line.substring(0, 200)}…' : line;
}
