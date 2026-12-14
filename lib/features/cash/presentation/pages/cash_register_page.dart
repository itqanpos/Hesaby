// lib/features/cash/presentation/pages/cash_register_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../app/router.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/repositories/cash_repository.dart';
import '../providers/cash_providers.dart';
import '../widgets/add_cash_transaction_sheet.dart';
import '../widgets/cash_voucher_print.dart';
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

    return AppShell(
      appBar: AppBar(
        title: const Text('الخزنة'),
        actions: <Widget>[
          IconButton(
            tooltip: 'الورديات',
            icon: const Icon(Icons.groups_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ShiftsPage()),
            ),
          ),
        ],
      ),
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
                _TotalBalanceCard(total: overview.totalBalance, money: _money),
                const SizedBox(height: 12),
                if (overview.balances.isEmpty)
                  const AppEmptyView(icon: Icons.account_balance_wallet_outlined, title: 'لا توجد حسابات', message: 'لم يتم إعداد حسابات الخزنة بعد.')
                else
                  _AccountsGrid(balances: overview.balances, money: _money),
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

class _AccountsGrid extends StatelessWidget {
  const _AccountsGrid({required this.balances, required this.money});
  final List<CashAccountBalance> balances;
  final NumberFormat money;
  @override
  Widget build(BuildContext context) {
    return Row(children: [
      for (int i = 0; i < balances.length; i++) ...[
        Expanded(child: _AccountCard(balance: balances[i], money: money)),
        if (i < balances.length - 1) const SizedBox(width: 8),
      ]
    ]);
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.balance, required this.money});
  final CashAccountBalance balance;
  final NumberFormat money;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final icon = switch (balance.account.type) {
      CashAccountType.cash => Icons.payments_outlined,
      CashAccountType.card => Icons.credit_card,
      CashAccountType.bank => Icons.account_balance_outlined,
      CashAccountType.instapay => Icons.phone_iphone,
      CashAccountType.other => Icons.account_balance_wallet_outlined,
    };
    final accent = switch (balance.account.type) {
      CashAccountType.cash => const Color(0xFF0F7B6C),
      CashAccountType.card => const Color(0xFF0288D1),
      CashAccountType.bank => const Color(0xFF6A1B9A),
      CashAccountType.instapay => const Color(0xFFEF6C00),
      CashAccountType.other => scheme.primary,
    };
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: scheme.outlineVariant)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Container(width: 32, height: 32, decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)), child: Icon(icon, size: 18, color: accent)),
            const SizedBox(width: 8),
            Expanded(child: Text(balance.account.name, style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 10),
          Text(money.format(balance.balance), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: balance.balance < 0 ? scheme.error : accent), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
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

class _TransactionTile extends ConsumerWidget {
  const _TransactionTile({required this.transaction, required this.money, required this.dateTime});
  final CashTransaction transaction;
  final NumberFormat money;
  final DateFormat dateTime;

  /// حركات الخزنة اللي ليها سند قبض/صرف. البيع والمرتجع ليهم فاتورتهم، فمش
  /// منطقي يطلع لهم سند كمان على نفس الحركة.
  static bool _hasVoucher(CashTransaction tx) =>
      tx.sourceType != 'sale' && tx.sourceType != 'sale_return';

  Future<void> _printVoucher(BuildContext context, WidgetRef ref) async {
    try {
      await printCashVoucher(
        context: context,
        ref: ref,
        transaction: transaction,
      );
    } on Object {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّرت طباعة السند. حاول مرة أخرى.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          if (_hasVoucher(transaction))
            IconButton(
              tooltip: 'طباعة سند',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.print_outlined, size: 20, color: scheme.onSurfaceVariant),
              onPressed: () => _printVoucher(context, ref),
            ),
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
