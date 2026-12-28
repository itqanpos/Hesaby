// lib/features/warehouse_transfer/presentation/dialogs/warehouse_transfer_dialog.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/invalidation/data_invalidation.dart';
import '../../../custody/domain/entities/stock_item.dart';
import '../../../custody/presentation/providers/custody_providers.dart';
import '../../data/warehouse_transfer_repository.dart';
import '../../domain/entities/warehouse_option.dart';
import '../providers/warehouse_transfer_providers.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/post_commit.dart';

/// سطر في سلة التحويل.
class TransferLine {
  TransferLine({
    required this.productId,
    required this.productName,
    required this.unitName,
    required this.quantity,
    required this.available,
  });

  final String productId;
  final String productName;
  final String? unitName;
  final double quantity;
  final double available;
}

/// تحويل بضاعة بين مخزنين رئيسيين.
///
/// الكتابة بتمر على `transfer_stock`: صفّين لكل صنف (transfer_out من المصدر
/// و transfer_in للهدف) في ترانزاكشن واحدة، والرفض بيحصل قبل أي كتابة.
class WarehouseTransferDialog extends ConsumerStatefulWidget {
  const WarehouseTransferDialog({
    super.key,
    required this.companyId,
    this.repository,
  });

  final String companyId;
  final WarehouseTransferRepository? repository;

  static String formatQty(double value) {
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(2);
  }

  /// رسالة الخطأ على سطر: null معناها السطر سليم.
  static String? lineError(double quantity, double available) {
    if (quantity <= 0) return 'الكمية لازم تكون أكبر من صفر';
    if (quantity > available) return 'المتاح ${WarehouseTransferDialog.formatQty(available)} فقط';
    return null;
  }

  static Future<bool?> show(BuildContext context, {required String companyId}) {
    return showDialog<bool>(
      context: context,
      builder: (_) => WarehouseTransferDialog(companyId: companyId),
    );
  }

  @override
  ConsumerState<WarehouseTransferDialog> createState() =>
      _WarehouseTransferDialogState();
}

class _WarehouseTransferDialogState
    extends ConsumerState<WarehouseTransferDialog> {
  late final WarehouseTransferRepository _repo =
      widget.repository ?? ref.read(warehouseTransferRepositoryProvider);

  final TextEditingController _qty = TextEditingController();
  final TextEditingController _notes = TextEditingController();
  final List<TransferLine> _cart = <TransferLine>[];

  String? _fromId;
  String? _toId;
  String? _productId;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _qty.dispose();
    _notes.dispose();
    super.dispose();
  }

  double _inCartFor(String productId) {
    return _cart
        .where((TransferLine l) => l.productId == productId)
        .fold<double>(0, (double sum, TransferLine l) => sum + l.quantity);
  }

  bool get _canSubmit =>
      !_busy &&
      _fromId != null &&
      _toId != null &&
      _fromId != _toId &&
      _cart.isNotEmpty &&
      _cart.every((TransferLine l) => WarehouseTransferDialog.lineError(l.quantity, l.available) == null);

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final Map<String, dynamic> result;
    try {
      result = await _repo.transfer(
        companyId: widget.companyId,
        fromWarehouseId: _fromId!,
        toWarehouseId: _toId!,
        items: _cart
            .map((TransferLine l) => <String, dynamic>{
                  'product_id': l.productId,
                  'quantity': l.quantity,
                })
            .toList(growable: false),
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = translateTransferError(error);
      });
      return;
    }
    // التحويل اتسجل: حركة خروج ودخول اتكتبت. تنضيف المزوّدات وعرض النتيجة
    // بعد الـtry — أي استثناء هنا مش فشل للتحويل.
    if (!mounted) return;
    PostCommit.runSync(
      'تحديث المخزون بعد التحويل',
      // التحويل بيكتب حركة خروج ودخول، فرصيد المخزنين اللي الشاشات بتقراه
      // لازم يتحدّث في نفس الجلسة.
      () => DataInvalidation.afterStockMovement(ref),
    );
    setState(() {
      _busy = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<WarehouseOption>> warehouses =
        ref.watch(mainWarehousesProvider(widget.companyId));

    return AlertDialog(
      title: Row(
        children: <Widget>[
          const Icon(Icons.swap_horiz),
          const SizedBox(width: AppSpacing.s8),
          const Expanded(child: Text('تحويل بين المخازن')),
          IconButton(
            tooltip: 'إغلاق',
            onPressed: () => Navigator.of(context).pop(_result != null),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: warehouses.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(AppSpacing.s24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (Object error, StackTrace _) => _Message(
            icon: Icons.error_outline,
            title: 'تعذّر تحميل المخازن',
            subtitle: translateTransferError(error),
          ),
          data: (List<WarehouseOption> all) => _buildBody(context, all),
        ),
      ),
      actions: _result != null
          ? <Widget>[
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('تم'),
              ),
            ]
          : <Widget>[
              TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: _canSubmit ? _submit : null,
                child: _busy
                    ? const SizedBox(
                        width: AppSpacing.s16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('تحويل'),
              ),
            ],
    );
  }

  Widget _buildBody(BuildContext context, List<WarehouseOption> all) {
    if (_result != null) return _buildResult(context, all);
    if (all.length < 2) {
      return const _Message(
        icon: Icons.info_outline,
        title: 'محتاج مخزنين رئيسيين على الأقل',
        subtitle: 'التحويل بيتم بين المخازن الرئيسية. اعمل مخزن تاني من الإعدادات الأول.',
      );
    }

    _fromId ??= all.first.id;
    final List<WarehouseOption> destinations =
        WarehouseOption.selectable(all, excludeId: _fromId);
    if (_toId == null ||
        _toId == _fromId ||
        !destinations.any((WarehouseOption w) => w.id == _toId)) {
      // لو فيه مخزن واحد بس ينفع، بنختاره بدل ما نخلّيه يختار من قايمة واحد.
      _toId = destinations.length == 1 ? destinations.first.id : null;
    }

    final AsyncValue<List<WarehouseStockItem>> stock =
        ref.watch(warehouseStockProvider(_fromId!));

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (_error != null) ...<Widget>[
            _ErrorBanner(message: _error!),
            const SizedBox(height: AppSpacing.s10),
          ],
          Row(
            children: <Widget>[
              Expanded(
                child: _WarehouseField(
                  label: 'من مخزن',
                  value: _fromId,
                  // كل المخازن، مش «اللي مش متختار كوجهة»: بالاستثناء ده
                  // القائمتين كانوا بيعرضوا خيار واحد بس (القيمة الحالية)
                  // على شركة عندها مخزنين، فمفيش طريقة لعكس الاتجاه.
                  options: WarehouseOption.selectable(all),
                  onChanged: (String? id) {
                    setState(() {
                      _fromId = id;
                      _cart.clear();
                      _productId = null;
                    });
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.s8),
                child: Icon(Icons.arrow_back, size: 18),
              ),
              Expanded(
                child: _WarehouseField(
                  label: 'إلى مخزن',
                  value: _toId,
                  options: destinations,
                  onChanged: (String? id) => setState(() => _toId = id),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s6),
          Text(
            'التحويل بين المخازن الرئيسية فقط. عهدة المناديب ليها شاشتها في الفريق.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: AppSpacing.s12),
          stock.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(AppSpacing.s16),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (Object error, StackTrace _) => _ErrorBanner(
              message: translateTransferError(error),
            ),
            data: (List<WarehouseStockItem> items) =>
                _buildPicker(context, items),
          ),
          if (_cart.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.s10),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.s8),
            _buildCart(context),
          ],
          const SizedBox(height: AppSpacing.s8),
          TextField(
            controller: _notes,
            decoration: const InputDecoration(
              labelText: 'ملاحظات (اختياري)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPicker(BuildContext context, List<WarehouseStockItem> items) {
    final List<WarehouseStockItem> inStock = items
        .where((WarehouseStockItem i) => i.quantityOnHand > 0)
        .toList(growable: false);

    if (inStock.isEmpty) {
      return const _Message(
        icon: Icons.inventory_2_outlined,
        title: 'مفيش رصيد في المخزن المصدر',
        subtitle: 'اختار مخزن تاني أو راجع الرصيد.',
      );
    }

    WarehouseStockItem? selected;
    for (final WarehouseStockItem item in inStock) {
      if (item.productId == _productId) selected = item;
    }

    final double typed = double.tryParse(_qty.text.trim()) ?? 0;
    final double available = selected == null
        ? 0
        : selected.quantityOnHand - _inCartFor(selected.productId);
    // التحقق بيظهر بعد ما المستخدم يكتب حاجة، مش أول ما يختار الصنف: الخانة
    // فاضية = صفر، و«الكمية لازم تكون أكبر من صفر» على خانة لسه محدش لمسها
    // بتبان كأن فيه خطأ عمله.
    final bool typedSomething = _qty.text.trim().isNotEmpty;
    final String? inlineError = selected == null || !typedSomething
        ? null
        : WarehouseTransferDialog.lineError(typed, available);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        DropdownButtonFormField<String>(
          initialValue: _productId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'الصنف',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: inStock
              .map((WarehouseStockItem item) => DropdownMenuItem<String>(
                    value: item.productId,
                    child: Text(
                      '${item.productName} — المتاح ${WarehouseTransferDialog.formatQty(item.quantityOnHand)}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ))
              .toList(growable: false),
          onChanged: (String? id) => setState(() => _productId = id),
        ),
        const SizedBox(height: AppSpacing.s8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 150,
              child: TextField(
                controller: _qty,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'الكمية',
                  isDense: true,
                  border: const OutlineInputBorder(),
                  helperText: selected == null
                      ? null
                      : _availableHelper(selected, available),
                  helperStyle: inlineError != null
                      ? TextStyle(color: Theme.of(context).colorScheme.error)
                      : null,
                  errorText: inlineError,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s4),
              child: FilledButton.tonal(
                onPressed: selected == null || inlineError != null
                    ? null
                    : () => _addToCart(selected!, typed),
                child: const Text('إضافة'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// «المتاح» is the quantity in this warehouse. The branch total is shown
  /// underneath when the server sends it and it differs, so a shop with one
  /// big warehouse still sees the number it recognises — without that number
  /// being the limit on the transfer.
  static String _availableHelper(WarehouseStockItem item, double available) {
    final String own =
        'المتاح ${WarehouseTransferDialog.formatQty(available)}';
    final double? branch = item.branchQuantityOnHand;
    if (branch == null || (branch - item.quantityOnHand).abs() < 0.001) {
      return own;
    }
    return '$own • رصيد الفرع كله: '
        '${WarehouseTransferDialog.formatQty(branch)}';
  }

  void _addToCart(WarehouseStockItem item, double qty) {
    setState(() {
      final int index =
          _cart.indexWhere((TransferLine l) => l.productId == item.productId);
      if (index >= 0) {
        final TransferLine old = _cart[index];
        _cart[index] = TransferLine(
          productId: old.productId,
          productName: old.productName,
          unitName: old.unitName,
          quantity: old.quantity + qty,
          available: old.available,
        );
      } else {
        _cart.add(TransferLine(
          productId: item.productId,
          productName: item.productName,
          unitName: item.unitName,
          quantity: qty,
          available: item.quantityOnHand,
        ));
      }
      _qty.clear();
      _productId = null;
    });
  }

  Widget _buildCart(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int i = 0; i < _cart.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s3),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${_cart[i].productName} × ${WarehouseTransferDialog.formatQty(_cart[i].quantity)}'
                        '${_cart[i].unitName == null ? '' : ' ${_cart[i].unitName}'}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      if (WarehouseTransferDialog.lineError(_cart[i].quantity, _cart[i].available) != null)
                        Text(
                          WarehouseTransferDialog.lineError(_cart[i].quantity, _cart[i].available)!,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: theme.colorScheme.error),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'حذف',
                  onPressed:
                      _busy ? null : () => setState(() => _cart.removeAt(i)),
                  icon: const Icon(Icons.delete_outline, size: 18),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildResult(BuildContext context, List<WarehouseOption> all) {
    final ThemeData theme = Theme.of(context);
    String nameOf(String? id) => all
        .firstWhere(
          (WarehouseOption w) => w.id == id,
          orElse: () => const WarehouseOption(id: '', name: '—', kind: ''),
        )
        .name;

    final Object? reference = _result?['reference'];
    final Object? count = _result?['items_count'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(Icons.check_circle_outline,
            size: 40, color: theme.colorScheme.primary),
        const SizedBox(height: AppSpacing.s8),
        Text('تم التحويل', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.s6),
        Text('من ${nameOf(_fromId)} إلى ${nameOf(_toId)}',
            style: theme.textTheme.bodyMedium),
        Text('${count ?? _cart.length} صنف', style: theme.textTheme.bodyMedium),
        if (reference != null)
          Text(
            'رقم العملية: ${reference.toString().substring(0, 8)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _WarehouseField extends StatelessWidget {
  const _WarehouseField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<WarehouseOption> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue:
          options.any((WarehouseOption w) => w.id == value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      items: options
          .map((WarehouseOption w) => DropdownMenuItem<String>(
                value: w.id,
                child: Text(w.name, overflow: TextOverflow.ellipsis),
              ))
          .toList(growable: false),
      onChanged: onChanged,
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline,
              size: 18, color: theme.colorScheme.onErrorContainer),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 36, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: AppSpacing.s8),
          Text(title,
              style: theme.textTheme.titleSmall, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.s4),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
