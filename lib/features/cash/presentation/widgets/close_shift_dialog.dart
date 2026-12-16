// lib/features/cash/presentation/widgets/close_shift_dialog.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/money/pasted_number.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/money/number_input_formatter.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/shift_totals.dart';
import '../../domain/repositories/cash_repository.dart';
import '../providers/cash_providers.dart';

Future<Shift?> showCloseShiftDialog({required BuildContext context, required Shift shift}) {
  return showDialog<Shift>(context: context, barrierDismissible: false, builder: (_) => _CloseShiftDialog(shift: shift));
}

class _CloseShiftDialog extends ConsumerStatefulWidget {
  const _CloseShiftDialog({required this.shift});
  final Shift shift;
  @override
  ConsumerState<_CloseShiftDialog> createState() => _CloseShiftDialogState();
}

class _CloseShiftDialogState extends ConsumerState<_CloseShiftDialog> {
  final _formKey = GlobalKey<FormState>();
  final _actualController = TextEditingController();
  final _notesController = TextEditingController();
  bool _isSubmitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // الفرق بيتحدّث وأنت بتكتب، مش بعد الحفظ.
    _actualController.addListener(_onTyped);
  }

  void _onTyped() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _actualController.removeListener(_onTyped);
    _actualController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final actual =
        double.tryParse(readPastedNumber(_actualController.text).normalized.trim()) ??
            0;
    setState(() { _isSubmitting = true; _error = null; });
    try {
      final closed = await ref.read(activeShiftProvider.notifier).closeShift(countedCash: actual, notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim());
      if (!mounted) return;
      Navigator.of(context).pop(closed);
    } on CashException catch (e) {
      if (!mounted) return;
      setState(() { _isSubmitting = false; _error = _message(e.type); });
    } on Object {
      if (!mounted) return;
      setState(() { _isSubmitting = false; _error = 'تعذّر إغلاق الوردية. حاول مرة أخرى.'; });
    }
  }

  String _message(CashFailureType t) => switch (t) {
    CashFailureType.network => 'تعذّر الاتصال بالخادم.',
    CashFailureType.unauthorized => 'لا تملك صلاحية إغلاق الوردية.',
    CashFailureType.notFound => 'الوردية غير موجودة.',
    CashFailureType.invalidInput => 'تحقق من المبلغ المُدخل.',
    CashFailureType.invalidResponse => 'تعذّر قراءة البيانات.',
    CashFailureType.shiftRequired => 'لا يمكن تسجيل الحركة بدون وردية مفتوحة. افتح وردية ثم أعد المحاولة.',
    CashFailureType.unknown => 'حدث خطأ غير متوقع.',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    // نفس مصدر التقرير وشاشة الورديات: الافتتاحي + صافي حركات الوردية.
    // مفيش معادلة تانية هنا، ومفيش رقم متوقع مخترع.
    final liveAsync = ref.watch(shiftTransactionsProvider(widget.shift.id));
    final List<CashTransaction>? live = liveAsync.valueOrNull;
    final double? expected = live == null
        ? widget.shift.expectedClosingBalance
        : computeShiftTotals(live).expectedFrom(widget.shift.openingBalance);

    final double? counted = double.tryParse(
      readPastedNumber(_actualController.text).normalized.trim(),
    );
    final double? difference =
        (counted == null || expected == null) ? null : counted - expected;

    return AlertDialog(
      title: Row(children: [Icon(Icons.stop_circle_outlined, color: scheme.error), const SizedBox(width: 8), const Expanded(child: Text('إغلاق الوردية'))]),
      content: Form(
        key: _formKey,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _figure(scheme, 'الرصيد الافتتاحي', AppFormatters.money(widget.shift.openingBalance)),
          const SizedBox(height: 6),
          _figure(
            scheme,
            'المتوقع في الدرج',
            expected == null ? 'جارٍ الحساب…' : AppFormatters.money(expected),
            hint: expected == null
                ? 'بيتحسب من حركات الوردية'
                : 'الافتتاحي + صافي الحركات',
          ),
          const SizedBox(height: 6),
          _figure(
            scheme,
            'الفرق',
            difference == null ? '—' : AppFormatters.money(difference),
            color: difference == null
                ? scheme.onSurfaceVariant
                : difference.abs() <= 0.001
                    ? scheme.onSurfaceVariant
                    : difference > 0
                        ? const Color(0xFF1B7F3B)
                        : scheme.error,
            hint: difference == null
                ? null
                : difference.abs() <= 0.001
                    ? 'مطابق'
                    : difference > 0
                        ? 'زيادة في الدرج'
                        : 'نقص في الدرج',
          ),
          const SizedBox(height: 34),
          TextFormField(
            controller: _actualController,
            enabled: !_isSubmitting,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [PasteSafeNumberInputFormatter()],
            textAlign: TextAlign.center,
            decoration: InputDecoration(labelText: 'النقدية الفعلية', hintText: '0.00', border: OutlineInputBorder(), suffixText: '${AppFormatters.currencySymbol}'),
            validator: (v) {
              final d = double.tryParse(
                  readPastedNumber(v ?? '').normalized.trim());
              if (d == null || d < 0) return 'أدخل مبلغاً صحيحاً';
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _notesController, enabled: !_isSubmitting, maxLines: 2, decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)', border: OutlineInputBorder())),
          if (liveAsync.hasError) ...[
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(10)),
              child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [Icon(Icons.error_outline, color: scheme.onErrorContainer), const SizedBox(width: 8), Expanded(child: Text('تعذّر حساب المتوقع من حركات الوردية. أعد المحاولة قبل الإغلاق.', style: TextStyle(color: scheme.onErrorContainer)))])),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(10)),
              child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [Icon(Icons.error_outline, color: scheme.onErrorContainer), const SizedBox(width: 8), Expanded(child: Text(_error!, style: TextStyle(color: scheme.onErrorContainer)))])),
            ),
          ],
        ]),
      ),
      actions: [
        AppButton(label: 'إلغاء', variant: AppButtonVariant.text, onPressed: _isSubmitting ? null : () => Navigator.of(context).pop()),
        // مفيش إغلاق قبل ما المتوقع يبان: الكاشير بيدخّل الرقم على أساسه،
        // والإغلاق بيسجّل الفرق من نفس الرقم.
        AppButton(label: 'إغلاق الوردية', icon: Icons.check_circle_outline, variant: AppButtonVariant.danger, isLoading: _isSubmitting, onPressed: _isSubmitting || expected == null ? null : _submit),
      ],
    );
  }

  Widget _figure(
    ColorScheme scheme,
    String label,
    String value, {
    Color? color,
    String? hint,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(label, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              if (hint != null)
                Text(hint, style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant.withValues(alpha: 0.7))),
            ],
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: color ?? scheme.onSurface,
          ),
        ),
      ],
    );
  }
}
