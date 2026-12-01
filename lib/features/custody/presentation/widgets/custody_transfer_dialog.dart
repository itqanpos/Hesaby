import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../custody_providers.dart';

class CustodyTransferDialog extends ConsumerStatefulWidget {
  final String companyId;
  final String repId;
  final String repName;
  final String direction; // 'assign' | 'return'

  const CustodyTransferDialog({
    super.key,
    required this.companyId,
    required this.repId,
    required this.repName,
    required this.direction,
  });

  @override
  ConsumerState<CustodyTransferDialog> createState() =>
      _CustodyTransferDialogState();
}

class _CustodyTransferDialogState extends ConsumerState<CustodyTransferDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _loading = false;

  bool get _isAssign => widget.direction == 'assign';

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) return;

    setState(() => _loading = true);
    try {
      await ref.read(custodyRepoProvider).transferCash(
            companyId: widget.companyId,
            repId: widget.repId,
            direction: widget.direction,
            amount: amount,
            notes: _notesCtrl.text.trim().isEmpty
                ? null
                : _notesCtrl.text.trim(),
          );
      if (!mounted) return;
      ref.invalidate(custodyRepsProvider(widget.companyId));
      ref.invalidate(custodyRepLedgerProvider((
        companyId: widget.companyId,
        repId: widget.repId,
      )));
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isAssign
              ? 'تم تسليم العهدة بنجاح'
              : 'تم استرجاع العهدة بنجاح'),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(translateCustodyError(e)),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _isAssign ? 'تسليم عهدة نقدية' : 'استرجاع عهدة نقدية';
    final hint = _isAssign
        ? 'المبلغ المراد تسليمه للمندوب'
        : 'المبلغ المراد استرجاعه من المندوب';

    return AlertDialog(
      title: Text(title),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('المندوب: ${widget.repName}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
              decoration: InputDecoration(
                labelText: hint,
                prefixIcon: const Icon(Icons.attach_money),
                border: const OutlineInputBorder(),
              ),
              validator: (v) {
                final d = double.tryParse(v?.trim() ?? '');
                if (d == null) return 'أدخل رقماً صحيحاً';
                if (d <= 0) return 'يجب أن يكون المبلغ أكبر من صفر';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'ملاحظات (اختياري)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _loading ? null : _submit,
          icon: _loading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(_isAssign ? Icons.send : Icons.arrow_back),
          label: Text(_isAssign ? 'تسليم' : 'استرجاع'),
        ),
      ],
    );
  }
}
