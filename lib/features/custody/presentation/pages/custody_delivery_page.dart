// lib/features/custody/presentation/pages/custody_delivery_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/stock_item.dart';
import '../providers/custody_providers.dart';
import '../../../../shared/widgets/quantity_field.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/simple_filter_sheet.dart';
import '../../../pos/domain/services/barcode_scanner_service.dart';
import '../../../pos/presentation/services/mobile_scanner_service.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../widgets/custody_delivery_summary.dart';

/// ألوان الشاشة زي التصميم المعتمد.
abstract final class _D {
  static const Color bg = Color(0xFFF6F7F9);
  static const Color border = Color(0xFFE3E6EC);

  /// خلفية السطر المحدد في جدول التسليم.
  static const Color pickedBg = Color(0xFFF1F7F4);
  static const Color text = Color(0xFF1A1D23);
  static const Color textSecondary = Color(0xFF6B7280);
}

/// صفحة «تسليم عهدة» للمندوب.
///
/// المدير بيختار الأصناف من مخزن المصدر بالكميات، بيشوف المتاح جنب كل صنف،
/// وبيسلّم. الطلب اللي المندوب بعته بيوصل هنا كمرجع، لكن التسليم نفسه هو
/// اللي بيمشي الحركة — مفيش أي سحب بضاعة من غير موافقة/تسليم من المدير.
class CustodyDeliveryPage extends ConsumerStatefulWidget {
  const CustodyDeliveryPage({
    super.key,
    required this.repId,
    required this.repName,
    required this.sourceWarehouseId,
    required this.sourceWarehouseName,
    this.direction = 'assign',
  });

  final String repId;
  final String repName;
  final String sourceWarehouseId;
  final String sourceWarehouseName;
  final String direction;

  @override
  ConsumerState<CustodyDeliveryPage> createState() =>
      _CustodyDeliveryPageState();
}

class _CustodyDeliveryPageState extends ConsumerState<CustodyDeliveryPage> {
  static const BarcodeScannerService _scanner = MobileScannerServiceImpl();

  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  final Map<String, double> _quantities = <String, double>{};
  final Map<String, WarehouseStockItem> _chosen = <String, WarehouseStockItem>{};

  String _query = '';
  bool _submitting = false;

  /// فلتر الجدول: كل الأصناف، أو اللي اتحدد بس.
  bool _onlyPicked = false;

  bool get _isAssign => widget.direction == 'assign';

  @override
  void dispose() {
    _searchCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int get _lines => _quantities.length;

  double get _units =>
      _quantities.values.fold<double>(0, (double s, double q) => s + q);

  /// كتابة الكمية بالإيد: 0 أو فاضي = الصنف مش في التسليم.
  void _setQuantity(WarehouseStockItem item, double value) {
    if (value > item.quantityOnHand) {
      showAppMessage(
        context,
        'المتاح من «${item.productName}» في المخزن '
        '${_fmt(item.quantityOnHand)} فقط',
        kind: AppMessageKind.error,
      );
      value = item.quantityOnHand;
    }
    setState(() {
      if (value <= 0) {
        _quantities.remove(item.productId);
        _chosen.remove(item.productId);
        return;
      }
      _quantities[item.productId] = value;
      _chosen[item.productId] = item;
    });
  }

  /// باركود بيتقرا من الكاميرا أو من قارئ USB/بلوتوث (بيكتب ويدوس Enter).
  ///
  /// بيدوّر على الصنف في مخزن التسليم نفسه: الأول بالـSKU، وبعدين بباركود
  /// الصنف. لو الصنف مش في المخزن ده بنقولها بصراحة بدل ما الشاشة تفضل
  /// فاضية والمستخدم يفتكر إن القارئ مش شغال.
  Future<bool> _addByBarcode(String raw, {bool quietIfMissing = false}) async {
    final String code = raw.trim();
    if (code.isEmpty) return false;

    final List<WarehouseStockItem> stock =
        ref.read(warehouseStockProvider(widget.sourceWarehouseId)).valueOrNull ??
            const <WarehouseStockItem>[];

    WarehouseStockItem? match;
    for (final WarehouseStockItem item in stock) {
      if ((item.sku ?? '').trim() == code) {
        match = item;
        break;
      }
    }

    if (match == null) {
      List<Product> products = ref.read(productsProvider).valueOrNull ??
          const <Product>[];
      if (products.isEmpty) {
        products = await ref.read(productsProvider.future);
      }
      String? productId;
      for (final Product p in products) {
        if ((p.barcode ?? '').trim() == code) {
          productId = p.id;
          break;
        }
      }
      if (productId != null) {
        for (final WarehouseStockItem item in stock) {
          if (item.productId == productId) {
            match = item;
            break;
          }
        }
      }
    }

    if (!mounted) return false;

    if (match == null) {
      if (!quietIfMissing) {
        showAppMessage(
          context,
          'الباركود $code مش موجود في مخزن «${widget.sourceWarehouseName}».',
          kind: AppMessageKind.error,
        );
        _resetSearch();
      }
      return false;
    }

    final WarehouseStockItem item = match;
    final double current = _quantities[item.productId] ?? 0;
    _setQuantity(item, current <= 0 ? 1 : current + 1);
    _resetSearch();
    return true;
  }

  /// بعد كل مسحة الخانة بتترجع فاضية والتركيز عليها، عشان المسحة الجاية
  /// تشتغل من غير ما المستخدم يلمس حاجة.
  void _resetSearch() {
    _searchCtrl.clear();
    setState(() => _query = '');
  }

  Future<void> _handleScan() async {
    if (!_scanner.isSupported) return;
    final String? code = await _scanner.scan(context);
    if (code == null || code.trim().isEmpty) return;
    await _addByBarcode(code);
  }

  /// Enter من قارئ الباركود: لو النص مطابق لباركود/SKU بنضيف على طول.
  /// لو مش مطابق وسيبه أرقام، بنقول إنه مش في المخزن؛ لو اسم صنف، بنسيب
  /// الفلترة زي ما هي.
  Future<void> _onSearchSubmitted(String value) async {
    final String code = value.trim();
    if (code.isEmpty) return;
    final bool looksLikeBarcode =
        code.length >= 6 && double.tryParse(code) != null;
    await _addByBarcode(code, quietIfMissing: !looksLikeBarcode);
  }

  Future<void> _submit() async {
    if (_quantities.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    try {
      final List<Map<String, Object?>> items = _quantities.entries
          .map((MapEntry<String, double> e) => <String, Object?>{
                'product_id': e.key,
                'quantity': e.value,
              })
          .toList();
      await ref.read(custodyRepsProvider.notifier).transferStock(
            repId: widget.repId,
            direction: widget.direction,
            items: items,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showAppMessage(context, translateCustodyError(error),
          kind: AppMessageKind.error);
      return;
    }
    // التسليم اتسجل في القاعدة: القفل بره الـtry.
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  List<WarehouseStockItem> _visible(List<WarehouseStockItem> all) {
    final List<WarehouseStockItem> scoped = _onlyPicked
        ? all
            .where((WarehouseStockItem item) =>
                (_quantities[item.productId] ?? 0) > 0)
            .toList()
        : all;
    final String q = _query.trim().toLowerCase();
    if (q.isEmpty) return scoped;
    return scoped.where((WarehouseStockItem item) {
      return item.productName.toLowerCase().contains(q) ||
          (item.sku ?? '').toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    final SimpleFilterResult<String>? picked =
        await showSimpleFilterSheet<String>(
      context: context,
      sectionTitle: 'الأصناف',
      current: _onlyPicked ? 'picked' : 'all',
      options: <(String?, String)>[
        ('all', 'كل الأصناف'),
        ('picked', _lines == 0 ? 'المحددة' : 'المحددة $_lines'),
      ],
    );
    if (picked == null) return;
    setState(() => _onlyPicked = picked.$1 == 'picked');
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<WarehouseStockItem>> stock =
        ref.watch(warehouseStockProvider(widget.sourceWarehouseId));
    final List<CustodyRepSummary> reps =
        ref.watch(custodyRepsProvider).valueOrNull ?? const <CustodyRepSummary>[];
    CustodyRepSummary? summary;
    for (final CustodyRepSummary rep in reps) {
      if (rep.salesRepId == widget.repId) {
        summary = rep;
        break;
      }
    }

    return AppShell(
      backgroundColor: _D.bg,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        surfaceTintColor: AppColors.transparent,
        iconTheme: const IconThemeData(color: _D.text),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '${_isAssign ? 'تسليم عهدة' : 'استرجاع عهدة'} — ${widget.repName}',
              style: const TextStyle(fontSize: AppFontSize.f16, fontWeight: FontWeight.w800),
            ),
            if (summary != null)
              Text(
                'عهدته الحالية: ${summary.distinctProducts} أصناف · '
                '${AppFormatters.money(summary.cashBalance)}',
                style: const TextStyle(
                  fontSize: AppFontSize.f11_5,
                  color: _D.textSecondary,
                ),
              ),
          ],
        ),
      ),
      body: stock.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              translateCustodyError(e),
              textAlign: TextAlign.center,
              style: const TextStyle(color: _D.textSecondary),
            ),
          ),
        ),
        data: (List<WarehouseStockItem> all) {
          final List<WarehouseStockItem> visible = _visible(all);
          return LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool wide = constraints.maxWidth >= 900;
              final Widget table = _buildTable(visible);
              final Widget summaryPane = _buildSummary();

              return Column(
                children: <Widget>[
                  Expanded(
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Expanded(flex: 3, child: table),
                              const VerticalDivider(width: 1),
                              SizedBox(width: 320, child: summaryPane),
                            ],
                          )
                        : table,
                  ),
                  if (!wide)
                    CustodyDeliverySummaryBar(
                      lines: _lines,
                      units: _units,
                      onTap: _openSummarySheet,
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildTable(List<WarehouseStockItem> visible) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (String v) => setState(() => _query = v),
            onSubmitted: _onSearchSubmitted,
            decoration: InputDecoration(
              hintText: 'ابحث بالاسم أو الباركود (F2)',
              prefixIcon: const Icon(Icons.search, size: 20),
              // نفس زرار السكان الموجود في نقطة البيع وشاشة المنتجات:
              // IconButton جوه الخانة بأيقونة qr_code_scanner.
              suffixIcon: _scanner.isSupported
                  ? IconButton(
                      tooltip: 'مسح الباركود',
                      icon: Icon(
                        Icons.qr_code_scanner,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      onPressed: _handleScan,
                    )
                  : null,
              filled: true,
              // نفس فل خانة البحث في نقطة البيع والمنتجات (رمادي من الثيم)،
              // مش أبيض بإطار — الشكل واحد في كل التطبيق.
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _D.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _D.border),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: <Widget>[
              Text(
                'من مخزن: ${widget.sourceWarehouseName}',
                style: const TextStyle(
                  fontSize: AppFontSize.f11_5,
                  color: _D.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // زرار فلتر واحد بدل صف الـchips.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppFilterButton(
              count: _onlyPicked ? 1 : 0,
              onPressed: () => _openFilterSheet(context),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'الصنف',
                  style: TextStyle(
                    fontSize: AppFontSize.f11_5,
                    fontWeight: FontWeight.w700,
                    color: _D.textSecondary,
                  ),
                ),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  'الوحدة',
                  style: TextStyle(
                    fontSize: AppFontSize.f11_5,
                    fontWeight: FontWeight.w700,
                    color: _D.textSecondary,
                  ),
                ),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  'المتاح',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: AppFontSize.f11_5,
                    fontWeight: FontWeight.w700,
                    color: _D.textSecondary,
                  ),
                ),
              ),
              SizedBox(
                width: 96,
                child: Text(
                  'كمية التسليم',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: AppFontSize.f11,
                    fontWeight: FontWeight.w700,
                    color: _D.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: visible.isEmpty
              ? const Center(
                  child: Text(
                    'مفيش صنف بالاسم ده',
                    style: TextStyle(color: _D.textSecondary),
                  ),
                )
              : ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: visible.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: _D.border),
                  itemBuilder: (BuildContext _, int i) => _DeliveryRow(
                    item: visible[i],
                    quantity: _quantities[visible[i].productId] ?? 0,
                    onQuantityChanged: (double v) => _setQuantity(visible[i], v),
                  ),
                ),
        ),
      ],
    );
  }

  /// الملخص الكامل في الويندوز: بانل جانبي بلستة بتسكرول، فالملخص مايكبرش
  /// مع عدد الأصناف.
  Widget _buildSummary() {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.onBrand,
        border: Border(top: BorderSide(color: _D.border)),
      ),
      child: SafeArea(
        top: false,
        child: CustodyDeliverySummarySheet(
          embedded: true,
          chosen: _chosen.values.toList(),
          quantities: _quantities,
          onQuantityChanged: _setQuantity,
          onRemove: (WarehouseStockItem item) => _setQuantity(item, 0),
          notesController: _notesCtrl,
          submitting: _submitting,
          isAssign: _isAssign,
          onSubmit: _submit,
        ),
      ),
    );
  }

  /// على الموبايل: الملخص بيفتح كشيت من الشريط الثابت، وفيه التعديل والحذف
  /// وزرار التسليم جوه الشيت.
  Future<void> _openSummarySheet() async {
    if (_lines == 0) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext sheetContext,
              void Function(void Function()) setSheetState) {
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
              ),
              child: CustodyDeliverySummarySheet(
                chosen: _chosen.values.toList(),
                quantities: _quantities,
                onQuantityChanged: (WarehouseStockItem item, double value) {
                  _setQuantity(item, value);
                  setSheetState(() {});
                },
                onRemove: (WarehouseStockItem item) {
                  _setQuantity(item, 0);
                  setSheetState(() {});
                },
                notesController: _notesCtrl,
                submitting: _submitting,
                isAssign: _isAssign,
                onSubmit: () {
                  Navigator.of(sheetContext).maybePop();
                  _submit();
                },
              ),
            );
          },
        );
      },
    );
  }
}

/// فلتر صغير فوق جدول التسليم (كل الأصناف / المحددة).

class _DeliveryRow extends StatelessWidget {
  const _DeliveryRow({
    required this.item,
    required this.quantity,
    required this.onQuantityChanged,
  });

  final WarehouseStockItem item;
  final double quantity;
  final ValueChanged<double> onQuantityChanged;

  @override
  Widget build(BuildContext context) {
    final bool picked = quantity > 0;
    return Container(
      color: picked ? _D.pickedBg : AppColors.onBrand,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              item.productName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: AppFontSize.f13,
                fontWeight: FontWeight.w700,
                color: _D.text,
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              item.unitName ?? '—',
              style: const TextStyle(fontSize: AppFontSize.f11_5, color: _D.textSecondary),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              _fmt(item.quantityOnHand),
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: AppFontSize.f11_5, color: _D.textSecondary),
            ),
          ),
          SizedBox(
            width: 96,
            child: Center(
              child: QuantityField(
                value: quantity,
                onChanged: onQuantityChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _fmt(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString();
