// lib/features/purchases/domain/entities/invoice_scan.dart
//
// نتيجة قراءة فاتورة من صورة — بيانات + ثقة لكل حقل.
//
// القاعدة: أي قراءة آلية بتتحوّل لمسودة، والحقل اللي ثقته واطية بيتعلّم
// «راجعني». مفيش ترحيل مباشر لفاتورة شراء على أرقام مقروءة آليًا.

import 'package:equatable/equatable.dart';

/// قيمة حقل مع ثقتها (0 = مش متأكد، 1 = متأكد).
class ScannedField<T extends Object> extends Equatable {
  const ScannedField({required this.value, required this.confidence});

  /// حقل فاضي: المحرك مردّش قيمة.
  const ScannedField.empty()
      : value = null,
        confidence = 0;

  final T? value;
  final double confidence;

  bool get hasValue => value != null;
  bool get needsReview => !hasValue || confidence < ScannedInvoice.reviewBelow;

  @override
  List<Object?> get props => <Object?>[value, confidence];
}

/// سطر صنف كما اتقرأ من الصورة.
class ScannedLine extends Equatable {
  const ScannedLine({
    required this.name,
    required this.quantity,
    required this.unitCost,
    required this.confidence,
  });

  /// الاسم كما هو مكتوب على الفاتورة (مش مطبّع).
  final String name;
  final double quantity;
  final double unitCost;
  final double confidence;

  /// إجمالي السطر محسوب، مش مقروء — القراءة بتغلط في الأرقام أكتر من الضرب.
  double get lineTotal => quantity * unitCost;

  bool get needsReview => confidence < ScannedInvoice.reviewBelow;

  @override
  List<Object?> get props => <Object?>[name, quantity, unitCost, confidence];
}

/// فاتورة مقروءة من صورة.
class ScannedInvoice extends Equatable {
  const ScannedInvoice({
    required this.supplierName,
    required this.invoiceNumber,
    required this.date,
    required this.lines,
    required this.printedTotal,
    required this.printedTax,
    required this.printedDiscount,
  });

  /// أقل من كده الحقل بيتعلّم «راجعني».
  static const double reviewBelow = 0.85;

  /// قراءة فاشلة/فاضية: كل الحقول فاضية ومفيش سطور.
  ///
  /// الشاشة بتفتح بيها لما المحرك مايردّش أصلًا، عشان المستخدم يكمّل بإيده
  /// بدل ما يتقفل قدامه.
  const ScannedInvoice.empty()
      : supplierName = const ScannedField<String>.empty(),
        invoiceNumber = const ScannedField<String>.empty(),
        date = const ScannedField<DateTime>.empty(),
        lines = const <ScannedLine>[],
        printedTotal = const ScannedField<double>.empty(),
        printedTax = const ScannedField<double>.empty(),
        printedDiscount = const ScannedField<double>.empty();

  final ScannedField<String> supplierName;
  final ScannedField<String> invoiceNumber;
  final ScannedField<DateTime> date;
  final List<ScannedLine> lines;
  final ScannedField<double> printedTotal;
  final ScannedField<double> printedTax;

  /// الخصم المطبوع على الفاتورة. فاتورة المورد كتير بتكون فيها خصم، ولو
  /// ماعرفناهوش مجموع السطور عمره ما هيطابق الإجمالي المطبوع.
  final ScannedField<double> printedDiscount;

  /// مجموع السطور — للتقريب من الإجمالي المطبوع.
  double get computedTotal =>
      lines.fold<double>(0, (double sum, ScannedLine l) => sum + l.lineTotal);

  /// كل السطور اللي محتاجة مراجعة.
  List<ScannedLine> get linesToReview =>
      lines.where((ScannedLine l) => l.needsReview).toList(growable: false);

  /// قراءة فاضية: مفيش ولا سطر ولا حتى رقم فاتورة.
  bool get isEmpty =>
      lines.isEmpty &&
      !supplierName.hasValue &&
      !invoiceNumber.hasValue &&
      !date.hasValue &&
      !printedTotal.hasValue;

  @override
  List<Object?> get props =>
      <Object?>[
    supplierName,
    invoiceNumber,
    date,
    lines,
    printedTotal,
    printedTax,
    printedDiscount,
  ];
}
