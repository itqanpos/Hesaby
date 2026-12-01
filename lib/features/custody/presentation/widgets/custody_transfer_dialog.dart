// lib/features/custody/presentation/widgets/custody_transfer_dialog.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/app_button.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../providers/custody_providers.dart';

class CustodyTransferDialog extends ConsumerStatefulWidget {
  final String repId;
  final String repName;
  final String direction; // 'assign' | 'return'

  const CustodyTransferDialog({
    super.key,
    required this.repId,
    required this.repName,
    required this.direction,
  });

  @override
  ConsumerState<CustodyTransferDialog> createState() =>
      _CustodyTransferDialogState();
}

class _CustodyTransferDialogState
    extends ConsumerState<CustodyTransferDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  bool _loading = false;

  bool get _isAssign => widget.direction == 'assign';

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final double? amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) return;

    setState(() => _loading = true);
    try {
      await ref.read(custodyRepsProvider.notifier).transferCash(
            repId: widget.repId,
            direction: widget.direction,
            amount: amount,
            notes: _notesCtrl.text.trim().isEmpty
                ? null
                : _notesCtrl.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(translateCustodyError(e)),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String title = _isAssign ? 'تسليم عهدة نقدية' : 'استرجاع عهدة نقدية';
    final String hint =
        _isAssign ? 'المبلغ المراد تسليمه' : 'المبلغ المراد استرجاعه';

    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(_isAssign ? Icons.send : Icons.arrow_back),
          const SizedBox(width: 8),
          Expanded(child: Text(title)),
        ],
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'المندوب: ${widget.repName}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
              enabled: !_loading,
              decoration: InputDecoration(
                labelText: hint,
                prefixIcon: const Icon(Icons.attach_money),
                border: const OutlineInputBorder(),
              ),
              validator: (String? v) {
                final double? d = double.tryParse((v ?? '').trim());
                if (d == null) return 'أدخل رقماً صحيحاً';
                if (d <= 0) return 'يجب أن يكون أكبر من صفر';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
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
