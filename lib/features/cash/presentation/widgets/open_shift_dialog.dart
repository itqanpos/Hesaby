// lib/features/cash/presentation/widgets/open_shift_dialog.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/repositories/cash_repository.dart';
import '../providers/cash_providers.dart';
import '../../../../core/utils/formatters.dart';

Future<Shift?> showOpenShiftDialog({required BuildContext context}) {
  return showDialog<Shift>(context: context, barrierDismissible: false, builder: (_) => const _OpenShiftDialog());
}

class _OpenShiftDialog extends ConsumerStatefulWidget {
  const _OpenShiftDialog();
  @override
  ConsumerState<_OpenShiftDialog> createState() => _OpenShiftDialogState();
}

class _OpenShiftDialogState extends ConsumerState<_OpenShiftDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  bool _isSubmitting = false;
  String? _error;

  @override
  void dispose() { _amountController.dispose(); super.dispose(); }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final opening = double.tryParse(_amountController.text.trim()) ?? 0;
    setState(() { _isSubmitting = true; _error = null; });
    Shift? opened;
    try {
      opened = await ref.read(activeShiftProvider.notifier).openShift(openingBalance: opening);
    } on CashException catch (e) {
      if (!mounted) return;
      setState(() { _isSubmitting = false; _error = _message(e.type); });
      return;
    } on Object {
      if (!mounted) return;
      setState(() { _isSubmitting = false; _error = 'تعذّر فتح الوردية. حاول مرة أخرى.'; });
      return;
    }
    // الوردية اتفتحت في القاعدة: القفل بره الـtry عشان مفيش رسالة فشل
    // على عملية نجحت.
    if (!mounted) return;
    Navigator.of(context).pop(opened);
  }

  String _message(CashFailureType t) => switch (t) {
    CashFailureType.network => 'تعذّر الاتصال بالخادم.',
    CashFailureType.unauthorized => 'لا تملك صلاحية فتح وردية.',
    CashFailureType.notFound => 'الحساب غير موجود.',
    CashFailureType.invalidInput => 'تحقق من المبلغ المُدخل.',
    CashFailureType.invalidResponse => 'تعذّر قراءة البيانات.',
    CashFailureType.shiftRequired => 'لا يمكن تسجيل الحركة بدون وردية مفتوحة. افتح وردية ثم أعد المحاولة.',
    CashFailureType.unknown => 'حدث خطأ غير متوقع.',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(children: [Icon(Icons.play_arrow, color: scheme.primary), const SizedBox(width: AppSpacing.s8), const Expanded(child: Text('فتح وردية جديدة'))]),
      content: Form(
        key: _formKey,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('أدخل مبلغ النقدية الافتتاحي (الموجود في الدرج حالياً).'),
          const SizedBox(height: AppSpacing.s16),
          TextFormField(
            controller: _amountController,
            enabled: !_isSubmitting,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            textAlign: TextAlign.center,
            decoration: InputDecoration(labelText: 'الرصيد الافتتاحي', hintText: '0.00', border: OutlineInputBorder(), suffixText: AppFormatters.amountSymbol),
            validator: (v) {
              final d = double.tryParse((v ?? '').trim());
              if (d == null || d < 0) return 'أدخل مبلغاً صحيحاً';
              return null;
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.s12),
            DecoratedBox(
              decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(10)),
              child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [Icon(Icons.error_outline, color: scheme.onErrorContainer), const SizedBox(width: AppSpacing.s8), Expanded(child: Text(_error!, style: TextStyle(color: scheme.onErrorContainer)))])),
            ),
          ],
        ]),
      ),
      actions: [
        AppButton(label: 'إلغاء', variant: AppButtonVariant.text, onPressed: _isSubmitting ? null : () => Navigator.of(context).pop()),
        AppButton(label: 'فتح الوردية', icon: Icons.play_arrow, isLoading: _isSubmitting, onPressed: _isSubmitting ? null : _submit),
      ],
    );
  }
}
