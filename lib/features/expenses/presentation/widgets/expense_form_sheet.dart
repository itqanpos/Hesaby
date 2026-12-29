// lib/features/expenses/presentation/widgets/expense_form_sheet.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../cash/domain/entities/cash_entities.dart';
import '../../../cash/presentation/providers/cash_providers.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../../domain/entities/expense.dart';
import '../../domain/repositories/expense_repository.dart';
import '../providers/expense_providers.dart';
import '../../../../core/money/latin_digits_formatter.dart';

/// Bottom sheet to add or edit an expense.
///
/// Returns `true` on successful save.
Future<bool?> showExpenseFormSheet({
  required BuildContext context,
  Expense? existing,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext _) => _ExpenseFormSheet(existing: existing),
  );
}

class _ExpenseFormSheet extends ConsumerStatefulWidget {
  const _ExpenseFormSheet({this.existing});

  final Expense? existing;

  @override
  ConsumerState<_ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends ConsumerState<_ExpenseFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _descriptionController;
  late final TextEditingController _amountController;
  late final TextEditingController _referenceController;
  late final TextEditingController _notesController;

  late DateTime _expenseDate;
  String? _categoryId;
  String _paymentMethod = 'cash';
  bool _isSubmitting = false;
  
  // ⬇️ متغيرات لإظهار رسالة الخطأ
  ExpenseFailureType? _failure;
  String? _customError;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final Expense? e = widget.existing;
    _descriptionController =
        TextEditingController(text: e?.description ?? '');
    _amountController = TextEditingController(
      text: e == null ? '' : _fmtNum(e.amount),
    );
    _referenceController = TextEditingController(text: e?.reference ?? '');
    _notesController = TextEditingController(text: e?.notes ?? '');
    _expenseDate = e?.expenseDate ?? DateTime.now();
    _categoryId = e?.categoryId;
    _paymentMethod = e?.paymentMethod ?? 'cash';

    _amountController.addListener(_onAmountChanged);
  }

  @override
  void dispose() {
    _amountController.removeListener(_onAmountChanged);
    _descriptionController.dispose();
    _amountController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _onAmountChanged() {
    if (mounted) {
      setState(() {
        _customError = null;
        _failure = null;
      });
    }
  }

  static String _fmtNum(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(2);
  }

  static String? _emptyToNull(String s) {
    final String t = s.trim();
    return t.isEmpty ? null : t;
  }

  // ⬇️ دالة لتحويل طريقة الدفع النصية إلى نوع الحساب في الخزنة
  CashAccountType _mapPaymentMethodToAccountType(String method) {
    switch (method) {
      case 'cash':
        return CashAccountType.cash;
      case 'card':
        return CashAccountType.card;
      case 'bank_transfer':
        return CashAccountType.bank;
      case 'instapay':
        return CashAccountType.instapay;
      default:
        return CashAccountType.other;
    }
  }

  Future<void> _pickDate() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _expenseDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) {
      setState(() => _expenseDate = picked);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_failure != null) setState(() => _failure = null);
    if (_customError != null) setState(() => _customError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final double amount = double.tryParse(_amountController.text.trim()) ?? 0;

    // ⬇️ التحقق من الرصيد المتاح (فقط عند إضافة مصروف جديد، وليس عند التعديل لتجنب التعقيد)
    if (!_isEdit) {
      final overview = ref.read(cashOverviewProvider).valueOrNull;
      if (overview != null) {
        final targetType = _mapPaymentMethodToAccountType(_paymentMethod);
        double currentBalance = 0.0;

        for (final balance in overview.balances) {
          if (balance.account.type == targetType) {
            currentBalance = balance.balance;
            break;
          }
        }

        if (amount > currentBalance) {
          setState(() {
            _customError = 'الرصيد غير كافٍ في الحساب المختار. المتاح: ${AppFormatters.money(currentBalance)}';
          });
          return;
        }
      }
    }

    // A cash expense takes money out of the drawer, and the drawer only moves
    // inside an open shift. Ask before saving instead of after the refusal.
    if (_mapPaymentMethodToAccountType(_paymentMethod) == CashAccountType.cash) {
      final bool ready = await ensureShiftReadyForCash(context, ref);
      if (!ready || !mounted) return;
    }

    setState(() => _isSubmitting = true);

    try {
      if (_isEdit) {
        await ref.read(expensesProvider.notifier).updateExpense(
              expenseId: widget.existing!.id,
              categoryId: _categoryId,
              clearCategory: _categoryId == null,
              description: _descriptionController.text.trim(),
              amount: amount,
              expenseDate: _expenseDate,
              paymentMethod: _paymentMethod,
              reference: _emptyToNull(_referenceController.text),
              clearReference: _emptyToNull(_referenceController.text) == null,
              notes: _emptyToNull(_notesController.text),
              clearNotes: _emptyToNull(_notesController.text) == null,
            );
      } else {
        await ref.read(expensesProvider.notifier).create(
              categoryId: _categoryId,
              description: _descriptionController.text.trim(),
              amount: amount,
              expenseDate: _expenseDate,
              paymentMethod: _paymentMethod,
              reference: _emptyToNull(_referenceController.text),
              notes: _emptyToNull(_notesController.text),
            );
      }

    } on ExpenseException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failure = e.type;
      });
      return;
    } on Object {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failure = ExpenseFailureType.unknown;
      });
      return;
    }
    // المصروف اتسجل: القفل بره الـtry.
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    final AsyncValue<List<CashCategory>> categoriesAsync =
        ref.watch(cashCategoriesProvider);
    final List<CashCategory> expenseCategories =
        (categoriesAsync.valueOrNull ?? const <CashCategory>[])
            .where((CashCategory c) => c.kind == CashCategoryKind.expense)
            .toList(growable: false);

    final double? enteredAmount =
        double.tryParse(_amountController.text.trim());

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  _isEdit ? 'تعديل المصروف' : 'إضافة مصروف',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  'سيُسجَّل تلقائيًا كحركة صادر في الخزنة.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.s20),

                TextFormField(
                  controller: _descriptionController,
                  enabled: !_isSubmitting,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'الوصف *',
                    hintText: 'فاتورة كهرباء شهر أكتوبر',
                    border: OutlineInputBorder(),
                  ),
                  validator: (String? v) {
                    final String t = (v ?? '').trim();
                    if (t.isEmpty) return 'الرجاء إدخال وصف المصروف';
                    if (t.length > 300) return 'الوصف طويل جدًا';
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.s12),

                TextFormField(
                  controller: _amountController,
                  enabled: !_isSubmitting,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: <TextInputFormatter>[
                    const LatinDigitsFormatter(),
                  ],
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  decoration: InputDecoration(
                    labelText: 'المبلغ *',
                    hintText: '0',
                    border: OutlineInputBorder(),
                    suffixText: AppFormatters.amountSymbol,
                  ),
                  validator: (String? v) {
                    final double? d = double.tryParse((v ?? '').trim());
                    if (d == null || d <= 0) return 'أدخل مبلغًا صحيحًا';
                    return null;
                  },
                ),

                if (enteredAmount != null && enteredAmount > 0) ...<Widget>[
                  const SizedBox(height: AppSpacing.s6),
                  _AmountPreview(amount: enteredAmount),
                ],

                const SizedBox(height: AppSpacing.s12),

                DropdownButtonFormField<String>(
                  key: ValueKey<String>('category-${_categoryId ?? ''}'),
                  initialValue: _categoryId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'التصنيف (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                  items: <DropdownMenuItem<String>>[
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('بدون تصنيف'),
                    ),
                    for (final CashCategory c in expenseCategories)
                      DropdownMenuItem<String>(
                        value: c.id,
                        child: Text(c.name),
                      ),
                  ],
                  onChanged: _isSubmitting
                      ? null
                      : (String? v) => setState(() => _categoryId = v),
                ),
                const SizedBox(height: AppSpacing.s12),

                DropdownButtonFormField<String>(
                  key: ValueKey<String>('method-$_paymentMethod'),
                  initialValue: _paymentMethod,
                  decoration: const InputDecoration(
                    labelText: 'طريقة الدفع',
                    border: OutlineInputBorder(),
                  ),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'cash',
                      child: Text('نقدي'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'card',
                      child: Text('بطاقة'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'instapay',
                      child: Text('InstaPay'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'bank_transfer',
                      child: Text('تحويل بنكي'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'other',
                      child: Text('أخرى'),
                    ),
                  ],
                  onChanged: _isSubmitting
                      ? null
                      : (String? v) {
                          if (v != null) {
                            setState(() {
                              _paymentMethod = v;
                              _customError = null; // مسح الخطأ عند تغيير الحساب
                            });
                          }
                        },
                ),
                const SizedBox(height: AppSpacing.s12),

                InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: _isSubmitting ? null : _pickDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'التاريخ',
                      border: OutlineInputBorder(),
                      suffixIcon: Icon(Icons.calendar_today_outlined),
                    ),
                    child: Text(AppFormatters.date(_expenseDate)),
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),

                TextFormField(
                  controller: _referenceController,
                  enabled: !_isSubmitting,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'المرجع (اختياري)',
                    hintText: 'رقم فاتورة، رقم عملية…',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),

                TextFormField(
                  controller: _notesController,
                  enabled: !_isSubmitting,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                ),

                // ⬇️ عرض رسالة الخطأ
                if (_customError != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.s12),
                  _FailureBanner(message: _customError!),
                ] else if (_failure != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.s12),
                  _FailureBanner(message: _failureMessage(_failure!)),
                ],

                const SizedBox(height: AppSpacing.s20),

                AppButton(
                  label: _isEdit ? 'حفظ التعديلات' : 'تسجيل المصروف',
                  icon: Icons.check_circle_outline,
                  expanded: true,
                  size: AppButtonSize.large,
                  isLoading: _isSubmitting,
                  onPressed: _isSubmitting ? null : _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ... (باقي كلاسات _AmountPreview و _FailureBanner ودالة _failureMessage كما هي بدون تغيير) ...
class _AmountPreview extends StatelessWidget {
  const _AmountPreview({required this.amount});
  final double amount;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    const Color tone = AppColors.dangerRich;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tone.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: <Widget>[
            const Icon(Icons.arrow_upward, size: 16, color: tone),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Text(
                'سيُسجَّل صادر',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tone,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '− ${AppFormatters.money(amount)}',
              style: theme.textTheme.titleSmall?.copyWith(
                color: tone,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FailureBanner extends StatelessWidget {
  const _FailureBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: <Widget>[
            Icon(Icons.error_outline, color: scheme.onErrorContainer),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _failureMessage(ExpenseFailureType type) => switch (type) {
      ExpenseFailureType.network =>
        'تعذّر الاتصال بالخادم. تحقق من اتصالك.',
      ExpenseFailureType.unauthorized =>
        'لا تملك صلاحية إدارة المصروفات.',
      ExpenseFailureType.notFound => 'المصروف غير موجود.',
      ExpenseFailureType.invalidInput => 'تحقق من البيانات المُدخلة.',
      ExpenseFailureType.shiftRequired =>
        'لا يمكن تسجيل مصروف كاش بدون وردية مفتوحة. افتح وردية وكمّل.',
      ExpenseFailureType.invalidResponse =>
        'تعذّر قراءة البيانات من الخادم.',
      ExpenseFailureType.unknown => 'حدث خطأ غير متوقع. حاول مرة أخرى.',
    };
