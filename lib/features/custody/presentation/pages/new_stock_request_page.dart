// lib/features/custody/presentation/pages/new_stock_request_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/quantity_field.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/stock_item.dart';
import '../providers/custody_providers.dart';

/// مصدر بيانات الشاشة.
///
/// الفصل ده مقصود: الشاشة بتتختبر وتترندر من غيره (اختبارات + هارنس)، وفي
/// التطبيق بيتحقن [ProviderStockRequestSource] اللي بيقرا من الباك-إند.
abstract interface class StockRequestSource {
  Future<List<CustodyRepSummary>> reps(String companyId);
  Future<List<WarehouseStockItem>> stock(String companyId, String warehouseId);
  Future<String> submit({
    required String companyId,
    required String salesRepId,
    required List<Map<String, dynamic>> items,
  });
}

class ProviderStockRequestSource implements StockRequestSource {
  ProviderStockRequestSource(this._ref);

  final WidgetRef _ref;

  @override
  Future<List<CustodyRepSummary>> reps(String companyId) =>
      _ref.read(custodyRepositoryProvider).listReps(companyId);

  @override
  Future<List<WarehouseStockItem>> stock(String companyId, String warehouseId) =>
      _ref.read(custodyRepositoryProvider).listWarehouseStock(
            companyId: companyId,
            warehouseId: warehouseId,
          );

  @override
  Future<String> submit({
    required String companyId,
    required String salesRepId,
    required List<Map<String, dynamic>> items,
  }) =>
      _ref.read(custodyRepositoryProvider).createStockRequest(
            companyId: companyId,
            items: items,
            salesRepId: salesRepId,
          );
}

/// «طلب توريد جديد» من حسابي: اختيار مندوب، وبعده أصناف مخزنه وكمياتها.
///
/// تطبيق المندوب ما بيستخدمش الشاشة دي: هو بيعمل الطلب على عهدة نفسه من
/// غير اختيار، وبيستخدم شاشة الإنشاء القديمة زي ما هي.
class NewStockRequestPage extends ConsumerStatefulWidget {
  const NewStockRequestPage({
    super.key,
    required this.companyId,
    this.source,
  });

  final String companyId;

  /// للتختبر والرندر بس. `null` في التطبيق.
  final StockRequestSource? source;

  @override
  ConsumerState<NewStockRequestPage> createState() =>
      _NewStockRequestPageState();
}

class _NewStockRequestPageState extends ConsumerState<NewStockRequestPage> {
  late final StockRequestSource _source =
      widget.source ?? ProviderStockRequestSource(ref);

  final TextEditingController _search = TextEditingController();

  List<CustodyRepSummary>? _reps;
  CustodyRepSummary? _rep;
  List<WarehouseStockItem>? _stock;
  final Map<String, double> _quantities = <String, double>{};
  final Map<String, WarehouseStockItem> _picked = <String, WarehouseStockItem>{};

  bool _loading = true;
  bool _submitting = false;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadReps();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadReps() async {
    try {
      final List<CustodyRepSummary> reps = await _source.reps(widget.companyId);
      if (!mounted) return;
      setState(() {
        _reps = reps;
        _loading = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = translateCustodyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _pickRep(CustodyRepSummary rep) async {
    setState(() {
      _rep = rep;
      _stock = null;
      _quantities.clear();
      _picked.clear();
      _error = null;
    });
    final String? warehouseId = rep.warehouseId;
    if (warehouseId == null) {
      setState(() => _stock = const <WarehouseStockItem>[]);
      return;
    }
    try {
      final List<WarehouseStockItem> stock =
          await _source.stock(widget.companyId, warehouseId);
      if (!mounted) return;
      setState(() => _stock = stock);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _error = translateCustodyError(e));
    }
  }

  void _setQuantity(WarehouseStockItem item, double value) {
    if (value > item.quantityOnHand) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'المتاح من «${item.productName}» في مخزن المندوب '
            '${item.quantityOnHand.toStringAsFixed(0)} فقط',
          ),
        ),
      );
      value = item.quantityOnHand;
    }
    setState(() {
      if (value <= 0) {
        _quantities.remove(item.productId);
        _picked.remove(item.productId);
        return;
      }
      _quantities[item.productId] = value;
      _picked[item.productId] = item;
    });
  }

  Future<void> _submit() async {
    final CustodyRepSummary? rep = _rep;
    if (rep == null || _picked.isEmpty || _submitting) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await _source.submit(
        companyId: widget.companyId,
        salesRepId: rep.salesRepId,
        items: <Map<String, dynamic>>[
          for (final WarehouseStockItem item in _picked.values)
            <String, dynamic>{
              'product_id': item.productId,
              'quantity': _quantities[item.productId],
            },
        ],
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = translateCustodyError(e);
        _submitting = false;
      });
    }
  }

  List<WarehouseStockItem> get _visibleStock {
    final List<WarehouseStockItem> all = _stock ?? const <WarehouseStockItem>[];
    if (_query.trim().isEmpty) return all;
    final String q = _query.trim().toLowerCase();
    return all
        .where((WarehouseStockItem i) =>
            i.productName.toLowerCase().contains(q) ||
            (i.sku ?? '').toLowerCase().contains(q))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final CustodyRepSummary? rep = _rep;
    return AppShell(
      appBar: AppBar(
        title: const Text('طلب توريد جديد'),
        actions: <Widget>[
          TextButton(
            onPressed: _picked.isEmpty || _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('إرسال (${_picked.length})'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (_error != null)
                  Container(
                    width: double.infinity,
                    color: Theme.of(context).colorScheme.errorContainer,
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                _RepHeader(
                  reps: _reps ?? const <CustodyRepSummary>[],
                  selected: rep,
                  onChanged: _pickRep,
                ),
                if (rep != null) ...<Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: TextField(
                      controller: _search,
                      onChanged: (String v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.search),
                        hintText: 'ابحث بالاسم أو الكود',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  Expanded(child: _stockList(rep)),
                ] else
                  const Expanded(
                    child: AppEmptyView(
                      icon: Icons.person_search_outlined,
                      title: 'اختار المندوب الأول',
                      message: 'أصناف الطلب بتيجي من مخزن المندوب، '
                          'فاختار المندوب عشان تشوف المتاح عنده.',
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _stockList(CustodyRepSummary rep) {
    final List<WarehouseStockItem> stock = _visibleStock;
    if (stock.isEmpty) {
      return const AppEmptyView(
        icon: Icons.inventory_2_outlined,
        title: 'مفيش أصناف في مخزن المندوب',
        message: 'المخزن المرتبط بالمندوب مفيهوش أصناف متاحة للطلب.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemCount: stock.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (BuildContext context, int i) {
        final WarehouseStockItem item = stock[i];
        final double qty = _quantities[item.productId] ?? 0;
        return ListTile(
          dense: true,
          title: Text(item.productName),
          subtitle: Text(
            'المتاح ${item.quantityOnHand.toStringAsFixed(0)}'
            '${item.unitName == null ? '' : ' ${item.unitName}'}',
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              QuantityField(
                value: qty,
                width: 60,
                onChanged: (double v) => _setQuantity(item, v),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.add_circle_outline, size: 20),
                tooltip: 'زيادة ١',
                onPressed: qty >= item.quantityOnHand
                    ? null
                    : () => _setQuantity(item, qty + 1),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// اختيار المندوب: قائمة منسدلة بكل مندوبي الشركة النشطين.
class _RepHeader extends StatelessWidget {
  const _RepHeader({
    required this.reps,
    required this.selected,
    required this.onChanged,
  });

  final List<CustodyRepSummary> reps;
  final CustodyRepSummary? selected;
  final ValueChanged<CustodyRepSummary> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'المندوب',
          border: OutlineInputBorder(),
          isDense: true,
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            value: selected?.salesRepId,
            hint: const Text('اختار مندوب'),
            items: <DropdownMenuItem<String>>[
              for (final CustodyRepSummary rep in reps)
                DropdownMenuItem<String>(
                  value: rep.salesRepId,
                  child: Text(
                    rep.warehouseId == null
                        ? '${rep.fullName} (بدون مخزن)'
                        : rep.fullName,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (String? id) {
              if (id == null) return;
              for (final CustodyRepSummary rep in reps) {
                if (rep.salesRepId == id) {
                  onChanged(rep);
                  return;
                }
              }
            },
          ),
        ),
      ),
    );
  }
}
