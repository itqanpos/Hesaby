// lib/features/employees/presentation/widgets/salary_form_sheet.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/employee.dart';
import '../../domain/entities/employee_advance.dart';
import '../../domain/entities/employee_salary.dart';
import '../../domain/payroll_calculator.dart';
import '../../../companies/domain/entities/company.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../domain/repositories/employee_salary_repository.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../providers/payroll_providers.dart';
import '../../../../core/money/latin_digits_formatter.dart';

Future<bool?> showSalaryFormSheet({
  required BuildContext context,
  required Employee employee,
  required DateTime salaryMonth,
  EmployeeSalary? existing,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext _) => _SalaryFormSheet(
      employee: employee,
      salaryMonth: salaryMonth,
      existing: existing,
    ),
  );
}

class _SalaryFormSheet extends ConsumerStatefulWidget {
  const _SalaryFormSheet({
    required this.employee,
    required this.salaryMonth,
    this.existing,
  });

  final Employee employee;
  final DateTime salaryMonth;
  final EmployeeSalary? existing;

  @override
  ConsumerState<_SalaryFormSheet> createState() => _SalaryFormSheetState();
}

class _SalaryFormSheetState extends ConsumerState<_SalaryFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _baseController;
  late final TextEditingController _bonusesController;
  late final TextEditingController _deductionsController;
  late final TextEditingController _advancesController;
  late final TextEditingController _notesController;
  late final TextEditingController _overtimeHoursController;
  late final TextEditingController _absenceDaysController;
  late final TextEditingController _paidLeaveDaysController;
  late final TextEditingController _unpaidLeaveDaysController;

  /// دقايق التأخير من سجلات الحضور — تقرير بس، مابتدخلش الحساب.
  int _lateMinutes = 0;

  /// الشيت بيملأ الفورم من مدخلات الشهر مرة واحدة، وبعدها المستخدم يعدّل.
  bool _prefilled = false;

  /// الحقول اللي المستخدم لمسها — مفيش تعبئة فوقها بعد كده.
  final Set<String> _touched = <String>{};

  /// كتابة برمجية جارية: مش بتتحسب لمسة ولا بتعمل setState أثناء build.
  bool _suppressTouch = false;

  String _paymentMethod = 'cash';
  bool _isSaving = false;
  
  // ✅ تعديل: استخدام String لعرض الخطأ الحقيقي
  String? _errorMessage;

  bool get _isEdit => widget.existing != null;
  bool get _isPaid => widget.existing?.isPaid ?? false;

  /// بيملأ أيام الغياب/الإجازات/التأخير من سجلات الحضور — مرة واحدة، وبس
  /// لما يكون راتب جديد. الراتب المحفوظ بيفضل بأرقامه.
  void _prefillFromAttendance(PayrollInputs? inputs) {
    if (inputs == null) return;

    // الأساسي ودقايق التأخير مرة واحدة: المحفوظ على الكشف هو الأولوية، ولو
    // صفر/فاضي بناخده من ملف الموظف.
    if (!_prefilled) {
      _prefilled = true;
      if (_parse(_baseController) <= 0 && inputs.baseSalary > 0) {
        _setText(_baseController, _fmt(inputs.baseSalary));
      }
      _lateMinutes = inputs.lateMinutes;
    }

    // الغياب والإجازات: القيمة المحفوظة على الكشف هي الأولوية، والحقل الفاضي
    // بس بيتعبى من سجلات الحضور — سواء راتب جديد أو مسودة محفوظة.
    // الباقي بيتنفذ كل build: لو البيانات وصلت متأخرة (حضور اتسجل في نفس
    // الجلسة) الحقل لسه فاضي فبيتعبى، ولو المستخدم كتب فيه مبنلمسوش.
    _fillIfEmpty(_absenceDaysController, inputs.absenceDays, 'absence');
    _fillIfEmpty(_paidLeaveDaysController, inputs.paidLeaveDays, 'paidLeave');
    _fillIfEmpty(_unpaidLeaveDaysController, inputs.unpaidLeaveDays, 'unpaidLeave');
    // ساعات الإضافي: مجموع الشهر من سجلات الحضور، والحقل الفاضي بس بيتعبى.
    _fillIfEmpty(_overtimeHoursController, inputs.overtimeHours, 'overtime');
  }

  /// بيملأ الحقل من الحضور لو لسه فاضي — بعد كده المستخدم يعدّل براحته.
  void _fillIfEmpty(TextEditingController controller, double value, String key) {
    if (value <= 0) return;
    if (_touched.contains(key)) return;
    if (controller.text.trim().isNotEmpty) return;
    _setText(controller, _fmt(value));
  }

  /// كتابة برمجية: مش لمسة من المستخدم، ومش بتعمل setState أثناء build.
  void _setText(TextEditingController controller, String value) {
    _suppressTouch = true;
    controller.text = value;
    _suppressTouch = false;
  }

  /// المستخدم كتب/عدّل الحقل: نسجّل اللمسة ونعيد البناء.
  void _edited(String key) {
    if (_suppressTouch) return;
    _touched.add(key);
    _rebuild();
  }

  @override
  void initState() {
    super.initState();
    final EmployeeSalary? s = widget.existing;
    final Employee e = widget.employee;

    _baseController = TextEditingController(
      text: _fmt(s?.baseAmount ?? e.baseSalary),
    );
    _bonusesController = TextEditingController(
      text: s == null ? '' : _fmt(s.bonuses),
    );
    _deductionsController = TextEditingController(
      text: s == null ? '' : _fmt(s.deductions),
    );
    _advancesController = TextEditingController(
      text: s == null ? '' : _fmt(s.advancesDeducted),
    );
    _notesController = TextEditingController(text: s?.notes ?? '');
    _overtimeHoursController = TextEditingController(
      text: s == null || s.overtimeHours == 0 ? '' : _fmt(s.overtimeHours),
    );
    _absenceDaysController = TextEditingController(
      text: s == null || s.absenceDays == 0 ? '' : _fmt(s.absenceDays),
    );
    _paidLeaveDaysController = TextEditingController(
      text: s == null || s.paidLeaveDays == 0 ? '' : _fmt(s.paidLeaveDays),
    );
    _unpaidLeaveDaysController = TextEditingController(
      text: s == null || s.unpaidLeaveDays == 0 ? '' : _fmt(s.unpaidLeaveDays),
    );
    _lateMinutes = s?.lateMinutes ?? 0;
    _paymentMethod = s?.paymentMethod ?? 'cash';

    // الشيت بيتفتح بعد ما الصفحة اتحمّلت بشوية: مدخلات الشهر لازم تتقرا من
    // جديد لحظة الفتح، وإلا حضور اتسجّل في نفس الجلسة ما يوصلش للشيت.
    // (الحقل الفاضي بس بيتعبى — _fillIfEmpty.)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(payrollInputsProvider(
        (employeeId: widget.employee.id, month: widget.salaryMonth),
      ));
    });

    _baseController.addListener(() => _edited('base'));
    _bonusesController.addListener(() => _edited('bonuses'));
    _deductionsController.addListener(() => _edited('deductions'));
    _advancesController.addListener(() => _edited('advances'));
    _overtimeHoursController.addListener(() => _edited('overtime'));
    _absenceDaysController.addListener(() => _edited('absence'));
    _paidLeaveDaysController.addListener(() => _edited('paidLeave'));
    _unpaidLeaveDaysController.addListener(() => _edited('unpaidLeave'));
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _baseController.dispose();
    _bonusesController.dispose();
    _deductionsController.dispose();
    _advancesController.dispose();
    _notesController.dispose();
    _overtimeHoursController.dispose();
    _absenceDaysController.dispose();
    _paidLeaveDaysController.dispose();
    _unpaidLeaveDaysController.dispose();
    super.dispose();
  }

  double _parse(TextEditingController c) =>
      double.tryParse(c.text.trim()) ?? 0;

  /// إعدادات حساب الراتب من الشركة — مفيش رقم ثابت في الشيت.
  PayrollSettings get _settings {
    final Company? c = ref.read(companyContextProvider).currentCompany;
    if (c == null) return const PayrollSettings();
    return PayrollSettings(
      dayBasis: PayrollDayBasis.fromDb(c.payrollDayBasis),
      fixedDays: c.payrollFixedDays,
      overtimeMultiplier: c.overtimeMultiplier,
      absenceDayFactor: c.absenceDayFactor,
      unpaidLeaveFactor: c.unpaidLeaveFactor,
    );
  }

  PayrollInputs get _inputs => PayrollInputs(
        baseSalary: _parse(_baseController),
        daysInMonth: DateUtils.getDaysInMonth(
          widget.salaryMonth.year,
          widget.salaryMonth.month,
        ),
        bonuses: _parse(_bonusesController),
        deductions: _parse(_deductionsController),
        advancesDeducted: _parse(_advancesController),
        overtimeHours: _parse(_overtimeHoursController),
        absenceDays: _parse(_absenceDaysController),
        paidLeaveDays: _parse(_paidLeaveDaysController),
        unpaidLeaveDays: _parse(_unpaidLeaveDaysController),
        lateMinutes: _lateMinutes,
      );

  PayrollBreakdown get _breakdown =>
      PayrollCalculator.compute(inputs: _inputs, settings: _settings);

  double get _net => _breakdown.net;

  static String _fmt(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(2);
  }

  static String? _emptyToNull(String s) {
    final String t = s.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _submit({required bool markPaid}) async {
    FocusScope.of(context).unfocus();
    if (_errorMessage != null) setState(() => _errorMessage = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    // Paying a salary in cash takes money out of the drawer, and the drawer
    // only moves inside an open shift.
    if (markPaid && _paymentMethod == 'cash') {
      final bool ready = await ensureShiftReadyForCash(context, ref);
      if (!ready || !mounted) return;
    }

    setState(() => _isSaving = true);

    try {
      final double base = _parse(_baseController);
      final double bonuses = _parse(_bonusesController);
      final double deductions = _parse(_deductionsController);
      final double advances = _parse(_advancesController);
      final String? notes = _emptyToNull(_notesController.text);
      final PayrollBreakdown breakdown = _breakdown;

      if (_isEdit) {
        await ref.read(salariesProvider.notifier).updateSalary(
              salaryId: widget.existing!.id,
              baseAmount: base,
              bonuses: bonuses,
              deductions: deductions,
              advancesDeducted: advances,
              overtimeHours: _parse(_overtimeHoursController),
              overtimeAmount: breakdown.overtimeAmount,
              absenceDays: _parse(_absenceDaysController),
              absenceDeduction: breakdown.absenceDeduction,
              paidLeaveDays: _parse(_paidLeaveDaysController),
              unpaidLeaveDays: _parse(_unpaidLeaveDaysController),
              unpaidLeaveDeduction: breakdown.unpaidLeaveDeduction,
              lateMinutes: _lateMinutes,
              dayRate: breakdown.dayRate,
              paymentMethod: _paymentMethod,
              notes: notes,
              clearNotes: notes == null,
            );
        if (markPaid && !_isPaid) {
          await ref.read(salariesProvider.notifier).markPaid(
                salaryId: widget.existing!.id,
                paymentMethod: _paymentMethod,
              );
        }
      } else {
        await ref.read(salariesProvider.notifier).create(
              employeeId: widget.employee.id,
              salaryMonth: widget.salaryMonth,
              baseAmount: base,
              bonuses: bonuses,
              deductions: deductions,
              advancesDeducted: advances,
              overtimeHours: _parse(_overtimeHoursController),
              overtimeAmount: breakdown.overtimeAmount,
              absenceDays: _parse(_absenceDaysController),
              absenceDeduction: breakdown.absenceDeduction,
              paidLeaveDays: _parse(_paidLeaveDaysController),
              unpaidLeaveDays: _parse(_unpaidLeaveDaysController),
              unpaidLeaveDeduction: breakdown.unpaidLeaveDeduction,
              lateMinutes: _lateMinutes,
              dayRate: breakdown.dayRate,
              paymentMethod: _paymentMethod,
              paidAt: markPaid ? DateTime.now() : null,
              notes: notes,
            );
      }

    } on SalaryException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        // ✅ عرض تفاصيل الخطأ الحقيقي إن وجدت
        final String raw = e.cause?.toString() ?? e.type.toString();
        _errorMessage = raw.contains('shift_required')
            ? 'لا يمكن صرف راتب كاش بدون وردية مفتوحة. افتح وردية وكمّل.'
            : raw.contains('shift_previous_day_open')
                ? 'فيه وردية مفتوحة من يوم سابق. اقفلها الأول (المعدود والفرق).'
                : raw;
      });
      return;
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = e.toString(); // ✅ عرض الخطأ الحقيقي
      });
      return;
    }
    // الراتب اتسجل (والكاش خرج من الدرج لو markPaid): القفل بره الـtry.
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    final Employee e = widget.employee;

    // مدخلات الشهر من الحضور (بتتقرا مرة واحدة وتملأ الفورم).
    _prefillFromAttendance(
      ref
          .watch(payrollInputsProvider(
            (employeeId: e.id, month: widget.salaryMonth),
          ))
          .valueOrNull,
    );

    final List<EmployeeAdvance> employeeAdvances =
        (ref.watch(advancesProvider).valueOrNull ??
                const <EmployeeAdvance>[])
            .where((EmployeeAdvance a) =>
                a.employeeId == widget.employee.id &&
                !a.isFullyDeducted)
            .toList(growable: false);
    final double totalAvailableAdvances = Money.sum(
      employeeAdvances.map((EmployeeAdvance a) => a.remainingAmount),
    ).toDouble();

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
                  _isEdit ? 'تعديل راتب' : 'إضافة راتب',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  '${e.fullName} · '
                  '${AppFormatters.longMonth(widget.salaryMonth)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.s20),

                if (_isPaid)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _InfoBanner(
                      icon: Icons.check_circle_outline,
                      message:
                          'هذا الراتب مدفوع بالفعل. التعديل لا يعيد الحركة في الخزنة.',
                      color: scheme.primary,
                    ),
                  ),

                _MoneyField(
                  controller: _baseController,
                  label: 'الراتب الأساسي',
                  enabled: !_isSaving && !_isPaid,
                ),
                const SizedBox(height: AppSpacing.s12),

                _MoneyField(
                  controller: _bonusesController,
                  label: 'الحوافز (+)',
                  enabled: !_isSaving && !_isPaid,
                ),
                const SizedBox(height: AppSpacing.s12),

                _MoneyField(
                  controller: _deductionsController,
                  label: 'الخصومات (−)',
                  enabled: !_isSaving && !_isPaid,
                ),
                const SizedBox(height: AppSpacing.s12),

                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _MoneyField(
                      controller: _advancesController,
                      label: 'خصم السلف (−)',
                      enabled: !_isSaving && !_isPaid,
                      helperText: totalAvailableAdvances > 0
                          ? 'المتاح للخصم من السلف: '
                              '${AppFormatters.money(totalAvailableAdvances)}'
                          : 'لا يوجد سلف مفتوحة لهذا الموظف',
                      validator: (String? v) {
                        final String t = (v ?? '').trim();
                        if (t.isEmpty) return null;
                        final double? d = double.tryParse(t);
                        if (d == null || d < 0) return 'قيمة غير صحيحة';
                        if (d > totalAvailableAdvances + 0.01) {
                          return 'المتاح: '
                              '${AppFormatters.money(totalAvailableAdvances)}';
                        }
                        return null;
                      },
                    ),
                    if (!_isPaid && !_isSaving && totalAvailableAdvances > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, right: 8),
                        child: TextButton.icon(
                          onPressed: () {
                            _advancesController.text = _fmt(totalAvailableAdvances);
                          },
                          icon: const Icon(Icons.auto_fix_high, size: 16),
                          label: const Text('خصم كل السلف المتاحة'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s16),

                _NumberField(
                  controller: _overtimeHoursController,
                  label: 'ساعات الإضافي (+)',
                  enabled: !_isSaving && !_isPaid,
                  unit: 'ساعة',
                ),
                const SizedBox(height: AppSpacing.s12),

                _NumberField(
                  controller: _absenceDaysController,
                  label: 'أيام الغياب (−)',
                  enabled: !_isSaving && !_isPaid,
                  unit: 'يوم',
                ),
                const SizedBox(height: AppSpacing.s12),

                _NumberField(
                  controller: _paidLeaveDaysController,
                  label: 'أيام إجازة مدفوعة',
                  enabled: !_isSaving && !_isPaid,
                  unit: 'يوم',
                ),
                const SizedBox(height: AppSpacing.s12),

                _NumberField(
                  controller: _unpaidLeaveDaysController,
                  label: 'أيام إجازة غير مدفوعة (−)',
                  enabled: !_isSaving && !_isPaid,
                  unit: 'يوم',
                ),
                const SizedBox(height: AppSpacing.s16),

                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Column(
                      children: <Widget>[
                        _BreakdownLine(
                          label: 'أجر اليوم',
                          value: AppFormatters.money(_breakdown.dayRate),
                        ),
                        _BreakdownLine(
                          label: 'الإضافي',
                          value: AppFormatters.money(_breakdown.overtimeAmount),
                        ),
                        _BreakdownLine(
                          label: 'خصم الغياب',
                          value: AppFormatters.money(
                            _breakdown.absenceDeduction,
                          ),
                        ),
                        _BreakdownLine(
                          label: 'خصم إجازة غير مدفوعة',
                          value: AppFormatters.money(
                            _breakdown.unpaidLeaveDeduction,
                          ),
                        ),
                        if (_lateMinutes > 0)
                          _BreakdownLine(
                            label: 'التأخير',
                            value: '$_lateMinutes دقيقة',
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),

                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: <Widget>[
                        Text(
                          'الصافي',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          AppFormatters.money(_net),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.s16),

                DropdownButtonFormField<String>(
                  key: ValueKey<String>('pm-$_paymentMethod'),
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
                  onChanged: (_isSaving || _isPaid)
                      ? null
                      : (String? v) {
                          if (v != null) {
                            setState(() => _paymentMethod = v);
                          }
                        },
                ),
                const SizedBox(height: AppSpacing.s12),

                TextFormField(
                  controller: _notesController,
                  enabled: !_isSaving,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                ),

                if (_errorMessage != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.s12),
                  _FailureBanner(message: _errorMessage!), // ✅ عرض الخطأ الحقيقي
                ],

                const SizedBox(height: AppSpacing.s20),

                if (!_isPaid) ...<Widget>[
                  AppButton(
                    label: 'حفظ ودفع',
                    icon: Icons.check_circle_outline,
                    expanded: true,
                    size: AppButtonSize.large,
                    isLoading: _isSaving,
                    onPressed: _isSaving
                        ? null
                        : () => _submit(markPaid: true),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  AppButton(
                    label: 'حفظ كمسودة',
                    icon: Icons.save_outlined,
                    variant: AppButtonVariant.outline,
                    expanded: true,
                    onPressed: _isSaving
                        ? null
                        : () => _submit(markPaid: false),
                  ),
                ] else ...<Widget>[
                  AppButton(
                    label: 'حفظ التعديلات',
                    icon: Icons.save_outlined,
                    expanded: true,
                    size: AppButtonSize.large,
                    isLoading: _isSaving,
                    onPressed: _isSaving
                        ? null
                        : () => _submit(markPaid: false),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MoneyField extends StatelessWidget {
  const _MoneyField({
    required this.controller,
    required this.label,
    required this.enabled,
    this.helperText,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final bool enabled;
  final String? helperText;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: <TextInputFormatter>[
        const LatinDigitsFormatter(),
      ],
      decoration: InputDecoration(
        labelText: label,
        hintText: '0',
        border: const OutlineInputBorder(),
        suffixText: AppFormatters.amountSymbol,
        helperText: helperText,
      ),
      validator: validator ??
          (String? v) {
            final String t = (v ?? '').trim();
            if (t.isEmpty) return null;
            final double? d = double.tryParse(t);
            if (d == null || d < 0) return 'قيمة غير صحيحة';
            return null;
          },
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({
    required this.icon,
    required this.message,
    required this.color,
  });

  final IconData icon;
  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: <Widget>[
            Icon(icon, color: color, size: 20),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onSurface),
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.error_outline, color: scheme.onErrorContainer),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onErrorContainer, fontSize: AppFontSize.f13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.controller,
    required this.label,
    required this.enabled,
    required this.unit,
  });

  final TextEditingController controller;
  final String label;
  final bool enabled;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: <TextInputFormatter>[
        const LatinDigitsFormatter(),
      ],
      decoration: InputDecoration(
        labelText: label,
        hintText: '0',
        border: const OutlineInputBorder(),
        suffixText: unit,
      ),
      validator: (String? v) {
        final String t = (v ?? '').trim();
        if (t.isEmpty) return null;
        final double? d = double.tryParse(t);
        if (d == null || d < 0) return 'قيمة غير صحيحة';
        return null;
      },
    );
  }
}

class _BreakdownLine extends StatelessWidget {
  const _BreakdownLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: AppColors.meta),
          ),
          const Spacer(),
          Text(
            value,
            style: theme.textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
