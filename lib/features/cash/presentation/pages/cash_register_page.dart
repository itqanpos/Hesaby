// lib/features/cash/presentation/pages/cash_register_page.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../app/router.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/desktop/desktop_bars.dart';
import '../../../../shared/widgets/desktop/desktop_table.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/repositories/cash_repository.dart';
import '../providers/cash_providers.dart';
import '../widgets/add_cash_transaction_sheet.dart';
import '../widgets/close_shift_dialog.dart';
import '../widgets/open_shift_dialog.dart';
import 'shifts_page.dart';

class CashRegisterPage extends ConsumerStatefulWidget {
  const CashRegisterPage({super.key});

  @override
  ConsumerState<CashRegisterPage> createState() => _CashRegisterPageState();
}

class _CashRegisterPageState extends ConsumerState<CashRegisterPage> {
  static NumberFormat get _money => NumberFormat.currency(locale: 'en_US', symbol: '${AppFormatters.currencySymbol} ', decimalDigits: 2);
  static final DateFormat _dateTime = DateFormat('yyyy/MM/dd HH:mm');

  Future<void> _refresh() async {
    ref.invalidate(cashOverviewProvider);
    ref.invalidate(cashTransactionsProvider);
    ref.invalidate(shiftByIdProvider);
    ref.invalidate(shiftTransactionsProvider);
    ref.invalidate(cashAccountsProvider);
    ref.invalidate(cashCategoriesProvider);
    ref.invalidate(activeShiftProvider);
    await Future.wait([
      ref.read(cashOverviewProvider.future),
      ref.read(cashTransactionsProvider.future),
      ref.read(activeShiftProvider.future),
    ]);
  }

  Future<void> _addMovement(CashDirection direction) async {
    final activeShift = ref.read(activeShiftProvider).valueOrNull;
    if (activeShift == null) {
      _snack('يجب فتح وردية أولاً قبل تسجيل حركات.');
      return;
    }
    await showAddCashTransactionSheet(context: context, initialDirection: direction);
  }

  Future<void> _openShift() async {
    final opened = await showOpenShiftDialog(context: context);
    if (opened != null && mounted) _snack('تم فتح الوردية بنجاح.');
  }

  Future<void> _closeShift(Shift shift) async {
    final closed = await showCloseShiftDialog(context: context, shift: shift);
    if (closed != null && mounted) {
      _snack('تم إغلاق الوردية بنجاح.');
      // ✅ فتح التقرير تلقائياً بعد الإغلاق
      await context.pushNamed(AppRouter.shiftReportName, pathParameters: {'id': closed.id});
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(cashOverviewProvider);
    final txAsync = ref.watch(cashTransactionsProvider);
    final shiftAsync = ref.watch(activeShiftProvider);

    final firstError = overviewAsync.error ?? txAsync.error ?? shiftAsync.error;
    final anyLoading = (overviewAsync.isLoading && !overviewAsync.hasValue) ||
        (txAsync.isLoading && !txAsync.hasValue) ||
        (shiftAsync.isLoading && !shiftAsync.hasValue);

    // على الويندوز الشريط العلوي بيتشال والشاشة بتاخد عرضها كله: شريط
    // الصفحة الداخلي هو اللي فيه العنوان والأزرار.
    final bool desktop = context.isDesktopOrWider;

    return AppShell(
      appBar: desktop
          ? null
          : AppBar(
              title: const Text('الخزنة'),
              actions: <Widget>[
                IconButton(
                  tooltip: 'الورديات',
                  icon: const Icon(Icons.groups_outlined),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ShiftsPage(),
                    ),
                  ),
                ),
              ],
            ),
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      applyHorizontalPadding: !desktop,
      body: Builder(
        builder: (context) {
          if (anyLoading) return const AppLoader();
          if (firstError != null && !overviewAsync.hasValue) {
            return AppErrorView(
              title: 'تعذّر تحميل الخزنة',
              message: firstError is CashException ? _errorMessage(firstError.type) : 'حدث خطأ غير متوقع.',
              retryLabel: 'إعادة المحاولة',
              onRetry: _refresh,
            );
          }

          final overview = overviewAsync.valueOrNull ?? const CashOverview.empty();
          final tx = txAsync.valueOrNull ?? const <CashTransaction>[];
          final activeShift = shiftAsync.valueOrNull;
          final treasuries =
              ref.watch(treasuryBalancesProvider).valueOrNull ??
                  const <TreasuryBalance>[];

          if (context.isDesktopOrWider) {
            return _DesktopCashRegister(
              overview: overview,
              treasuries: treasuries,
              transactions: tx,
              shift: activeShift,
              money: _money,
              onOpenShift: _openShift,
              onCloseShift: _closeShift,
              onIncome: () => _addMovement(CashDirection.inFlow),
              onExpense: () => _addMovement(CashDirection.outFlow),
              onRefresh: _refresh,
            );
          }

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 12, bottom: 32),
              children: [
                if (activeShift == null)
                  _NoShiftCard(onOpen: _openShift)
                else
                  _ActiveShiftCard(shift: activeShift, onClose: () => _closeShift(activeShift)),
                const SizedBox(height: 12),
                _TotalBalanceCard(
                  total: treasuries.fold<double>(
                    0,
                    (double sum, TreasuryBalance t) => sum + t.balance,
                  ),
                  money: _money,
                ),
                const SizedBox(height: 12),
                if (treasuries.isEmpty)
                  const AppEmptyView(icon: Icons.account_balance_wallet_outlined, title: 'لا توجد خزائن', message: 'لم يتم إعداد خزائن بعد.')
                else
                  _TreasuriesGrid(treasuries: treasuries, money: _money),
                const SizedBox(height: 20),
                _QuickActions(
                  enabled: ref.watch(activeShiftProvider).valueOrNull != null,
                  onIncome: () => _addMovement(CashDirection.inFlow),
                  onExpense: () => _addMovement(CashDirection.outFlow),
                ),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(children: [const Icon(Icons.history, size: 18), const SizedBox(width: 6), Text('آخر الحركات', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))]),
                ),
                const SizedBox(height: 8),
                if (tx.isEmpty)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: AppEmptyView(icon: Icons.receipt_long_outlined, title: 'لا توجد حركات', message: 'لم يتم تسجيل أي حركة بعد.'))
                else
                  Column(children: [for (int i = 0; i < tx.length; i++) ...[_TransactionTile(transaction: tx[i], money: _money, dateTime: _dateTime), if (i < tx.length - 1) const SizedBox(height: 6)]]),
              ],
            ),
          );
        },
      ),
    );
  }

  static String _errorMessage(CashFailureType type) => switch (type) {
    CashFailureType.network => 'تعذّر الاتصال بالخادم. تحقق من اتصالك.',
    CashFailureType.unauthorized => 'لا تملك صلاحية عرض الخزنة.',
    CashFailureType.notFound => 'الحساب غير موجود.',
    CashFailureType.invalidInput => 'بيانات غير صحيحة.',
    CashFailureType.invalidResponse => 'تعذّر قراءة البيانات من الخادم.',
    CashFailureType.shiftRequired => 'لا يمكن تسجيل الحركة بدون وردية مفتوحة. افتح وردية ثم أعد المحاولة.',
    CashFailureType.unknown => 'حدث خطأ غير متوقع.',
  };
}

class _NoShiftCard extends StatelessWidget {
  const _NoShiftCard({required this.onOpen});
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.errorContainer.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(14), border: Border.all(color: scheme.error.withValues(alpha: 0.3))),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Icon(Icons.warning_amber_outlined, color: scheme.error),
          const SizedBox(width: 10),
          Expanded(child: Text('لا توجد وردية مفتوحة', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface))),
          AppButton(label: 'فتح وردية', icon: Icons.play_arrow, size: AppButtonSize.small, onPressed: onOpen),
        ]),
      ),
    );
  }
}

class _ActiveShiftCard extends StatelessWidget {
  const _ActiveShiftCard({required this.shift, required this.onClose});
  final Shift shift;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fmt = DateFormat('yyyy/MM/dd HH:mm', 'en_US');
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.primaryContainer.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(14), border: Border.all(color: scheme.primary.withValues(alpha: 0.3))),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.check_circle, color: scheme.primary),
            const SizedBox(width: 8),
            Expanded(child: Text('وردية مفتوحة', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: scheme.primary))),
            Text(AppFormatters.money(shift.openingBalance), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 6),
          Row(children: [Icon(Icons.schedule, size: 14, color: scheme.onSurfaceVariant), const SizedBox(width: 4), Text('فُتحت: ${fmt.format(shift.openedAt.toLocal())}', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant))]),
          const SizedBox(height: 10),
          // ✅ تم حذف زر التقرير من هنا، وأصبح زر الإغلاق يأخذ العرض بالكامل
          Row(children: [
            Expanded(child: AppButton(label: 'إغلاق الوردية وعرض التقرير', icon: Icons.stop_circle_outlined, variant: AppButtonVariant.danger, size: AppButtonSize.small, onPressed: onClose)),
          ]),
        ]),
      ),
    );
  }
}

class _TotalBalanceCard extends StatelessWidget {
  const _TotalBalanceCard({required this.total, required this.money});
  final double total;
  final NumberFormat money;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final positive = total >= 0;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(colors: positive ? [scheme.primary, scheme.tertiary] : [scheme.error, scheme.errorContainer], begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd),
        boxShadow: [BoxShadow(color: (positive ? scheme.primary : scheme.error).withValues(alpha: 0.25), blurRadius: 20, offset: const Offset(0, 6))],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('الرصيد الإجمالي', style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onPrimary.withValues(alpha: 0.85))),
          const SizedBox(height: 8),
          Text(money.format(total), style: theme.textTheme.displaySmall?.copyWith(color: scheme.onPrimary, fontWeight: FontWeight.w800, height: 1.1)),
        ]),
      ),
    );
  }
}

class _TreasuriesGrid extends StatelessWidget {
  const _TreasuriesGrid({required this.treasuries, required this.money});
  final List<TreasuryBalance> treasuries;
  final NumberFormat money;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      children: <Widget>[
        for (final TreasuryBalance treasury in treasuries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: <Widget>[
                    Icon(
                      treasury.isRepCustody
                          ? Icons.badge_outlined
                          : Icons.account_balance_wallet_outlined,
                      size: 18,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            treasury.name,
                            style: theme.textTheme.labelLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (treasury.isRepCustody)
                            Text(
                              treasury.salesRepName ?? 'عهدة مندوب',
                              style: theme.textTheme.labelSmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      money.format(treasury.balance),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: treasury.balance < 0 ? scheme.error : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.enabled,
    required this.onIncome,
    required this.onExpense,
  });

  /// False while no shift is open: a cash movement belongs to a shift, so the
  /// buttons say why they are off instead of swallowing the tap.
  final bool enabled;
  final VoidCallback onIncome;
  final VoidCallback onExpense;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(children: [
          Expanded(child: AppButton(label: 'وارد', icon: Icons.arrow_downward, variant: AppButtonVariant.secondary, expanded: true, onPressed: enabled ? onIncome : null)),
          const SizedBox(width: 8),
          Expanded(child: AppButton(label: 'صادر', icon: Icons.arrow_upward, variant: AppButtonVariant.secondary, expanded: true, onPressed: enabled ? onExpense : null)),
        ]),
        if (!enabled)
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 4),
            child: Text(
              'افتح وردية الأول عشان تسجّل وارد أو صادر.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.transaction, required this.money, required this.dateTime});
  final CashTransaction transaction;
  final NumberFormat money;
  final DateFormat dateTime;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isIn = transaction.direction == CashDirection.inFlow;
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: scheme.outlineVariant)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          Container(width: 36, height: 36, decoration: BoxDecoration(color: (isIn ? scheme.primary : scheme.error).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)), child: Icon(isIn ? Icons.arrow_downward : Icons.arrow_upward, color: isIn ? scheme.primary : scheme.error, size: 20)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(_movementLabel(transaction), style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text('${transaction.accountName} · ${dateTime.format(transaction.transactionDate.toLocal())}', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
          ])),
          const SizedBox(width: 8),
          Text('${isIn ? '+' : '-'}${money.format(transaction.amount)}', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: isIn ? scheme.primary : scheme.error)),
        ]),
      ),
    );
  }
  /// A compensating movement says what it is, not what it undoes.
  ///
  /// The reversal carries the refund category, but a company that has no such
  /// category falls back to the original one («بيع نقدي»), and then the
  /// statement shows a sale with a minus sign. The reversal is recognised by
  /// the note the database writes on it.
  static String _movementLabel(CashTransaction tx) {
    final String notes = tx.notes?.trim() ?? '';
    // سطر الاسترداد مش بيتعرف عليه من نص الملاحظات بس: قاعدة البيانات
    // بتكتب «عكس الحركة» على بعض الحركات، وفيه حركات إلغاء قديمة من غير
    // النص ده. الإشارة اللي مابتغلطش هي الاتجاه: البيع بيطلع فلوس من الدرج
    // (out)، وعكسه بيرجّعها (in). نفس الكلام لمرتجع البيع.
    // البيع النقدي بيطلع `in` (الفلوس داخلة الدرج)، وإلغاؤه بيطلع `out`.
    // مرتجع البيع العادي `out` (فلوس خارجة للعميل)، وإلغاء المرتجع `in`.
    final bool isReversal = switch (tx.sourceType) {
      'sale' => tx.direction == CashDirection.outFlow,
      'sale_return' => tx.direction == CashDirection.inFlow,
      _ => notes.startsWith('عكس الحركة'),
    };
    if (isReversal) {
      if (tx.sourceType == 'sale') {
        return 'استرداد نقدي — إلغاء فاتورة';
      }
      if (tx.sourceType == 'sale_return') {
        return 'استرداد نقدي — إلغاء مرتجع';
      }
      return 'استرداد نقدي';
    }
    return tx.categoryName ?? _sourceLabel(tx.sourceType);
  }

  static String _sourceLabel(String sourceType) => switch (sourceType) {
    'sale' => 'بيع', 'sale_return' => 'مرتجع بيع', 'purchase' => 'مشتريات', 'purchase_return' => 'مرتجع شراء',
    'shift_opening' => 'رصيد افتتاحي للوردية',
    'customer_payment' => 'دفعة عميل', 'customer_refund' => 'استرداد لعميل', 'supplier_payment' => 'دفعة مورد',
    'supplier_refund' => 'استرداد من مورد', 'expense' => 'مصروف', 'salary' => 'راتب', 'advance' => 'سلفة',
    'transfer' => 'تحويل', 'opening' => 'رصيد افتتاحي', 'manual' => 'حركة يدوية', _ => sourceType,
  };
}

// ============================================================================
// Desktop
// ============================================================================

/// الخزنة على شاشة الويندوز: شريط واحد بالأرقام والحالة، وجدول الحركات
/// جنبه حسابات الخزنة وأزرار الحركة — بدل كروت فوق بعضها بتاخد الشاشة كلها.
class _DesktopCashRegister extends StatefulWidget {
  const _DesktopCashRegister({
    required this.overview,
    required this.treasuries,
    required this.transactions,
    required this.shift,
    required this.money,
    required this.onOpenShift,
    required this.onCloseShift,
    required this.onIncome,
    required this.onExpense,
    required this.onRefresh,
  });

  final CashOverview overview;

  /// أرصدة الخزائن (خزنة الفرع + عهد المندوبين).
  final List<TreasuryBalance> treasuries;

  final List<CashTransaction> transactions;
  final Shift? shift;
  final NumberFormat money;
  final VoidCallback onOpenShift;
  final void Function(Shift shift) onCloseShift;
  final VoidCallback onIncome;
  final VoidCallback onExpense;
  final Future<void> Function() onRefresh;

  @override
  State<_DesktopCashRegister> createState() => _DesktopCashRegisterState();
}

class _DesktopCashRegisterState extends State<_DesktopCashRegister> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _focusSearch() {
    _searchFocus.requestFocus();
    _search.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _search.text.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Shift? shift = widget.shift;
    final bool shiftOpen = shift != null && shift.isOpen;

    final DateTime now = DateTime.now();
    double inToday = 0;
    double outToday = 0;
    double treasuryTotal = 0;
    for (final TreasuryBalance treasury in widget.treasuries) {
      treasuryTotal += treasury.balance;
    }
    for (final CashTransaction tx in widget.transactions) {
      final DateTime at = tx.transactionDate.toLocal();
      if (at.year != now.year || at.month != now.month || at.day != now.day) {
        continue;
      }
      if (tx.direction == CashDirection.inFlow) {
        inToday += tx.amount;
      } else {
        outToday += tx.amount;
      }
    }

    final List<List<String>> rows = <List<String>>[
      for (final CashTransaction tx in widget.transactions)
        <String>[
          _CashRegisterPageState._dateTime.format(tx.transactionDate.toLocal()),
          _TransactionTile._movementLabel(tx),
          tx.accountName,
          tx.direction == CashDirection.inFlow
              ? '+${widget.money.format(tx.amount)}'
              : '-${widget.money.format(tx.amount)}',
        ],
    ];

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.f2): _focusSearch,
        const SingleActivator(LogicalKeyboardKey.f3): () =>
            Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ShiftsPage()),
        ),
        const SingleActivator(LogicalKeyboardKey.f5): () => widget.onRefresh(),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          _search.clear();
          setState(() => _query = '');
        },
      },
      child: Focus(
        autofocus: true,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DesktopPageBar(
                title: 'الخزنة',
                leading: <Widget>[
                  DesktopTag(
                    label: shiftOpen
                        ? 'وردية مفتوحة ${_CashRegisterPageState._dateTime.format(shift.openedAt.toLocal())}'
                        : 'لا توجد وردية مفتوحة',
                    icon: shiftOpen
                        ? Icons.lock_open_outlined
                        : Icons.lock_outline,
                  ),
                ],
                search: DesktopSearchField(
                  controller: _search,
                  focusNode: _searchFocus,
                  hint: 'بحث في الحركات…',
                  onChanged: (String value) =>
                      setState(() => _query = value),
                ),
                actions: <Widget>[
                  DesktopBarButton(
                    icon: Icons.groups_outlined,
                    label: 'الورديات',
                    shortcut: 'F3',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ShiftsPage(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  DesktopBarButton(
                    icon: Icons.assessment_outlined,
                    label: 'تقارير الخزنة',
                    onPressed: () => context.pushNamed(AppRouter.cashReportsName),
                  ),
                  const SizedBox(width: 6),
                  DesktopBarButton(
                    icon: Icons.refresh,
                    label: 'تحديث',
                    shortcut: 'F5',
                    onPressed: () => widget.onRefresh(),
                  ),
                  const SizedBox(width: 6),
                  DesktopBarButton(
                    icon: shiftOpen ? Icons.lock_outline : Icons.play_arrow,
                    label: shiftOpen ? 'تقفيل الوردية' : 'فتح وردية',
                    primary: true,
                    onPressed: shiftOpen
                        ? () => widget.onCloseShift(shift)
                        : widget.onOpenShift,
                  ),
                ],
              ),
              DesktopKpiStrip(
                items: <DesktopKpi>[
                  // «رصيد الخزنة» = مجموع أرصدة الخزائن (افتتاحي + وارد −
                  // منصرف لكل خزنة على حدة)، مش صافي حركة الفترة.
                  DesktopKpi(
                    'رصيد الخزنة',
                    widget.money.format(treasuryTotal),
                    tone: DesktopKpiTone.primary,
                    emphasized: true,
                  ),
                  DesktopKpi(
                    'خزائن',
                    '${widget.treasuries.length}',
                  ),
                  DesktopKpi(
                    'وارد اليوم',
                    widget.money.format(inToday),
                    tone: DesktopKpiTone.success,
                  ),
                  DesktopKpi(
                    'صادر اليوم',
                    widget.money.format(outToday),
                    tone: DesktopKpiTone.danger,
                  ),
                  DesktopKpi(
                    'صافي اليوم',
                    widget.money.format(inToday - outToday),
                  ),
                  DesktopKpi(
                    'رصيد الافتتاح',
                    widget.money.format(shift?.openingBalance ?? 0),
                  ),
                ],
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Text(
                                  'آخر الحركات',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${widget.transactions.length} حركة',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Expanded(
                              child: DesktopTable(
                                fillHeight: true,
                                columns: const <DesktopTableColumn>[
                                  DesktopTableColumn(
                                    label: 'الوقت',
                                    flex: 2,
                                  ),
                                  DesktopTableColumn(
                                    label: 'الحركة',
                                    flex: 3,
                                  ),
                                  DesktopTableColumn(
                                    label: 'الحساب',
                                    flex: 2,
                                  ),
                                  DesktopTableColumn(
                                    label: 'المبلغ',
                                    flex: 2,
                                    align: TextAlign.end,
                                  ),
                                ],
                                rows: rows,
                                searchQuery: _query,
                                rowHeight: 28,
                                emptyMessage: 'لا توجد حركات مسجّلة.',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(width: 1, color: scheme.outlineVariant),
                    SizedBox(
                      width: 330,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 8, 12, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Text(
                              'الخزائن',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            DesktopTable(
                              columns: const <DesktopTableColumn>[
                                DesktopTableColumn(label: 'الخزنة', flex: 3),
                                DesktopTableColumn(
                                  label: 'النوع',
                                  flex: 2,
                                ),
                                // الرصيد محتاج عرض أكبر: «44,689.95 ج.م» كان
                                // بيتقص في عمود ضيّق.
                                DesktopTableColumn(
                                  label: 'الرصيد',
                                  flex: 3,
                                  align: TextAlign.end,
                                ),
                              ],
                              rows: <List<String>>[
                                for (final TreasuryBalance treasury
                                    in widget.treasuries)
                                  <String>[
                                    treasury.name,
                                    treasury.isRepCustody
                                        ? (treasury.salesRepName ?? 'عهدة مندوب')
                                        : treasury.kind == 'account'
                                            ? 'حساب'
                                            : 'خزنة رئيسية',
                                    widget.money.format(treasury.balance),
                                  ],
                              ],
                              rowHeight: 28,
                              emptyMessage: 'لم يتم إعداد خزائن بعد.',
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'حركة سريعة',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: DesktopBarButton(
                                    icon: Icons.arrow_downward,
                                    label: 'وارد',
                                    onPressed:
                                        shiftOpen ? widget.onIncome : null,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: DesktopBarButton(
                                    icon: Icons.arrow_upward,
                                    label: 'صادر',
                                    onPressed:
                                        shiftOpen ? widget.onExpense : null,
                                  ),
                                ),
                              ],
                            ),
                            if (!shiftOpen) ...<Widget>[
                              const SizedBox(height: 8),
                              Text(
                                'افتح وردية الأول عشان تسجّل وارد أو صادر.',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            if (shift != null) ...<Widget>[
                              Text(
                                'الوردية الحالية',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              DesktopTable(
                                columns: const <DesktopTableColumn>[
                                  DesktopTableColumn(label: 'البند', flex: 3),
                                  DesktopTableColumn(
                                    label: 'القيمة',
                                    flex: 2,
                                    align: TextAlign.end,
                                  ),
                                ],
                                rows: <List<String>>[
                                  <String>[
                                    'الافتتاحي',
                                    widget.money.format(shift.openingBalance),
                                  ],
                                  if (shift.expectedClosingBalance != null)
                                    <String>[
                                      'المتوقع',
                                      widget.money.format(
                                        shift.expectedClosingBalance!,
                                      ),
                                    ],
                                  if (shift.actualClosingBalance != null)
                                    <String>[
                                      'المعدود',
                                      widget.money.format(
                                        shift.actualClosingBalance!,
                                      ),
                                    ],
                                  if (shift.difference != null)
                                    <String>[
                                      'الفرق',
                                      widget.money.format(shift.difference!),
                                    ],
                                ],
                                rowHeight: 28,
                                emptyMessage: '—',
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              DesktopShortcutBar(
                hints: const <(String, String)>[
                  ('F2', 'بحث'),
                  ('F3', 'الورديات'),
                  ('F5', 'تحديث'),
                  ('Esc', 'مسح البحث'),
                ],
              ),
            ],
        ),
      ),
    );
  }
}
