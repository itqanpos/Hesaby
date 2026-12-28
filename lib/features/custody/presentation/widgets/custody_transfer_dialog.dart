import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../providers/custody_providers.dart';
import '../../../../../shared/widgets/app_feedback.dart';

class CustodyTransferDialog extends ConsumerStatefulWidget {
  final String repId, repName, direction;
  const CustodyTransferDialog({super.key, required this.repId, required this.repName, required this.direction});

  @override
  ConsumerState<CustodyTransferDialog> createState() => _State();
}

class _State extends ConsumerState<CustodyTransferDialog>
    with SheetErrorHost<CustodyTransferDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _loading = false;
  bool get _isAssign => widget.direction == 'assign';

  @override
  void dispose() { _amountCtrl.dispose(); _notesCtrl.dispose(); super.dispose(); }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) return;
    setState(() => _loading = true);
    try {
      await ref.read(custodyRepsProvider.notifier).transferCash(
        repId: widget.repId, direction: widget.direction,
        amount: amount, notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim());
    } catch (e) {
      if (!mounted) return;
      // الديالوج لسه مفتوح: البانر بتاع الصفحة بيبقى وراه، فالرسالة
      // بتتعرض جوّه الديالوج فوق خانة المبلغ.
      showSheetError(translateCustodyError(e));
      if (mounted) setState(() => _loading = false);
      return;
    }
    // التحويل اتسجل: القفل بره الـtry عشان أي استثناء في الواجهة ما
    // يتحولش لرسالة فشل على عملية نجحت.
    if (!mounted) return;
    setState(() => _loading = false);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(children: [
        Icon(_isAssign ? Icons.send : Icons.arrow_back),
        const SizedBox(width: AppSpacing.s8),
        Expanded(child: Text(_isAssign ? 'تسليم نقدي' : 'استرجاع نقدي')),
      ]),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          buildSheetError(),
          Form(
        key: _formKey,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('المندوب: ${widget.repName}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: AppSpacing.s6),
          // The transfer moves cash, so the database refuses it without an open
          // shift. Say so before the user types an amount, not after.
          Row(children: [
            Icon(Icons.info_outline, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(width: AppSpacing.s6),
            Expanded(
              child: Text('تحويل العهدة بيتطلب وردية مفتوحة. لو مفتحتهاش، افتحها الأول.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
          ]),
          const SizedBox(height: AppSpacing.s12),
          TextFormField(
            controller: _amountCtrl, autofocus: true, enabled: !_loading,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'المبلغ', prefixIcon: Icon(Icons.attach_money),
              border: OutlineInputBorder()),
            validator: (v) {
              final d = double.tryParse((v ?? '').trim());
              if (d == null) return 'أدخل رقماً';
              if (d <= 0) return 'يجب أن يكون أكبر من صفر';
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.s12),
          TextField(
            controller: _notesCtrl, maxLines: 2, enabled: !_loading,
            decoration: const InputDecoration(labelText: 'ملاحظات', border: OutlineInputBorder()),
          ),
        ]),
          ),
        ],
      ),
      actions: [
        AppButton(label: 'إلغاء', variant: AppButtonVariant.text,
          onPressed: _loading ? null : () => Navigator.pop(context)),
        AppButton(label: _isAssign ? 'تسليم' : 'استرجاع',
          icon: _isAssign ? Icons.send : Icons.arrow_back,
          isLoading: _loading, onPressed: _loading ? null : _submit),
      ],
    );
  }
}
