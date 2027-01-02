// lib/features/purchases/presentation/pages/purchase_scan_draft_page.dart
//
// شاشة المسودة اللي بتطلع من صورة فاتورة — جدول بأعمدة وخلايا تتعدل على طول.
//
// القاعدة اللي بتحكم الشاشة: أي قراءة آلية مسودة. الصورة معروضة فوق عشان
// المستخدم يقارن، وأي حقل مش متأكد منه بيتعلّم «راجعني» جوه الخلية نفسها.
// مفيش تأكيد ولا حركة مخزون ولا قيد قبل ما المستخدم يدوس تأكيد.
//
// «راجعني» مش بس من ثقة الموديل: ثقة Gemini بترجع 0.95–1.0 دايمًا، فالشاشة
// بتضيف فحوصاتها — صنف مش متطابق، حقل فاضي، ومجموع السطور مش مطابق
// للإجمالي المطبوع.


import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/arabic_search.dart';
import '../../../../core/utils/formatters.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/pages/product_form_page.dart';
import '../../domain/entities/invoice_scan.dart';
import '../../domain/services/product_match.dart';
import '../../../../core/money/latin_digits_formatter.dart';

/// اللي الشاشة بترجّعه للفورم لما المستخدم يحفظ مسودة أو يأكد.
class ScannedPurchaseDraft {
  const ScannedPurchaseDraft({
    required this.supplierName,
    required this.invoiceNumber,
    required this.date,
    required this.lines,
  });

  final String supplierName;
  final String? invoiceNumber;
  final DateTime date;
  final List<ScannedDraftLine> lines;

  double get subtotal =>
      lines.fold<double>(0, (double sum, ScannedDraftLine l) => sum + l.lineTotal);
}

class ScannedDraftLine {
  const ScannedDraftLine({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitCost,
  });

  final String productId;
  final String productName;
  final double quantity;
  final double unitCost;

  double get lineTotal => quantity * unitCost;
}

class PurchaseScanDraftPage extends StatefulWidget {
  const PurchaseScanDraftPage({
    required this.scanned,
    required this.imageBytes,
    required this.catalog,
    this.readFailure = false,
    super.key,
  });

  final ScannedInvoice scanned;
  final List<Product> catalog;

  /// صورة الفاتورة كما التقطها المستخدم.
  final List<int> imageBytes;

  /// القراءة نفسها فشلت — الشاشة بتفتح على الرسالة الهادية والحقول فاضية.
  final bool readFailure;

  /// مفتاح نتيجة الصفحة لما المستخدم يدوس «جرّب تاني» — التدفق بيقرا نفس
  /// الصورة تاني بدل ما يرجّعه لاختيار صورة جديدة.
  static const String retryKey = 'retry';

  @override
  State<PurchaseScanDraftPage> createState() => _PurchaseScanDraftPageState();
}

/// خلية قابلة للتعديل — واحدة بس مفتوحة في الوقت الواحد.
enum _EditField { quantity, unitCost }

class _LineState {
  _LineState({required this.scanned, required this.catalog}) {
    matches = scanned == null
        ? const <ProductMatch>[]
        : matchScannedLine(
            scannedName: scanned!.name,
            catalog: catalog,
            unitCost: scanned!.unitCost,
          );
    chosen = matches.isEmpty ? null : matches.first.product;
  }

  final ScannedLine? scanned;
  final List<Product> catalog;

  late final List<ProductMatch> matches;
  Product? chosen;

  double quantity = 0;
  double unitCost = 0;

  double get lineTotal => quantity * unitCost;

  bool get nameNeedsReview => chosen == null;

  bool get qtyNeedsReview => scanned == null || scanned!.confidence < ScannedInvoice.reviewBelow;

  bool get costNeedsReview => scanned == null || scanned!.confidence < ScannedInvoice.reviewBelow;

  bool get needsReview => nameNeedsReview || qtyNeedsReview || costNeedsReview;

  /// السعر المسجّل على الصنف في التطبيق (`products.cost_price`).
  /// `null` يعني صنف مش مربوط أو سعر مسجّل صفر — مفيش مقارنة.
  double? get recordedCost {
    final Product? product = chosen;
    if (product == null) return null;
    final double recorded = product.costPrice;
    return recorded > 0 ? recorded : null;
  }

  /// الفرق بين سعر الفاتورة والسعر المسجّل. `null` = مفيش فرق أو مفيش مقارنة.
  double? get priceChange {
    final double? recorded = recordedCost;
    if (recorded == null || unitCost <= 0) return null;
    final double diff = unitCost - recorded;
    return diff.abs() < 0.005 ? null : diff;
  }

  static String fmt(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(2);
  }
}

class _PurchaseScanDraftPageState extends State<PurchaseScanDraftPage> {
  late final TextEditingController _supplier;
  late final TextEditingController _invoiceNumber;
  late final TextEditingController _cellInput;
  late DateTime _date;
  late final List<_LineState> _lines;

  _EditField? _editingField;
  int? _editingLine;

  @override
  void initState() {
    super.initState();
    final ScannedInvoice s = widget.scanned;
    _supplier = TextEditingController(text: s.supplierName.value ?? '');
    _invoiceNumber = TextEditingController(text: s.invoiceNumber.value ?? '');
    _cellInput = TextEditingController();
    _date = s.date.value ?? DateTime.now();
    _lines = s.lines.map((ScannedLine l) {
      final _LineState line = _LineState(scanned: l, catalog: widget.catalog);
      line.quantity = l.quantity;
      line.unitCost = l.unitCost;
      return line;
    }).toList();
  }

  @override
  void dispose() {
    _supplier.dispose();
    _invoiceNumber.dispose();
    _cellInput.dispose();
    super.dispose();
  }

  double get _total =>
      _lines.fold<double>(0, (double sum, _LineState l) => sum + l.lineTotal);

  /// الخصم المطبوع على الفاتورة (0 لو مفيش).
  double get _discount => widget.scanned.printedDiscount.value ?? 0;

  /// الإجمالي بعد الخصم وقبل الضريبة.
  double get _netBeforeTax => _total - _discount;

  /// الإجمالي اللي المفروض يطابق المطبوع: السطور − الخصم + الضريبة.
  double get _netTotal => _netBeforeTax + (widget.scanned.printedTax.value ?? 0);

  /// مجموع السطور مش مطابق للإجمالي المطبوع — دليل قوي إن فيه قراءة غلط
  /// حتى لو الموديل قال إنه واثق.
  ///
  /// المقارنة بالصافي (بعد الخصم والضريبة) مش بمجموع السطور، عشان فاتورة
  /// فيها خصم ما تطلعش «مش مطابق» وهي سليمة.
  bool get _totalsDisagree {
    final double? printed = widget.scanned.printedTotal.value;
    if (printed == null || printed <= 0) return false;
    // المقارنة محتاجة الخصم والضريبة مقروءين. واحد فيهم مش مقروء = الفرق
    // ممكن يكون هو هو، فمش من حقنا نقول «مش مطابق».
    if (!_discountReadable || !_taxReadable) return false;
    return (_netTotal - printed).abs() > 0.01;
  }

  /// الخصم المطبوع اتقرا فعلًا (حتى لو صفر).
  bool get _discountReadable => widget.scanned.printedDiscount.value != null;

  /// الضريبة المطبوعة اتقرأت فعلًا (حتى لو صفر).
  bool get _taxReadable => widget.scanned.printedTax.value != null;

  /// المطبوع مختلف عن مجموع السطور، والخصم/الضريبة **مش مقروءين**.
  ///
  /// هنا الفرق ممكن يكون خصم أو ضريبة الموديل ما قراهومش. مش بنطلع بانر
  /// «مش مطابق» (ده ادعاء مش مثبت)، بس بنعلّم الخانتين «راجعني» عشان
  /// المستخدم يبص على الفاتورة ويكتبهم.
  bool get _totalsUnverifiable {
    final double? printed = widget.scanned.printedTotal.value;
    if (printed == null || printed <= 0) return false;
    if (_discountReadable && _taxReadable) return false;
    return (_total - printed).abs() > 0.01;
  }

  bool get _hasReview => _lines.any((_LineState l) => l.needsReview) ||
      widget.scanned.supplierName.needsReview ||
      _totalsDisagree ||
      _totalsUnverifiable;

  int get _reviewCount =>
      _lines.where((_LineState l) => l.needsReview).length +
      (_totalsDisagree ? 1 : 0) +
      (_totalsUnverifiable ? 1 : 0);

  /// سطور مش مربوطة بصنف في المخزن — دي مش بتتحفظ أصلًا.
  int get _unlinkedCount =>
      _lines.where((_LineState l) => l.chosen == null).length;

  void _startEdit(int index, _EditField field) {
    final _LineState line = _lines[index];
    setState(() {
      _editingLine = index;
      _editingField = field;
      _cellInput.text = _LineState.fmt(
        field == _EditField.quantity ? line.quantity : line.unitCost,
      );
      _cellInput.selection =
          TextSelection(baseOffset: 0, extentOffset: _cellInput.text.length);
    });
  }

  void _commitEdit() {
    if (_editingLine == null || _editingField == null) return;
    final double? value = double.tryParse(_cellInput.text.trim());
    setState(() {
      if (value != null && value >= 0) {
        final _LineState line = _lines[_editingLine!];
        if (_editingField == _EditField.quantity) {
          line.quantity = value;
        } else {
          line.unitCost = value;
        }
      }
      _editingLine = null;
      _editingField = null;
    });
    FocusScope.of(context).unfocus();
  }

  /// قبل التأكيد: لو فيه أسعار اتغيرت عن المسجّل على الصنف، نعرضها له الأول
  /// ويعتمدها — التأكيد هو اللي بيكتب سعر التكلفة الجديد.
  Future<void> _confirmPurchase() async {
    final List<_LineState> changed = _lines
        .where((_LineState l) => l.priceChange != null)
        .toList(growable: false);
    if (changed.isNotEmpty) {
      final bool? approved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (BuildContext context) => PurchasePriceChangesSheet(
          changes: <PriceChangeRow>[
            for (final _LineState line in changed)
              PriceChangeRow(
                name: line.chosen?.name ?? '',
                recorded: line.recordedCost!,
                invoicePrice: line.unitCost,
              ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
    }
    _save(confirm: true);
  }

  void _save({required bool confirm}) {
    final ScannedPurchaseDraft draft = ScannedPurchaseDraft(
      supplierName: _supplier.text.trim(),
      invoiceNumber: _invoiceNumber.text.trim().isEmpty
          ? null
          : _invoiceNumber.text.trim(),
      date: _date,
      lines: _lines
          .where((_LineState l) => l.chosen != null && l.quantity > 0)
          .map(
            (_LineState l) => ScannedDraftLine(
              productId: l.chosen!.id,
              productName: l.chosen!.name,
              quantity: l.quantity,
              unitCost: l.unitCost,
            ),
          )
          .toList(growable: false),
    );
    Navigator.of(context).pop(<String, Object?>{
      'draft': draft,
      'confirmed': confirm,
    });
  }

  Future<void> _pickProduct(int index) async {
    final _LineState line = _lines[index];
    final Product? picked = await showModalBottomSheet<Product>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext context) => _ProductPicker(
        title: line.scanned?.name ?? 'اختيار صنف',
        matches: line.matches,
        catalog: widget.catalog,
      ),
    );
    if (picked != null && mounted) {
      setState(() => line.chosen = picked);
    }
  }

  /// «أضف الصنف»: بيفتح شاشة إضافة صنف مليانة بالاسم والسعر اللي اتقراوا،
  /// وبعد الحفظ بيربط السطر بالصنف الجديد على طول.
  ///
  /// ملاحظة: القراءة مابترجّعش وحدة، فحقل الوحدة بيفضل للمستخدم في الشاشة.
  Future<void> _addProductForLine(int index) async {
    final _LineState line = _lines[index];
    Product? created;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext _) => ProductFormPage(
          initialName: line.scanned?.name,
          initialCostPrice: line.scanned?.unitCost ?? line.unitCost,
          onSaved: (Product product) => created = product,
        ),
      ),
    );
    if (created == null || !mounted) return;
    setState(() => line.chosen = created);
  }

  /// «امسح السطر» — المخرج لما الصنف مش موجود ومش عايز تضيفه.
  void _removeLine(int index) {
    setState(() {
      _lines.removeAt(index);
      if (_editingLine == index) {
        _editingLine = null;
        _editingField = null;
      } else if (_editingLine != null && _editingLine! > index) {
        _editingLine = _editingLine! - 1;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('فاتورة شراء'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
            child: Center(
              child: _Flag(
                text: 'مسودة',
                color: scheme.onSurfaceVariant,
                fill: scheme.surfaceContainerHighest,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s16,
          AppSpacing.s12,
          AppSpacing.s16,
          AppSpacing.s16,
        ),
        children: <Widget>[
          if (widget.readFailure)
            _CalmFailure(
              onRetry: () => Navigator.of(context)
                  .pop(<String, Object?>{PurchaseScanDraftPage.retryKey: true}),
            )
          else ...<Widget>[
            // صورة الفاتورة فوق السطور: المستخدم بيقارن اللي اتقرا باللي
            // مكتوب في الصورة قبل ما يأكد. دوس عليها تكبر.
            _ReceiptImage(bytes: widget.imageBytes),
            const SizedBox(height: AppSpacing.s12),
            _HeaderFields(
              supplier: _supplier,
              invoiceNumber: _invoiceNumber,
              date: _date,
              supplierNeedsReview: widget.scanned.supplierName.needsReview,
              numberNeedsReview: widget.scanned.invoiceNumber.needsReview,
              dateNeedsReview: widget.scanned.date.needsReview,
              onPickDate: () async {
                final DateTime? picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (picked != null && mounted) setState(() => _date = picked);
              },
            ),
            const SizedBox(height: AppSpacing.s16),
            _ItemsHeader(count: _lines.length, reviewCount: _reviewCount),
            const SizedBox(height: AppSpacing.s6),
            _ItemsTable(
              lines: _lines,
              editingLine: _editingLine,
              editingField: _editingField,
              cellInput: _cellInput,
              onPickProduct: _pickProduct,
              onAddProduct: _addProductForLine,
              onRemoveLine: _removeLine,
              onStartEdit: _startEdit,
              onCommitEdit: _commitEdit,
            ),
            if (_unlinkedCount > 0) ...<Widget>[
              const SizedBox(height: AppSpacing.s8),
              _UnlinkedNote(count: _unlinkedCount),
            ],
            const SizedBox(height: AppSpacing.s12),
            _Totals(
              subtotal: _total,
              discount: _discount,
              tax: widget.scanned.printedTax.value,
              total: _netTotal,
              mismatch: _totalsDisagree,
              unverified: _totalsUnverifiable,
              discountReadable: _discountReadable,
              taxReadable: _taxReadable,
            ),
            const SizedBox(height: AppSpacing.s20),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.s16,
            AppSpacing.s8,
            AppSpacing.s16,
            AppSpacing.s12,
          ),
          child: widget.readFailure
              ? FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('إدخال يدوي'),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (_unlinkedCount > 0) ...<Widget>[
                      Row(
                        children: <Widget>[
                          const Icon(
                            Icons.error_outline,
                            size: 16,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: AppSpacing.s6),
                          Expanded(
                            child: Text(
                              'فيه سطور مش مربوطة — اربطها أو امسحها',
                              style: TextStyle(
                                fontSize: AppFontSize.f12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.warning,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s8),
                    ],
                    Row(
                  children: <Widget>[
                    Expanded(
                      child: _hasReview
                          ? OutlinedButton(
                              onPressed: _unlinkedCount > 0
                                  ? null
                                  : _confirmPurchase,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                              child: const Text('تأكيد'),
                            )
                          : FilledButton(
                              onPressed: _unlinkedCount > 0
                                  ? null
                                  : _confirmPurchase,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                              child: const Text('تأكيد'),
                            ),
                    ),
                    const SizedBox(width: AppSpacing.s12),
                    Expanded(
                      flex: 2,
                      child: _hasReview
                          ? FilledButton(
                              onPressed: _unlinkedCount > 0
                                  ? null
                                  : () => _save(confirm: false),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                              child: const Text('حفظ كمسودة'),
                            )
                          : OutlinedButton(
                              onPressed: _unlinkedCount > 0
                                  ? null
                                  : () => _save(confirm: false),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                              child: const Text('حفظ كمسودة'),
                            ),
                    ),
                  ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// أجزاء الشاشة
// ---------------------------------------------------------------------------

/// صورة الفاتورة الملتقطة — مصغّرة فوق السطور، وتتكبر بلمسة.
class _ReceiptImage extends StatelessWidget {
  const _ReceiptImage({required this.bytes});

  final List<int> bytes;

  @override
  Widget build(BuildContext context) {
    if (bytes.isEmpty) return const SizedBox.shrink();
    final Uint8List data = Uint8List.fromList(bytes);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.r12),
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext _) => _ReceiptImageViewer(bytes: data),
        ),
      ),
      child: Container(
        height: 220,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppRadius.r12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // الإيصال طويل ورقيق: «contain» بيعرضه كامل صغير بدل ما يقصّه.
            Padding(
              padding: const EdgeInsets.all(AppSpacing.s8),
              child: Image.memory(
                data,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                errorBuilder: (BuildContext _, Object __, StackTrace? ___) =>
                    const SizedBox.shrink(),
              ),
            ),
            PositionedDirectional(
              bottom: AppSpacing.s8,
              start: AppSpacing.s8,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s8,
                  vertical: AppSpacing.s4,
                ),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(AppRadius.r8),
                ),
                child: Text(
                  'صورة الفاتورة — دوس تكبر',
                  style: TextStyle(
                    fontSize: AppFontSize.f12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// عرض الصورة كاملة (زووم بالدبابيس/الماوس).
class _ReceiptImageViewer extends StatelessWidget {
  const _ReceiptImageViewer({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surfaceContainerHighest,
      appBar: AppBar(
        title: const Text('صورة الفاتورة'),
      ),
      body: InteractiveViewer(
        maxScale: 5,
        child: Center(
          child: Image.memory(bytes, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class _Flag extends StatelessWidget {
  const _Flag({required this.text, required this.color, this.fill});

  final String text;
  final Color color;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s6,
        vertical: 1,
      ),
      decoration: BoxDecoration(
        color: fill ?? color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.r8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppFontSize.f9,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _CalmFailure extends StatelessWidget {
  const _CalmFailure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.r12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'مقدرتش أقرا الفاتورة — كمّلها بإيدك',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            'ممكن تكون الصورة مش واضحة، أو خدمة القراءة مشغولة دلوقتي.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: AppSpacing.s18),
              label: const Text('جرّب تاني'),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderFields extends StatelessWidget {
  const _HeaderFields({
    required this.supplier,
    required this.invoiceNumber,
    required this.date,
    required this.supplierNeedsReview,
    required this.numberNeedsReview,
    required this.dateNeedsReview,
    required this.onPickDate,
  });

  final TextEditingController supplier;
  final TextEditingController invoiceNumber;
  final DateTime date;
  final bool supplierNeedsReview;
  final bool numberNeedsReview;
  final bool dateNeedsReview;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        children: <Widget>[
          _LabeledField(
            label: 'المورّد',
            controller: supplier,
            needsReview: supplierNeedsReview,
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          _LabeledField(
            label: 'رقم الفاتورة',
            controller: invoiceNumber,
            needsReview: numberNeedsReview,
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          InkWell(
            onTap: onPickDate,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s12),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 76,
                    child: Text(
                      'التاريخ',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: Text(
                      AppFormatters.date(date),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (dateNeedsReview)
                    _Flag(text: 'راجعني', color: AppColors.warning),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.controller,
    required this.needsReview,
  });

  final String label;
  final TextEditingController controller;
  final bool needsReview;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            // الحقول هنا نص جوه سطر، مش حقول فورم: نشيل خلفية الثيم
            // (filled + ارتفاع 46) عشان السطر يفضل سطر.
            child: Theme(
              data: theme.copyWith(
                inputDecorationTheme: const InputDecorationTheme(
                  filled: false,
                  border: InputBorder.none,
                  isDense: true,
                  isCollapsed: true,
                  constraints: BoxConstraints(minHeight: 0),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              child: TextField(
                controller: controller,
                textAlign: TextAlign.start,
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  filled: false,
                  isDense: true,
                  isCollapsed: true,
                  contentPadding: EdgeInsets.zero,
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          if (needsReview) _Flag(text: 'راجعني', color: AppColors.warning),
        ],
      ),
    );
  }
}

class _ItemsHeader extends StatelessWidget {
  const _ItemsHeader({required this.count, required this.reviewCount});

  final int count;
  final int reviewCount;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Text(
          'الأصناف',
          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(width: AppSpacing.s6),
        Text(
          '$count',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        if (reviewCount > 0)
          _Flag(text: '$reviewCount راجعني', color: AppColors.warning),
      ],
    );
  }
}

class _ItemsTable extends StatelessWidget {
  const _ItemsTable({
    required this.lines,
    required this.editingLine,
    required this.editingField,
    required this.cellInput,
    required this.onPickProduct,
    required this.onAddProduct,
    required this.onRemoveLine,
    required this.onStartEdit,
    required this.onCommitEdit,
  });

  static const double _qtyWidth = 58;
  static const double _costWidth = 78;
  static const double _totalWidth = 86;

  final List<_LineState> lines;
  final int? editingLine;
  final _EditField? editingField;
  final TextEditingController cellInput;
  final void Function(int index) onPickProduct;
  final void Function(int index) onAddProduct;
  final void Function(int index) onRemoveLine;
  final void Function(int index, _EditField field) onStartEdit;
  final VoidCallback onCommitEdit;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextStyle headStyle = TextStyle(
      fontSize: AppFontSize.f10,
      fontWeight: FontWeight.w700,
      color: scheme.onSurfaceVariant,
    );

    Widget head(String text, double? width, {bool center = false}) => SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s6,
              vertical: AppSpacing.s8,
            ),
            child: Text(
              text,
              textAlign: center ? TextAlign.center : TextAlign.start,
              style: headStyle,
            ),
          ),
        );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        children: <Widget>[
          Container(
            color: scheme.surfaceContainerHighest,
            child: Row(
              children: <Widget>[
                Expanded(child: head('الصنف', null)),
                head('الكمية', _qtyWidth, center: true),
                head('سعر التكلفة', _costWidth, center: true),
                head('الإجمالي', _totalWidth, center: true),
              ],
            ),
          ),
          for (int i = 0; i < lines.length; i++) ...<Widget>[
            Divider(height: 1, color: scheme.outlineVariant),
            _TableRow(
              line: lines[i],
              index: i,
              editingField: editingLine == i ? editingField : null,
              cellInput: cellInput,
              qtyWidth: _qtyWidth,
              costWidth: _costWidth,
              totalWidth: _totalWidth,
              onPickProduct: () => onPickProduct(i),
              onAddProduct: () => onAddProduct(i),
              onRemoveLine: () => onRemoveLine(i),
              onStartEdit: (field) => onStartEdit(i, field),
              onCommitEdit: onCommitEdit,
            ),
          ],
        ],
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.line,
    required this.index,
    required this.editingField,
    required this.cellInput,
    required this.qtyWidth,
    required this.costWidth,
    required this.totalWidth,
    required this.onPickProduct,
    required this.onAddProduct,
    required this.onRemoveLine,
    required this.onStartEdit,
    required this.onCommitEdit,
  });

  final _LineState line;
  final int index;
  final _EditField? editingField;
  final TextEditingController cellInput;
  final double qtyWidth;
  final double costWidth;
  final double totalWidth;
  final VoidCallback onPickProduct;
  final VoidCallback onAddProduct;
  final VoidCallback onRemoveLine;
  final void Function(_EditField field) onStartEdit;
  final VoidCallback onCommitEdit;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextStyle valueStyle = TextStyle(
      fontSize: AppFontSize.f11,
      fontWeight: FontWeight.w600,
      color: scheme.onSurface,
    );

    final String name = line.chosen?.name ?? line.scanned?.name ?? 'صنف جديد';

    return IntrinsicHeight(
      child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: InkWell(
            onTap: onPickProduct,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s6,
                vertical: AppSpacing.s8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    name,
                    style: valueStyle.copyWith(
                      color: line.nameNeedsReview ? AppColors.warning : null,
                    ),
                  ),
                  if (line.chosen == null) ...<Widget>[
                    const Padding(
                      padding: EdgeInsets.only(top: AppSpacing.s2),
                      child: _Flag(
                        text: 'مش موجود في المخزن',
                        color: AppColors.warning,
                      ),
                    ),
                    // إضافة الصنف أو مسح السطر — من غير ما يسيب الشاشة.
                    Wrap(
                      spacing: AppSpacing.s4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        TextButton.icon(
                          onPressed: onAddProduct,
                          icon: const Icon(Icons.add_circle_outline, size: 16),
                          label: const Text('أضف الصنف'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.s4,
                              vertical: 0,
                            ),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: onRemoveLine,
                          icon: const Icon(Icons.delete_outline, size: 16),
                          label: const Text('امسح السطر'),
                          style: TextButton.styleFrom(
                            foregroundColor: theme.colorScheme.error,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.s4,
                              vertical: 0,
                            ),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ),
                  ] else if (line.matches.length > 1)
                    const Padding(
                      padding: EdgeInsets.only(top: AppSpacing.s2),
                      child: _Flag(text: 'راجعني', color: AppColors.warning),
                    ),
                ],
              ),
            ),
          ),
        ),
        _EditableCell(
          width: qtyWidth,
          value: _LineState.fmt(line.quantity),
          editing: editingField == _EditField.quantity,
          needsReview: line.qtyNeedsReview,
          controller: cellInput,
          onTap: () => onStartEdit(_EditField.quantity),
          onDone: onCommitEdit,
        ),
        SizedBox(
          width: costWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _EditableCell(
                width: costWidth,
                value: _LineState.fmt(line.unitCost),
                editing: editingField == _EditField.unitCost,
                needsReview: line.costNeedsReview,
                controller: cellInput,
                onTap: () => onStartEdit(_EditField.unitCost),
                onDone: onCommitEdit,
              ),
              if (line.priceChange != null)
                PriceChangeBadge(
                  change: line.priceChange!,
                  recorded: line.recordedCost!,
                ),
            ],
          ),
        ),
        SizedBox(
          width: totalWidth,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s6,
              vertical: AppSpacing.s8,
            ),
            child: Text(
              AppFormatters.money(line.lineTotal),
              textAlign: TextAlign.center,
              style: valueStyle,
            ),
          ),
        ),
      ],
      ),
    );
  }
}


/// علامة صغيرة تحت سعر التكلفة: السعر اترفع ولا نزل، وقد إيه.
///
/// المرجع هو `products.cost_price` المسجّل في التطبيق — الفرق بيتعرض
/// للوحدة الأساسية، ولما يبقى فيه فرق بيبان رقمه صريح مش سهم بس.
class PriceChangeBadge extends StatelessWidget {
  const PriceChangeBadge({
    required this.change,
    required this.recorded,
    this.showRecorded = true,
  });

  /// الفرق بالسالب أو بالموجب. صفر أو قريب منه = مفيش شارة.
  final double change;

  /// السعر المسجّل على الصنف — بيتكتب صغير جنب الفرق عشان يبقى واضح
  /// الفرق محسوب على إيه.
  final double recorded;

  /// في شاشة الاعتماد السعر القديم مكتوب جنب الفرق أصلاً.
  final bool showRecorded;

  @override
  Widget build(BuildContext context) {
    final bool up = change > 0;
    final Color color = up ? AppColors.danger : AppColors.success;
    final String amount = AppFormatters.money(change.abs());
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s2),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  up ? Icons.arrow_upward : Icons.arrow_downward,
                  size: AppFontSize.f11,
                  color: color,
                ),
                Text(
                  amount,
                  style: TextStyle(
                    fontSize: AppFontSize.f11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
            if (showRecorded)
              Text(
                'كان ${AppFormatters.money(recorded)}',
                maxLines: 1,
                style: TextStyle(
                  fontSize: AppFontSize.f9,
                  color: color.withValues(alpha: 0.85),
                ),
              ),
          ],
        ),
      ),
    );
  }
}


/// سطر في شاشة الاعتماد: صنف سعره في الفاتورة اتغير عن المسجّل على الصنف.
class PriceChangeRow {
  const PriceChangeRow({
    required this.name,
    required this.recorded,
    required this.invoicePrice,
  });

  final String name;

  /// السعر المسجّل على الصنف في التطبيق.
  final double recorded;

  /// السعر اللي في الفاتورة (اللي المستخدم شايفه وممكن يعدّله).
  final double invoicePrice;

  double get change => invoicePrice - recorded;
}

/// شاشة الاعتماد: بتعرض الأسعار اللي اتغيرت عن المسجّل على الصنف، والفرق،
/// قبل ما الفاتورة تتأكد — التأكيد هو اللي بيكتب سعر التكلفة الجديد.
class PurchasePriceChangesSheet extends StatelessWidget {
  const PurchasePriceChangesSheet({required this.changes, super.key});

  final List<PriceChangeRow> changes;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s16,
          0,
          AppSpacing.s16,
          AppSpacing.s16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'أسعار اتغيرت عن المسجّل',
              style: TextStyle(
                fontSize: AppFontSize.f15,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: AppSpacing.s4),
            Text(
              'سعر التكلفة هيتحدّث، وهيجي تنبيه لسعر البيع.',
              style: TextStyle(
                fontSize: AppFontSize.f12,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.s12),
            for (final PriceChangeRow line in changes)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        line.name,
                        style: TextStyle(
                          fontSize: AppFontSize.f12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      'الجديد ${_LineState.fmt(line.invoicePrice)} · '
                      'كان ${_LineState.fmt(line.recorded)}',
                      style: TextStyle(
                        fontSize: AppFontSize.f12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s6),
                    PriceChangeBadge(
                      change: line.change,
                      recorded: line.recorded,
                      showRecorded: false,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.s8),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: const Text('رجوع'),
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: const Text('تأكيد واعتماد السعر'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EditableCell extends StatelessWidget {
  const _EditableCell({
    required this.width,
    required this.value,
    required this.editing,
    required this.needsReview,
    required this.controller,
    required this.onTap,
    required this.onDone,
  });

  final double width;
  final String value;
  final bool editing;
  final bool needsReview;
  final TextEditingController controller;
  final VoidCallback onTap;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    if (editing) {
      return Container(
        width: width,
        color: scheme.primaryContainer,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s4,
          vertical: AppSpacing.s4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: controller,
              autofocus: true,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: <TextInputFormatter>[
                const LatinDigitsFormatter(),
              ],
              onSubmitted: (_) => onDone(),
              style: TextStyle(
                fontSize: AppFontSize.f11,
                fontWeight: FontWeight.w700,
                color: scheme.onPrimaryContainer,
              ),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(height: AppSpacing.s2),
            InkWell(
              onTap: onDone,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6),
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(AppRadius.r8),
                ),
                child: Text(
                  'تم',
                  style: TextStyle(
                    fontSize: AppFontSize.f9,
                    fontWeight: FontWeight.w700,
                    color: scheme.onPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      child: SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s6,
            vertical: AppSpacing.s8,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                value,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppFontSize.f11,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
              if (needsReview)
                const Padding(
                  padding: EdgeInsets.only(top: AppSpacing.s2),
                  child: _Flag(text: 'راجعني', color: AppColors.warning),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// تحذير تحت الجدول: السطور اللي من غير صنف مش بتتحفظ في الفاتورة.
class _UnlinkedNote extends StatelessWidget {
  const _UnlinkedNote({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.r12),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.info_outline, size: 16, color: AppColors.warning),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Text(
              count == 1
                  ? 'سطر واحد مش مربوط بصنف — مش هيتحفظ. اختار صنف أو أضفه.'
                  : '$count سطور مش مربوطة بصنف — مش هتتحفظ. اختار صنف أو أضفه.',
              style: TextStyle(
                fontSize: AppFontSize.f12,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({
    required this.subtotal,
    required this.discount,
    required this.tax,
    required this.total,
    required this.mismatch,
    required this.unverified,
    required this.discountReadable,
    required this.taxReadable,
  });

  final double subtotal;
  final double discount;
  final double? tax;
  final double total;

  /// المطبوع مختلف والخصم/الضريبة مقروءين → البانر.
  final bool mismatch;

  /// المطبوع مختلف والخصم/الضريبة مش مقروءين → علم على الخانتين.
  final bool unverified;

  final bool discountReadable;
  final bool taxReadable;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s12,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.r12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: _TotalPair(
                  label: 'الإجمالي',
                  value: AppFormatters.money(subtotal),
                ),
              ),
              Expanded(
                child: _TotalPair(
                  label: 'الضريبة',
                  value: tax == null ? '—' : AppFormatters.money(tax!),
                  // «مش مقروءة» بس: اسم الخانة فوقها، والعلم الطويل بياخد
                  // تلات سطور في عمود بعرض التلت.
                  reviewLabel: unverified && !taxReadable ? 'مش مقروءة' : null,
                ),
              ),
              Expanded(
                child: _TotalPair(
                  label: 'الصافي',
                  value: AppFormatters.money(total),
                  emphasized: true,
                ),
              ),
            ],
          ),
          if (discount > 0 || (unverified && !discountReadable))
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s6),
              child: Row(
                children: <Widget>[
                  Text(
                    'الخصم',
                    style: TextStyle(
                      fontSize: AppFontSize.f12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s6),
                  Text(
                    discountReadable
                        ? AppFormatters.money(discount)
                        : '—',
                    style: TextStyle(
                      fontSize: AppFontSize.f12,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (unverified && !discountReadable) ...<Widget>[
                    const SizedBox(width: AppSpacing.s6),
                    // Flexible: العلم نص طويل، وعلى شاشة ضيقة لازم يلتف مش
                    // يطلع برة الصف.
                    const Flexible(
                      child: _Flag(
                        text: 'مش مقروء',
                        color: AppColors.warning,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (mismatch)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.s6),
              child: _Flag(text: 'مجموع السطور مش مطابق للمطبوع — راجعني',
                  color: AppColors.warning),
            ),
        ],
      ),
    );
  }
}

class _TotalPair extends StatelessWidget {
  const _TotalPair({
    required this.label,
    required this.value,
    this.emphasized = false,
    this.reviewLabel,
  });

  final String label;
  final String value;
  final bool emphasized;

  /// القراءة ما وصلتش للخانة دي: بنعلّمها بدل ما نعتبر الفاضي صفر.
  final String? reviewLabel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: AppFontSize.f10,
          ),
        ),
        const SizedBox(height: AppSpacing.s2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: emphasized
              ? theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)
              : theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        // العلم تحت القيمة مش بين العنوان والقيمة: الأرقام في التلات خانات
        // لازم تفضل على نفس السطر عشان تتقري مع بعض.
        if (reviewLabel != null) ...<Widget>[
          const SizedBox(height: AppSpacing.s2),
          _Flag(text: reviewLabel!, color: AppColors.warning),
        ],
      ],
    );
  }
}

class _ProductPicker extends StatefulWidget {
  const _ProductPicker({
    required this.title,
    required this.matches,
    required this.catalog,
  });

  final String title;
  final List<ProductMatch> matches;

  /// الكتالوج كله — البحث بيدوّر فيه، مش في المرشحين بس. القراءة ممكن
  /// ماتطابقش صنف موجود، وساعتها المستخدم لازم يقدر يلاقيه بنفسه بدل ما
  /// يضيفه تاني أو يمسح السطر.
  final List<Product> catalog;

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  final TextEditingController _query = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<Product> get _results {
    final String q = normalizeArabicForSearch(_q.trim());
    if (q.isEmpty) return const <Product>[];
    return widget.catalog
        .where((Product p) => normalizeArabicForSearch(p.name).contains(q))
        .take(30)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool searching = _q.trim().isNotEmpty;
    final List<Product> results = _results;

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              0,
              AppSpacing.s16,
              AppSpacing.s8,
            ),
            child: Text(
              widget.title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              0,
              AppSpacing.s16,
              AppSpacing.s8,
            ),
            child: TextField(
              controller: _query,
              autofocus: false,
              textInputAction: TextInputAction.search,
              onChanged: (String value) => setState(() => _q = value),
              decoration: const InputDecoration(
                hintText: 'دوّر على صنف…',
                prefixIcon: Icon(Icons.search, size: AppFontSize.f18),
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: <Widget>[
                if (!searching) ...<Widget>[
                  for (final ProductMatch m in widget.matches)
                    ListTile(
                      title: Text(m.product.name),
                      subtitle: m.needsReview
                          ? const Text('مطابقة تقريبية — راجعها')
                          : null,
                      onTap: () => Navigator.of(context).pop(m.product),
                    ),
                  if (widget.matches.isEmpty)
                    const ListTile(
                      title: Text('مفيش مرشح مطابق'),
                      subtitle: Text('اكتب اسم الصنف في خانة البحث فوق'),
                    ),
                ] else if (results.isEmpty)
                  const ListTile(title: Text('مفيش صنف بالاسم ده'))
                else
                  for (final Product p in results)
                    ListTile(
                      title: Text(p.name),
                      onTap: () => Navigator.of(context).pop(p),
                    ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
        ],
      ),
    );
  }
}
