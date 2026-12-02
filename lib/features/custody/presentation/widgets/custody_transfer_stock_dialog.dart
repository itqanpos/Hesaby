// lib/features/custody/presentation/widgets/custody_transfer_stock_dialog.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/app_button.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/stock_item.dart';
import '../providers/custody_providers.dart';

class CustodyTransferStockDialog extends ConsumerStatefulWidget {
  final String repId;
  final String repName;
  final String direction; // 'assign' | 'return'
  final String sourceWarehouseId;

  const CustodyTransferStockDialog({
    super.key,
    required this.repId,
    required this.repName,
    required this.direction,
    required this.sourceWarehouseId,
  });

  @override
  ConsumerState<CustodyTransferStockDialog> createState() =>
      _CustodyTransferStockDialogState();
}

class _CustodyTransferStockDialogState
    extends ConsumerState<CustodyTransferStockDialog> {
  WarehouseStockItem? _selected;
  final TextEditingController _qtyCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  bool _loading = false;

  bool get _isAssign => widget.direction == 'assign';

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_selected == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر منتجاً أولاً')),
      );
      return;
    }
    final double? qty = double.tryParse(_qtyCtrl.text.trim());
    if (qty == null || qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل كمية صحيحة')),
      );
      return;
    }
    if (qty > _selected!.quantityOnHand) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'الكمية المتاحة ${_selected!.quantityOnHand.toStringAsFixed(2)} فقط',
          ),
        ),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      await ref.read(custodyRepsProvider.notifier).transferStock(
            repId: widget.repId,
            direction: widget.direction,
            items: <Map<String, dynamic>>[
              <String, dynamic>{
                'product_id': _selected!.productId,
                'quantity': qty,
              },
            ],
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(translateCustodyError(e))),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(warehouseStockProvider(widget.sourceWarehouseId));
    final String title = _isAssign ? 'تسليم بضاعة' : 'استرجاع بضاعة';

    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(_isAssign ? Icons.inventory_2 : Icons.inventory),
          const SizedBox(width: 8),
          Expanded(child: Text(title)),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: async.when(
          loading: () => const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (Object e, StackTrace _) =>
              Text(translateCustodyError(e)),
          data: (List<WarehouseStockItem> items) {
            if (items.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'لا توجد بضاعة متاحة في المصدر',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              );
            }
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'المندوب: ${widget.repName}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<WarehouseStockItem>(
                    key: ValueKey<String?>(_selected?.productId),
                    initialValue: _selected,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'المنتج',
                      border: OutlineInputBorder(),
                    ),
                    items: items.map((WarehouseStockItem item) {
                      return DropdownMenuItem<WarehouseStockItem>(
                        value: item,
                        child: Text(
                          '${item.productName} (${item.quantityOnHand.toStringAsFixed(2)} ${item.unitName ?? ""})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: _loading
                        ? null
                        : (WarehouseStockItem? v) =>
                            setState(() => _selected = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _qtyCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    enabled: !_loading,
                    decoration: InputDecoration(
                      labelText: 'الكمية',
                      helperText: _selected == null
                          ? 'اختر منتجاً أولاً'
                          : 'المتاح: ${_selected!.quantityOnHand.toStringAsFixed(2)}',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _notesCtrl,
                    maxLines: 2,
                    enabled: !_loading,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات (اختياري)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      actions: <Widget>[
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed: _loading ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: _isAssign ? 'تسليم' : 'استرجاع',
          icon: _isAssign ? Icons.send : Icons.arrow_back,
          isLoading: _loading,
          onPressed: _loading ? null : _submit,
        ),
      ],
    );
  }
}
