// lib/features/custody/presentation/pages/custody_delivery_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/arabic_count.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/stock_item.dart';
import '../providers/custody_providers.dart';
import '../../../../shared/layouts/app_shell.dart';

/// ألوان الشاشة زي التصميم المعتمد.
abstract final class _D {
  static const Color primary = Color(0xFF0B6B5C);
  static const Color bg = Color(0xFFF6F7F9);
  static const Color border = Color(0xFFE3E6EC);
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
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  final Map<String, double> _quantities = <String, double>{};
  final Map<String, WarehouseStockItem> _chosen = <String, WarehouseStockItem>{};

  String _query = '';
  bool _submitting = false;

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

  void _bump(WarehouseStockItem item, double delta) {
    final double current = _quantities[item.productId] ?? 0;
    final double next = current + delta;

    if (delta > 0 && next > item.quantityOnHand) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'المتاح من «${item.productName}» في المخزن '
            '${_fmt(item.quantityOnHand)} فقط',
          ),
        ),
      );
      return;
    }

    setState(() {
      if (next <= 0) {
        _quantities.remove(item.productId);
        _chosen.remove(item.productId);
        return;
      }
      _quantities[item.productId] = next;
      _chosen[item.productId] = item;
    });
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
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(translateCustodyError(error))),
      );
    }
  }

  List<WarehouseStockItem> _visible(List<WarehouseStockItem> all) {
    final String q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all.where((WarehouseStockItem item) {
      return item.productName.toLowerCase().contains(q) ||
          (item.sku ?? '').toLowerCase().contains(q);
    }).toList();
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
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: _D.text),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '${_isAssign ? 'تسليم عهدة' : 'استرجاع عهدة'} — ${widget.repName}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            if (summary != null)
              Text(
                'عهدته الحالية: ${summary.distinctProducts} أصناف · '
                '${AppFormatters.money(summary.cashBalance)}',
                style: const TextStyle(
                  fontSize: 11.5,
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
                  if (!wide) summaryPane,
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
            decoration: InputDecoration(
              hintText: 'ابحث بالاسم أو الباركود (F2)',
              prefixIcon: const Icon(Icons.search, size: 20),
              filled: true,
              fillColor: Colors.white,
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
                  fontSize: 11.5,
                  color: _D.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: visible.isEmpty
              ? const Center(
                  child: Text(
                    'مفيش صنف بالاسم ده',
                    style: TextStyle(color: _D.textSecondary),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  itemCount: visible.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (BuildContext _, int i) => _DeliveryRow(
                    item: visible[i],
                    quantity: _quantities[visible[i].productId] ?? 0,
                    onBump: (double d) => _bump(visible[i], d),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildSummary() {
    final List<WarehouseStockItem> chosen = _chosen.values.toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _D.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              'ملخص التسليم',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (chosen.isEmpty)
              const Text(
                'لسه مفيش أصناف متحددة',
                style: TextStyle(fontSize: 12, color: _D.textSecondary),
              )
            else
              ...chosen.map(
                (WarehouseStockItem item) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          item.productName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      Text(
                        _fmt(_quantities[item.productId] ?? 0),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  '${arabicCount(_lines, ArabicNoun.product)} · '
                  '${arabicQuantity(_units, ArabicNoun.unit)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesCtrl,
              enabled: !_submitting,
              decoration: InputDecoration(
                labelText: 'ملاحظات للمندوب (اختياري)',
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _lines == 0 || _submitting ? null : _submit,
              icon: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.local_shipping_outlined, size: 18),
              label: Text(
                _isAssign
                    ? 'تسليم ${arabicCount(_lines, ArabicNoun.product)} للمندوب'
                    : 'استرجاع ${arabicCount(_lines, ArabicNoun.product)} من المندوب',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _D.primary,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'بزيادة: Enter أو أول همزة · −/+ لتعديل الكمية',
              style: TextStyle(fontSize: 10.5, color: _D.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _DeliveryRow extends StatelessWidget {
  const _DeliveryRow({
    required this.item,
    required this.quantity,
    required this.onBump,
  });

  final WarehouseStockItem item;
  final double quantity;
  final ValueChanged<double> onBump;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _D.border),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 108,
            child: Text(
              item.productName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _D.text,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.unitName ?? '—',
              style: const TextStyle(fontSize: 11.5, color: _D.textSecondary),
            ),
          ),
          Text(
            'المتاح ${_fmt(item.quantityOnHand)}',
            style: const TextStyle(fontSize: 11.5, color: _D.textSecondary),
          ),
          const SizedBox(width: 10),
          if (quantity > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                IconButton(
                  onPressed: () => onBump(-1),
                  icon: const Icon(Icons.remove_circle_outline, size: 20),
                  color: _D.primary,
                  visualDensity: VisualDensity.compact,
                  tooltip: 'قلّل الكمية',
                ),
                Text(
                  _fmt(quantity),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                IconButton(
                  onPressed: () => onBump(1),
                  icon: const Icon(Icons.add_circle_outline, size: 20),
                  color: _D.primary,
                  visualDensity: VisualDensity.compact,
                  tooltip: 'زوّد الكمية',
                ),
              ],
            )
          else
            OutlinedButton(
              onPressed: () => onBump(1),
              style: OutlinedButton.styleFrom(
                foregroundColor: _D.primary,
                side: const BorderSide(color: _D.primary),
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text('+ أضف'),
            ),
        ],
      ),
    );
  }
}

String _fmt(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString();
