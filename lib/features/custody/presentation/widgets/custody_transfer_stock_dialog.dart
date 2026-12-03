import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/app_button.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/stock_item.dart';
import '../providers/custody_providers.dart';

class CustodyTransferStockDialog extends ConsumerStatefulWidget {
  final String repId;
  final String repName;
  final String direction;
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
  // السلة: نحفظ المنتج والكمية
  final List<Map<String, dynamic>> _cart = [];
  final TextEditingController _notesCtrl = TextEditingController();
  bool _loading = false;

  bool get _isAssign => widget.direction == 'assign';

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  void _addToCart(WarehouseStockItem item, double qty) {
    if (qty <= 0) return;
    if (qty > item.quantityOnHand) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('المتاح ${item.quantityOnHand.toStringAsFixed(2)} فقط')));
      return;
    }

    setState(() {
      final existingIndex = _cart.indexWhere((e) => e['product_id'] == item.productId);
      if (existingIndex >= 0) {
        _cart[existingIndex]['quantity'] += qty;
      } else {
        _cart.add({
          'product_id': item.productId,
          'product_name': item.productName,
          'quantity': qty,
          'unit_name': item.unitName,
        });
      }
    });
  }

  void _removeFromCart(int index) {
    setState(() => _cart.removeAt(index));
  }

  Future<void> _submit() async {
    if (_cart.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('السلة فارغة، أضف منتجات أولاً')),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      // تحويل السلة لشكل الـ API المطلوب
      final itemsPayload = _cart.map((e) => {
        'product_id': e['product_id'],
        'quantity': e['quantity'],
      }).toList();

      await ref.read(custodyRepsProvider.notifier).transferStock(
            repId: widget.repId,
            direction: widget.direction,
            items: itemsPayload,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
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
    final title = _isAssign ? 'تسليم بضاعة' : 'استرجاع بضاعة';

    return AlertDialog(
      title: Row(
        children: [
          Icon(_isAssign ? Icons.inventory_2 : Icons.inventory),
          const SizedBox(width: 8),
          Expanded(child: Text(title)),
        ],
      ),
      content: SizedBox(
        width: 500,
        height: 450,
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text(translateCustodyError(e)),
          data: (items) {
            if (items.isEmpty) {
              return const Center(child: Text('لا توجد بضاعة متاحة في المصدر'));
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('المندوب: ${widget.repName}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                
                // واجهة إضافة منتج للسلة
                _AddProductForm(items: items, onAdd: _addToCart),
                
                const SizedBox(height: 12),
                const Divider(),
                const Text('المنتجات المحددة:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),

                // عرض السلة
                Expanded(
                  child: _cart.isEmpty
                      ? const Center(child: Text('لم يتم اختيار منتجات بعد', style: TextStyle(color: Colors.grey)))
                      : ListView.separated(
                          itemCount: _cart.length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (context, i) {
                            final item = _cart[i];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(item['product_name']),
                              subtitle: Text('الكمية: ${item['quantity']} ${item['unit_name'] ?? ""}'),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete, color: Colors.red),
                                onPressed: () => _removeFromCart(i),
                              ),
                            );
                          },
                        ),
                ),

                // ملاحظات
                TextField(
                  controller: _notesCtrl,
                  maxLines: 1,
                  enabled: !_loading,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات (اختياري)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed: _loading ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: _isAssign ? 'تسليم السلة' : 'استرجاع السلة',
          icon: _isAssign ? Icons.send : Icons.arrow_back,
          isLoading: _loading,
          onPressed: _loading ? null : _submit,
        ),
      ],
    );
  }
}

// ─── واجهة فرعية: إضافة منتج (بالبحث الذكي) ───
class _AddProductForm extends StatefulWidget {
  final List<WarehouseStockItem> items;
  final Function(WarehouseStockItem, double) onAdd;

  const _AddProductForm({required this.items, required this.onAdd});

  @override
  State<_AddProductForm> createState() => _AddProductFormState();
}

class _AddProductFormState extends State<_AddProductForm> {
  WarehouseStockItem? _selected;
  final _qtyCtrl = TextEditingController();

  @override
  void dispose() {
    _qtyCtrl.dispose();
    super.dispose();
  }

  void _handleAdd() {
    if (_selected == null) return;
    final qty = double.tryParse(_qtyCtrl.text.trim());
    if (qty != null) {
      widget.onAdd(_selected!, qty);
      _qtyCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          // Autocomplete للبحث بين 500 منتج بسهولة
          child: Autocomplete<WarehouseStockItem>(
            displayStringForOption: (option) => '${option.productName} (${option.quantityOnHand.toStringAsFixed(0)})',
            optionsBuilder: (TextEditingValue textEditingValue) {
              if (textEditingValue.text.isEmpty) return widget.items;
              return widget.items.where((item) =>
                  item.productName.contains(textEditingValue.text) ||
                  (item.sku != null && item.sku!.contains(textEditingValue.text)));
            },
            onSelected: (option) => setState(() => _selected = option),
            fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
              return TextField(
                controller: controller,
                focusNode: focusNode,
                decoration: const InputDecoration(
                  labelText: 'ابحث عن منتج...',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              );
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 1,
          child: TextField(
            controller: _qtyCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'الكمية',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: (_) => _handleAdd(),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(
          onPressed: _handleAdd,
          icon: const Icon(Icons.add),
          tooltip: 'إضافة للسلة',
          style: IconButton.styleFrom(
             padding: const EdgeInsets.all(14),
          ),
        ),
      ],
    );
  }
}
