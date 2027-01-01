// lib/features/sales/domain/sale_failure_guidance.dart
//
// ليه البيعة اللي في الطابور اترفضت، وبيعمل إيه عشان تترفع.
//
// محمد قرر (١ يناير): البيعة المرفوضة تفضل في «عمليات معلّقة» — **وتترفع على
// السيرفر بعد كده**، مش تتشال. عشان المسار ده يبقى واضح، الشاشة لازم تقول
// السبب بلغة المستخدم وخطوة الإصلاح، مش نص الـPostgres الخام.
//
// التصنيف هنا من نص الخطأ المحفوظ في العملية (الطابور بيخزّن رسالة الخطأ كنص،
// مش ككائن Postgrest)، وبنفس كلمات `classifySalePostgrest` في
// `sales_repository_impl.dart` عشان السبب اللي بيتعرض هو نفسه اللي الكاشير
// شافه وقت البيع.

/// سبب الرفض + اللي يتعمل.
class SaleFailureGuidance {
  const SaleFailureGuidance({
    required this.title,
    required this.hint,
    this.known = true,
  });

  /// سطر واحد بلغة المستخدم: «الكمية مش كافية في المخزون».
  final String title;

  /// خطوة الإصلاح: «راجع رصيد الصنف، وبعدها اضغط إعادة المحاولة».
  final String hint;

  /// false لما النص مش مفهوم: الشاشة بتعرض النص الأصلي كمان.
  final bool known;
}

/// تصنيف نص خطأ محفوظ في الطابور.
SaleFailureGuidance saleFailureGuidance(String? rawError) {
  final String raw = (rawError ?? '').trim();
  if (raw.isEmpty) return _unknown('');
  final String text = raw.toLowerCase();

  if (text.contains('insufficient custody stock') ||
      text.contains('insufficient stock')) {
    return const SaleFailureGuidance(
      title: 'الكمية مش كافية في المخزون',
      hint: 'راجع رصيد الصنف في الفرع (أو استلم البضاعة)، وبعدها اضغط '
          '«إعادة المحاولة» — البيعة هتترفع زي ما هي.',
    );
  }

  if (text.contains('shift')) {
    return const SaleFailureGuidance(
      title: 'مفيش وردية مفتوحة',
      hint: 'افتح وردية، وبعدها اضغط «إعادة المحاولة».',
    );
  }

  if (text.contains('permission denied') ||
      text.contains('row level security') ||
      text.contains('jwt') ||
      text.contains('42501')) {
    return const SaleFailureGuidance(
      title: 'مش مسموح لك تسجّل البيعة دي',
      hint: 'راجع صلاحيتك مع مسؤول الشركة، وبعدها أعد المحاولة.',
    );
  }

  if (text.contains('sale_items_product_company_fk') ||
      text.contains('product') && text.contains('foreign key') ||
      text.contains('sale_items_unit_company_fk') ||
      text.contains('unit') && text.contains('foreign key')) {
    return const SaleFailureGuidance(
      title: 'الصنف أو الوحدة اتشالوا من النظام',
      hint: 'البيعة دي مالهاش مسار تلقائي — كلّم الدعم عشان يتسجلوا بشكل صح.',
      known: false,
    );
  }

  if (text.contains('invoice_number')) {
    return const SaleFailureGuidance(
      title: 'رقم الفاتورة اتستخدم قبل كده',
      hint: 'اضغط «إعادة المحاولة» — السيرفر بيدّي رقم جديد في المحاولة الجاية.',
    );
  }

  if (text.contains('socket') ||
      text.contains('timeout') ||
      text.contains('timed out') ||
      text.contains('connection') ||
      text.contains('network')) {
    return const SaleFailureGuidance(
      title: 'الشبكة قطعت أثناء الإرسال',
      hint: 'البيعة محفوظة على الجهاز. جرّب «إعادة المحاولة» لما النت يرجع.',
    );
  }

  return _unknown(raw);
}

SaleFailureGuidance _unknown(String raw) => SaleFailureGuidance(
      title: 'السيرفر رفض البيعة',
      hint: 'البيعة محفوظة على الجهاز. ابعت التفاصيل دي للدعم عشان يترفعوا:',
      known: false,
    );
