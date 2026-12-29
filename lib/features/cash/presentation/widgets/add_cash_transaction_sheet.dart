// lib/features/cash/presentation/widgets/add_cash_transaction_sheet.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../app/theme/app_colors.dart';
import '../../../accounting/domain/entities/gl_account.dart';
import '../../../accounting/presentation/providers/accounting_providers.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/repositories/cash_repository.dart';
import '../providers/cash_providers.dart';
import 'shift_gate.dart';
import '../../../../core/money/latin_digits_formatter.dart';

Future<CashTransaction?> showAddCashTransactionSheet({
  required BuildContext context,
  String? initialAccountId,
  CashDirection initialDirection = CashDirection.inFlow,
}) {
  return showModalBottomSheet<CashTransaction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext _) => _AddCashTransactionSheet(
      initialAccountId: initialAccountId,
      initialDirection: initialDirection,
    ),
  );
}

class _AddCashTransactionSheet extends ConsumerStatefulWidget {
  const _AddCashTransactionSheet({
    required this.initialAccountId,
    required this.initialDirection,
  });

  final String? initialAccountId;
  final CashDirection initialDirection;

  @override
  ConsumerState<_AddCashTransactionSheet> createState() =>
      _AddCashTransactionSheetState();
}

/// رأس المال: الافتراضي للحركة **الواردة** (صاحب المحل بيحط فلوس).
const String _capitalCode = '3101';

/// «مصروفات عمومية»: الافتراضي للحركة **الصادرة**.
///
/// كان الافتراضي للاتجاهين 3101، فأي صرف يدوي كان بيترحّل Dr 3101 / Cr 1101:
/// المصروف بيتخصم من رأس المال ومش بيوصل قائمة الدخل. 5201 حساب مصروف حقيقي،
/// فالصرف بيظهر في قائمة الدخل من أول لحظة لحد ما حد يختار تصنيف أدق.
/// (1299 «حركات خزنة غير مصنفة» كان الاختيار الأول، واترفض: حساب أصول،
/// فالمصروف كان هيفضل برّه قائمة الدخل.)
const String _expenseCode = '5201';

/// الافتراضي للطرف المقابل حسب اتجاه الحركة.
///
/// فلوس داخلة = رأس المال (3101): صاحب المحل بيحط فلوس. فلوس خارجة = 5201
/// «مصروفات عمومية»: الصرف بيظهر في قائمة الدخل ومابيتخصمش من رأس المال.
String defaultCashCounterpartFor(CashDirection direction) =>
    direction == CashDirection.inFlow ? _capitalCode : _expenseCode;

/// الطرف المقابل بعد ما المستخدم يغيّر الاتجاه.
///
/// بيتغيّر مع الاتجاه بس لو لسه على الافتراضي؛ لو المستخدم اختار حساب بنفسه
/// (5201 مثلاً) اختياره بيفضل زي ما هو.
String cashCounterpartAfterDirectionChange({
  required String current,
  required CashDirection next,
}) =>
    (current == _capitalCode || current == _expenseCode)
        ? defaultCashCounterpartFor(next)
        : current;

class _AddCashTransactionSheetState
    extends ConsumerState<_AddCashTransactionSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _referenceController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  /// الطرف المقابل للحركة اليدوية: 3101 للوارد و5201 للصادر. القيمة بتتحفظ
  /// على الحركة وبتحدد الحساب اللي بتترحّل عليه.
  String _counterpartCode = _capitalCode;

  late CashDirection _direction;
  String? _accountId;
  String? _categoryId;
  bool _isSubmitting = false;
  
  // ⬇️ متغيرات لإظهار رسالة الخطأ
  CashFailureType? _failure;
  String? _customError;

  @override
  void initState() {
    super.initState();
    _direction = widget.initialDirection;
    _counterpartCode = _defaultCounterpartFor(_direction);
    _accountId = widget.initialAccountId;
    _amountController.addListener(_onAmountChanged);
  }

  @override
  void dispose() {
    _amountController.removeListener(_onAmountChanged);
    _amountController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  static String _defaultCounterpartFor(CashDirection direction) =>
      defaultCashCounterpartFor(direction);

  void _onAmountChanged() {
    if (mounted) {
      setState(() {
        _customError = null;
        _failure = null;
      });
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (!(_formKey.currentState?.validate() ?? false)) return;

    final String? accountId = _accountId;
    if (accountId == null) {
      setState(() => _failure = CashFailureType.invalidInput);
      return;
    }

    final double amount = double.tryParse(_amountController.text.trim()) ?? 0;
    if (amount <= 0) {
      setState(() => _failure = CashFailureType.invalidInput);
      return;
    }

    // ⬇️ التحقق من الرصيد المتاح (فقط إذا كانت الحركة صادر)
    // المتاح هو نقد درج الوردية المفتوحة (افتتاحي + وارد − صادر)، مش الرصيد
    // التراكمي للحساب: التراكمي بيخصم كل تاريخ الحساب فيرفض أي مصروف.
    if (_direction == CashDirection.outFlow) {
      final double? available = await ref.read(shiftAvailableCashProvider.future);

      if (available != null && amount > available) {
        if (!mounted) return;
        setState(() {
          _customError =
              'الرصيد غير كافٍ. المتاح في درج الوردية: ${AppFormatters.money(available)}';
        });
        return; // إيقاف العملية
      }
    }

    setState(() {
      _isSubmitting = true;
      _failure = null;
      _customError = null;
    });

    try {
      await ref.read(cashTransactionsProvider.notifier).addManual(
            accountId: accountId,
            categoryId: _categoryId,
            direction: _direction,
            amount: amount,
            reference: _emptyToNull(_referenceController.text),
            notes: _emptyToNull(_notesController.text),
            transactionDate: DateTime.now(),
            counterpartCode: _counterpartCode,
          );
    } on CashException catch (e) {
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
        _failure = CashFailureType.unknown;
      });
      return;
    }

    // الحركة اتسجلت في القاعدة: ممنوع أي رسالة فشل بعد كده. القفل بره
    // الـtry عشان أي استثناء في الواجهة ما يتحولش لبانر «تعذّر إتمام العملية»
    // والكاشير يعيد الحركة فتتخصم مرتين.
    if (!mounted) return;
    Navigator.of(context).pop(null);
  }

  static String? _emptyToNull(String s) {
    final String t = s.trim();
    return t.isEmpty ? null : t;
  }

  /// الحساب الافتراضي، بالترتيب: خزنة الوردية المفتوحة ← الخزنة الرئيسية
  /// للشركة ← أكبر رصيد. وكلهم لازم يكونوا حسابات نقدية موجودة فعلًا.
  String? _defaultAccountId(List<CashAccount> accounts) {
    final Set<String> ids = <String>{for (final CashAccount a in accounts) a.id};
    final List<TreasuryBalance> treasuries =
        ref.watch(treasuryBalancesProvider).valueOrNull ??
            const <TreasuryBalance>[];
    final Shift? shift = ref.watch(activeShiftProvider).valueOrNull;

    String? fromTreasuries(Iterable<TreasuryBalance> rows) {
      for (final TreasuryBalance t in rows) {
        final String? id = t.cashAccountId;
        if (id != null && ids.contains(id)) return id;
      }
      return null;
    }

    if (shift?.branchId != null) {
      final String? branch = fromTreasuries(
        treasuries.where(
          (TreasuryBalance t) => t.kind == 'main' && t.branchId == shift!.branchId,
        ),
      );
      if (branch != null) return branch;
    }

    final String? main = fromTreasuries(
      treasuries.where((TreasuryBalance t) => t.kind == 'main'),
    );
    if (main != null) return main;

    final CashOverview? overview = ref.watch(cashOverviewProvider).valueOrNull;
    if (overview != null && overview.balances.isNotEmpty) {
      final List<CashAccountBalance> sorted = <CashAccountBalance>[
        ...overview.balances,
      ]..sort(
          (CashAccountBalance a, CashAccountBalance b) =>
              b.balance.compareTo(a.balance),
        );
      if (ids.contains(sorted.first.account.id)) return sorted.first.account.id;
    }
    return null;
  }

  double _balanceOf(String accountId) {
    final CashOverview? overview = ref.watch(cashOverviewProvider).valueOrNull;
    if (overview == null) return 0;
    for (final CashAccountBalance b in overview.balances) {
      if (b.account.id == accountId) return b.balance;
    }
    return 0;
  }

  /// قائمة «الطرف المقابل»: كل الحسابات القابلة للترحيل في شجرة الشركة،
  /// ورأس المال أولها.
  Widget _counterpartField() {
    final List<GlAccount> accounts = ref
            .watch(glAccountsProvider)
            .valueOrNull
            ?.where((GlAccount a) => a.isPostable)
            .toList(growable: false) ??
        const <GlAccount>[];
    final List<GlAccount> sorted = <GlAccount>[
      ...accounts.where((GlAccount a) => a.code == _capitalCode),
      ...accounts.where((GlAccount a) => a.code != _capitalCode),
    ];
    final bool hasCapital =
        sorted.any((GlAccount a) => a.code == _capitalCode);

    return DropdownButtonFormField<String>(
      key: ValueKey<String>('counterpart-$_counterpartCode'),
      initialValue: _counterpartCode,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'الطرف المقابل',
        border: OutlineInputBorder(),
      ),
      items: <DropdownMenuItem<String>>[
        if (!hasCapital)
          const DropdownMenuItem<String>(
            value: _capitalCode,
            child: Text('3101 — رأس المال'),
          ),
        for (final GlAccount a in sorted)
          DropdownMenuItem<String>(
            value: a.code,
            child: Text('${a.code} — ${a.name}'),
          ),
      ],
      onChanged: _isSubmitting
          ? null
          : (String? v) => setState(
                () => _counterpartCode = v ?? _capitalCode,
              ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    final AsyncValue<List<CashAccount>> accountsAsync = ref.watch(cashAccountsProvider);
    final AsyncValue<List<CashCategory>> categoriesAsync = ref.watch(cashCategoriesProvider);

    final List<CashAccount> accounts = accountsAsync.valueOrNull ?? const <CashAccount>[];

    if (_accountId == null && accounts.isNotEmpty) {
      // كان `accounts.first.id` — أول حساب في القايمة، بترتيب مالوش علاقة
      // بالخزنة ولا بالوردية ولا بالرصيد. النتيجة إن الكاشير يسجّل حركة على
      // حساب تاني («الخزنة النقدية» 539.75 بدل درج الفرع 44,462.75).
      _accountId = _defaultAccountId(accounts) ?? accounts.first.id;
    }

    final List<CashCategory> categories =
        (categoriesAsync.valueOrNull ?? const <CashCategory>[])
            .where((CashCategory c) {
      final bool isIncome = c.kind == CashCategoryKind.income;
      final bool isExpense = c.kind == CashCategoryKind.expense;
      return _direction == CashDirection.inFlow ? isIncome : isExpense;
    }).toList(growable: false);

    final double? enteredAmount = double.tryParse(_amountController.text.trim());

    // ⬇️ المتاح المعروض: نقد درج الوردية لو فيه وردية مفتوحة، وإلا رصيد الحساب.
    final double? shiftAvailable = ref.watch(shiftAvailableCashProvider).valueOrNull;
    double? currentBalance = shiftAvailable;
    if (currentBalance == null) {
      final overview = ref.watch(cashOverviewProvider).valueOrNull;
      if (overview != null && _accountId != null) {
        for (final b in overview.balances) {
          if (b.account.id == _accountId) {
            currentBalance = b.balance;
            break;
          }
        }
      }
    }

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
                  'إضافة حركة خزنة',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  'سجّل عملية نقدية أو بطاقة يدويًا',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.s20),

                SegmentedButton<CashDirection>(
                  segments: const <ButtonSegment<CashDirection>>[
                    ButtonSegment<CashDirection>(
                      value: CashDirection.inFlow,
                      label: Text('وارد'),
                      icon: Icon(Icons.arrow_downward, size: 16),
                    ),
                    ButtonSegment<CashDirection>(
                      value: CashDirection.outFlow,
                      label: Text('صادر'),
                      icon: Icon(Icons.arrow_upward, size: 16),
                    ),
                  ],
                  selected: <CashDirection>{_direction},
                  onSelectionChanged: _isSubmitting
                      ? null
                      : (Set<CashDirection> s) {
                          setState(() {
                            // الافتراضي بيتبع الاتجاه، إلا لو المستخدم اختار
                            // طرف مقابل بنفسه — اختياره مايتلغيش.
                            _counterpartCode =
                                cashCounterpartAfterDirectionChange(
                              current: _counterpartCode,
                              next: s.first,
                            );
                            _direction = s.first;
                            _categoryId = null;
                            _customError = null;
                          });
                        },
                ),
                const SizedBox(height: AppSpacing.s16),

                if (accounts.isEmpty)
                  const _EmptyHint(
                    message: 'لا توجد حسابات. تواصل مع المالك.',
                  )
                else ...[
                  DropdownButtonFormField<String>(
                    key: ValueKey<String>('account-${_accountId ?? ''}'),
                    initialValue: _accountId,
                    decoration: InputDecoration(
                      labelText: 'الحساب',
                      border: const OutlineInputBorder(),
                      // ⬇️ عرض الرصيد المتاح أسفل اسم الحساب
                      helperText: currentBalance != null 
                          ? 'الرصيد المتاح: ${AppFormatters.money(currentBalance)}'
                          : null,
                    ),
                    isExpanded: true,
                    items: <DropdownMenuItem<String>>[
                      for (final CashAccount a in accounts)
                        DropdownMenuItem<String>(
                          value: a.id,
                          // رصيد كل حساب جنبه: لو الاختيار غلط، الرقم الغلط
                          // بيبان في نفس اللحظة بدل ما يتسجّل بصمت.
                          child: Text(
                            '${a.name} · ${AppFormatters.moneyPlain(_balanceOf(a.id))}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _isSubmitting
                        ? null
                        : (String? v) => setState(() {
                          _accountId = v;
                          _customError = null;
                        }),
                  ),
                ],
                const SizedBox(height: AppSpacing.s12),

                TextFormField(
                  controller: _amountController,
                  enabled: !_isSubmitting,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: <TextInputFormatter>[
                    const LatinDigitsFormatter(),
                  ],
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  decoration: InputDecoration(
                    labelText: 'المبلغ',
                    hintText: '0.00',
                    border: OutlineInputBorder(),
                    suffixText: AppFormatters.amountSymbol,
                  ),
                  validator: (String? v) {
                    final double? d = double.tryParse((v ?? '').trim());
                    if (d == null || d <= 0) {
                      return 'أدخل مبلغًا صحيحًا';
                    }
                    return null;
                  },
                ),

                if (enteredAmount != null && enteredAmount > 0) ...<Widget>[
                  const SizedBox(height: AppSpacing.s6),
                  _AmountPreview(
                    amount: enteredAmount,
                    isIncome: _direction == CashDirection.inFlow,
                  ),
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
                    for (final CashCategory c in categories)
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

                _counterpartField(),
                const SizedBox(height: AppSpacing.s12),

                TextFormField(
                  controller: _referenceController,
                  enabled: !_isSubmitting,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'المرجع (اختياري)',
                    hintText: 'رقم عملية، اسم مورد…',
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

                // ⬇️ عرض رسالة الخطأ (سواء كان رصيد غير كافٍ أو خطأ من السيرفر)
                if (_customError != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.s12),
                  _FailureBanner(message: _customError!),
                ] else if (_failure != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.s12),
                  if (_failure == CashFailureType.shiftRequired)
                    const CashShiftRequiredBanner()
                  else
                    _FailureBanner(message: _failureMessage(_failure!)),
                ],

                const SizedBox(height: AppSpacing.s20),

                AppButton(
                  label: _direction == CashDirection.inFlow
                      ? 'تسجيل الوارد'
                      : 'تسجيل الصادر',
                  icon: Icons.check_circle_outline,
                  expanded: true,
                  size: AppButtonSize.large,
                  isLoading: _isSubmitting,
                  onPressed: (_isSubmitting || accounts.isEmpty)
                      ? null
                      : _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Amount preview
// ============================================================================

class _AmountPreview extends StatelessWidget {
  const _AmountPreview({
    required this.amount,
    required this.isIncome,
  });

  final double amount;
  final bool isIncome;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color tone =
        isIncome ? AppColors.tealAction : AppColors.dangerRich;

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
            Icon(
              isIncome ? Icons.arrow_downward : Icons.arrow_upward,
              size: 16,
              color: tone,
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Text(
                isIncome ? 'سيُسجَّل وارد' : 'سيُسجَّل صادر',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tone,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${isIncome ? '+' : '−'} ${AppFormatters.money(amount)}',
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

// ============================================================================
// Empty hint / failure banner
// ============================================================================

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(message),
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

// ============================================================================
// Localization
// ============================================================================

String _failureMessage(CashFailureType type) => switch (type) {
      CashFailureType.network =>
        'تعذّر الاتصال بالخادم. تحقق من اتصالك.',
      CashFailureType.unauthorized =>
        'لا تملك صلاحية لإضافة حركة خزنة.',
      CashFailureType.notFound => 'الحساب غير موجود.',
      CashFailureType.invalidInput =>
        'تحقق من المبلغ والحساب والتصنيف.',
      CashFailureType.invalidResponse =>
        'تعذّر قراءة البيانات من الخادم.',
      CashFailureType.shiftRequired =>
        'لا يمكن تسجيل الحركة بدون وردية مفتوحة. افتح وردية ثم أعد المحاولة.',
      CashFailureType.unknown => 'حدث خطأ غير متوقع. حاول مرة أخرى.',
    };
