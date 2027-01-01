// lib/features/cash/presentation/pages/cash_register_page.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/utils/logger.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../app/router.dart';
import '../../../../core/navigation/app_route_observer.dart';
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
import '../../domain/entities/cash_report_entities.dart';
import '../../domain/repositories/cash_repository.dart';
import '../providers/cash_providers.dart';
import '../../../../shared/widgets/data_as_of_banner.dart';
import '../widgets/add_cash_transaction_sheet.dart';
import '../widgets/close_shift_dialog.dart';
import '../widgets/open_shift_dialog.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../core/invalidation/data_invalidation.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';

class CashRegisterPage extends ConsumerStatefulWidget {
  const CashRegisterPage({super.key});

  @override
  ConsumerState<CashRegisterPage> createState() => _CashRegisterPageState();
}

/// «المتوقع» في درج وردية مفتوحة: الافتتاحي + صافي حركاتها، بنفس معادلة
/// تقرير الوردية (`computeShiftTotals`). `null` لما الحركات لسه ما وصلتش —
/// منعرضش الافتتاحي مكانه، لأن ده اللي بيخلي الكاشير يعدّ على رقم غلط.
double? liveExpectedCash(WidgetRef ref, Shift? shift) {
  if (shift == null) return null;
  if (!shift.isOpen) return shift.expectedClosingBalance;
  return ref
      .watch(shiftExpectedProvider((
        shiftId: shift.id,
        openingBalance: shift.openingBalance,
      )))
      .valueOrNull;
}

class _CashRegisterPageState extends ConsumerState<CashRegisterPage>
    with RouteAware {
  static NumberFormat get _money => NumberFormat.currency(locale: 'en_US', symbol: AppFormatters.amountPrefix, decimalDigits: 2);
  static final DateFormat _dateTime = DateFormat('yyyy/MM/dd HH:mm');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ModalRoute<Object?>? route = ModalRoute.of(context);
    if (route != null) appRouteObserver.subscribe(this, route);
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    super.dispose();
  }

  /// رجعنا للشاشة دي من شاشة تانية — حالة الوردية ممكن تكون اتغيرت هناك.
  @override
  void didPopNext() {
    if (mounted) _refresh();
  }

  /// الشاشة ظهرت: الأرقام تتقرا من جديد.
  ///
  /// `didPopNext` بيغطي الرجوع من شاشة مفتوحة فوقها، لكن الدخول من القايمة
  /// الجانبية بيبني الصفحة من أول وجديد من غير ما ينادي `didPopNext` —
  /// والمزوّدات مش autoDispose، فاللي كان محفوظ فيها بيتعرض زي ما هو. ده
  /// اللي خلّى إجمالي النقدية 800 وحساب البطاقة 0.00 بعد بيعة بطاقة 100
  /// لحد ما المستخدم دوس «تحديث» (٢٥ ديسمبر).
  @override
  void didPush() {
    if (mounted) _refresh();
  }

  Future<void> _refresh() async {
    DataInvalidation.afterCashMovement(ref);
    // من غير شركة المزوّدات بتفضل معلّقة (مفيش أرقام نعرضها)، والسحب للتحديث
    // مايستناهاش للأبد.
    if (ref.read(companyContextProvider).currentCompany == null) return;
    await Future.wait([
      ref.read(cashOverviewProvider.future),
      ref.read(cashTransactionsProvider.future),
      ref.read(activeShiftProvider.future),
      // الرصيد اللي الكارت بيعرضه و«إجمالي النقدية» جنبه: الاتنين لازم
      // يتقراوا في نفس اللحظة اللي الشاشة بان فيها.
      ref.read(treasuryBalancesProvider.future),
      ref.read(cashDayTotalsProvider.future),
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
    // أي استثناء هنا (فتح الشيت، تحميل بيانات التقفيل، أو القفل نفسه) كان
    // بيطلع كخطأ async غير ممسوك: الزرار يبان إنه «ما عملش حاجة» والمستخدم
    // ما يشوفش سبب. بنمسكه ونقوله بالعربي.
    try {
      final closed = await showCloseShiftDialog(context: context, shift: shift);
      if (closed != null && mounted) {
        _snack('تم إغلاق الوردية بنجاح.');
        // ✅ فتح التقرير تلقائياً بعد الإغلاق
        // راوت حقيقي: المسار بيتغيّر والرجوع بيرجع للخزنة.
        context.goNamed(AppRouter.shiftReportName,
            pathParameters: {'id': closed.id});
      }
    } on Object catch (error, stackTrace) {
      AppLogger.error('Close shift failed', error, stackTrace);
      if (!mounted) return;
      showAppError(context, 'تعذّر فتح تقفيل الوردية: $error');
    }
  }

  void _snack(String message) {
    showAppMessage(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(cashOverviewProvider);
    final txAsync = ref.watch(cashTransactionsProvider);
    final shiftAsync = ref.watch(activeShiftProvider);

    final firstError = overviewAsync.error ?? txAsync.error ?? shiftAsync.error;
    // حالة الوردية لسه مش معروفة: مش «مقفولة» ومش «مفتوحة».
    //
    // كانت `activeShiftProvider` بترجع `null` على طول قبل ما الشركة/العضو
    // يوصلوا، فالشريط كان يقول «وردية مقفولة» والخزنة تعرض «لا توجد وردية
    // مفتوحة» وبعدها تتحول لـ«مفتوحة» (طارق، ٢٥ ديسمبر). الحالة بقت ثلاثية،
    // والتحميل مش بيمسك الشاشة كلها — بنعرض «—» في مكان الحالة.
    final bool shiftPending = cashBalancesPending(shiftAsync);
    final anyLoading = (overviewAsync.isLoading && !overviewAsync.hasValue) ||
        (txAsync.isLoading && !txAsync.hasValue);

    // على الويندوز الشريط العلوي بيتشال والشاشة بتاخد عرضها كله: شريط
    // الصفحة الداخلي هو اللي فيه العنوان والأزرار.
    final bool desktop = context.isDesktopOrWider;

    return AppShell(
      appBar: desktop
          ? null
          : AppBar(
              title: const Text('الخزنة'),
            ),
      // «الورديات» بقت بند جوه ⋮ — الهيدر مبقى فيه غير رجوع + إشعارات + ⋮.
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.groups_outlined,
          label: 'الورديات',
          onSelected: () => context.goNamed(AppRouter.shiftsName),
        ),
      ],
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
              accountTypes: <String, CashAccountType>{
                for (final CashAccount a
                    in ref.watch(cashAccountsProvider).valueOrNull ??
                        const <CashAccount>[])
                  a.id: a.type,
              },
              expectedCash: liveExpectedCash(ref, activeShift),
              shiftDrawer: liveExpectedCash(ref, activeShift),
              treasuriesLoading:
                  cashBalancesPending(ref.watch(treasuryBalancesProvider)),
              overview: overview,
              treasuries: treasuries,
              dayTotals: ref.watch(cashDayTotalsProvider).valueOrNull,
              transactions: tx,
              shift: activeShift,
              shiftPending: shiftPending,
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
                DataAsOfBanner(
                  asOf: ref.watch(treasuryDataAsOfProvider).valueOrNull,
                ),
                if (shiftPending)
                  // لسه بنسأل: مفيش كارت «لا توجد وردية» ولا «مفتوحة» —
                  // الحالة نفسها هي اللي مش معروفة.
                  const SizedBox.shrink()
                else if (activeShift == null)
                  _NoShiftCard(onOpen: _openShift)
                else
                  _ActiveShiftCard(shift: activeShift, onClose: () => _closeShift(activeShift)),
                const SizedBox(height: AppSpacing.s12),
                _CashSummaryCard(
                  treasuries: treasuries,
                  money: _money,
                  loading: cashBalancesPending(ref.watch(treasuryBalancesProvider)),
                  accountTypes: <String, CashAccountType>{
                    for (final CashAccount a
                        in ref.watch(cashAccountsProvider).valueOrNull ??
                            const <CashAccount>[])
                      a.id: a.type,
                  },
                ),
                const SizedBox(height: AppSpacing.s12),
                if (treasuries.isEmpty)
                  const AppEmptyView(icon: Icons.account_balance_wallet_outlined, title: 'لا توجد خزائن', message: 'لم يتم إعداد خزائن بعد.'),
                const SizedBox(height: AppSpacing.s20),
                _QuickActions(
                  enabled: !shiftPending && activeShift != null,
                  onIncome: () => _addMovement(CashDirection.inFlow),
                  onExpense: () => _addMovement(CashDirection.outFlow),
                ),
                const SizedBox(height: AppSpacing.s24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(children: [const Icon(Icons.history, size: 18), const SizedBox(width: AppSpacing.s6), Text('آخر الحركات', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))]),
                ),
                const SizedBox(height: AppSpacing.s8),
                if (tx.isEmpty)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: AppEmptyView(icon: Icons.receipt_long_outlined, title: 'لا توجد حركات', message: 'لم يتم تسجيل أي حركة بعد.'))
                else
                  Column(children: [for (int i = 0; i < tx.length; i++) ...[_TransactionTile(transaction: tx[i], money: _money, dateTime: _dateTime), if (i < tx.length - 1) const SizedBox(height: AppSpacing.s6)]]),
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
          const SizedBox(width: AppSpacing.s10),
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
            const SizedBox(width: AppSpacing.s8),
            Expanded(child: Text('وردية مفتوحة', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: scheme.primary))),
            Text(AppFormatters.money(shift.openingBalance), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: AppSpacing.s6),
          Row(children: [Icon(Icons.schedule, size: 14, color: scheme.onSurfaceVariant), const SizedBox(width: AppSpacing.s4), Text('فُتحت: ${fmt.format(shift.openedAt.toLocal())}', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant))]),
          const SizedBox(height: AppSpacing.s10),
          // ✅ تم حذف زر التقرير من هنا، وأصبح زر الإغلاق يأخذ العرض بالكامل
          Row(children: [
            Expanded(child: AppButton(label: 'إغلاق الوردية وعرض التقرير', icon: Icons.stop_circle_outlined, variant: AppButtonVariant.danger, size: AppButtonSize.small, onPressed: onClose)),
          ]),
        ]),
      ),
    );
  }
}

/// شكل «ب»: **الإجمالي هو العنوان**، والدرج والعهد صفّين تحته كأصلين منفصلين.
///
/// الفرق الجوهري عن الشكل القديم إن فلوس العهدة مابقتش تبان كأنها جوّه الدرج:
/// الرقم الكبير = إجمالي النقدية، وتحته سطر «رصيد الدرج الرئيسي» وسطر «عهد
/// المندوبين» كل واحد برقمه. الحسابات النقدية اللي مالهاش خزنة بتظهر بسطر
/// لوحدها كمان، عشان مجموع الصفوف يفضل مساوي للرقم الكبير — مفيش فلوس تختفي.
///
/// **الحساب زي ما هو:** الإجمالي = مجموع أرصدة كل الخزائن، زي
/// `_TotalBalanceCard` القديمة بالحرف. ده تغيير عرض مش محاسبة.
class _CashSummaryCard extends StatelessWidget {
  const _CashSummaryCard({
    required this.treasuries,
    required this.money,
    this.accountTypes = const <String, CashAccountType>{},
    this.compact = false,
    this.shiftDrawer,
    this.hasOpenShift = false,
    this.shiftPending = false,
    this.loading = false,
  });

  final List<TreasuryBalance> treasuries;
  final NumberFormat money;

  /// «درج الوردية»: افتتاحي الوردية المفتوحة + حركاتها.
  ///
  /// الرقم اللي الكاشير بيقفل عليه. رصيد الخزنة (اللي فوق منه) هو الدفتر،
  /// والاتنين مش لازم يتساووا: حركات على نفس حساب الدرج مش تابعة للوردية
  /// الحالية (وردية تانية، أو حركة بلا وردية) بتخلي الدفتر أكبر. الفرق
  /// بيتكتب في سطر تحته «فلوس على الحساب برّه الوردية الحالية» كتسوية
  /// عرض بس — الصفوف بتجمع للرقم الكبير بالحرف، والفلوس مش بتتضاف مرتين.
  ///
  /// والاتجاه التاني (الدفتر أصغر من الوردية) معناه إن الافتتاحي مش مسجّل
  /// في الدفتر، وده بيتقال صريح في السطر بدل ما يتخبى.
  final double? shiftDrawer;

  /// فيه وردية مفتوحة — حتى لو «المتوقع» بتاعها لسه بيتحسب.
  ///
  /// من غيرها اسم السطر كان بيتبدّل «رصيد الدرج الرئيسي» ↔ «درج الوردية»
  /// والرقم بينط من رصيد الدفتر لمتوقع الوردية بعد ثواني (طارق، ٢٥ ديسمبر).
  final bool hasOpenShift;

  /// حالة الوردية لسه بتوصل: بنعرض «رصيد الدرج» و«—» بدل ما نسمّي السطر
  /// «درج الوردية» أو «رصيد الدرج الرئيسي» قبل ما نعرف.
  final bool shiftPending;

  /// الأرصدة لسه بتتحمّل.
  ///
  /// من غيرها الكارت كان بيبدأ بـ«0.00» — رقم غلط على شاشة فلوس بيقراه
  /// الكاشير على إنه الحقيقة (طارق، ٢٥ ديسمبر). طول التحميل بنعرض «—»
  /// وبنسيب الصفوف فاضية.
  final bool loading;

  /// نوع كل حساب نقدي (`cash` / `card` / `bank` / `instapay`) بمفتاح المعرّف.
  /// بيتعرض في سطر الحساب بدل النص الثابت «حساب نقدي».
  final Map<String, CashAccountType> accountTypes;

  String _accountTypeLabel(String? cashAccountId) {
    final CashAccountType? type =
        cashAccountId == null ? null : accountTypes[cashAccountId];
    return switch (type) {
      CashAccountType.cash => 'نقدي',
      CashAccountType.card => 'بطاقة',
      CashAccountType.bank => 'بنك',
      CashAccountType.instapay => 'إنستاباي',
      CashAccountType.other => 'أخرى',
      null => 'حساب',
    };
  }

  /// على الديسكتوب الكارت بياخد عرض الشاشة، فالحشو بيقل شوية.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final double total = treasuries.fold<double>(
      0,
      (double sum, TreasuryBalance t) => sum + t.balance,
    );
    final List<TreasuryBalance> drawer = treasuries
        .where((TreasuryBalance t) => t.kind == 'main')
        .toList(growable: false);
    final List<TreasuryBalance> custody = treasuries
        .where((TreasuryBalance t) => t.isRepCustody)
        .toList(growable: false);
    final List<TreasuryBalance> otherAccounts = treasuries
        .where(
          (TreasuryBalance t) => t.kind != 'main' && !t.isRepCustody,
        )
        .toList(growable: false);

    final double drawerTotal = drawer.fold<double>(
      0,
      (double sum, TreasuryBalance t) => sum + t.balance,
    );
    final double custodyTotal = custody.fold<double>(
      0,
      (double sum, TreasuryBalance t) => sum + t.balance,
    );

    // فرق الدرج عن الوردية المفتوحة: عرض بس، مش جزء من الإجمالي.
    final double drawerGap =
        shiftDrawer == null ? 0 : drawerTotal - shiftDrawer!;

    // «مستني» = الأرصدة لسه بتحمّل، أو الأرصدة وصلت وحالة الوردية لسه بتوصل.
    //
    // التانية هي اللي كانت بتخلي الكارت يقلب: الرقم الكبير كان بيظهر بالإجمالي
    // وسطر الدرج تحته «—» — رقمين بيقولوا حاجتين مختلفين في نفس الكارت (طارق،
    // ٢٦ ديسمبر). طالما الدرج لسه مش معروف، مفيش رقم كبير كمان.
    final bool pending = loading || shiftPending;
    final bool positive = total >= 0;
    final Color headlineColor = scheme.onPrimary;

    final List<Widget> rows = loading ? const <Widget>[] : <Widget>[
      if (drawer.isNotEmpty)
        _SummaryRow(
          icon: Icons.account_balance_wallet_outlined,
          // فيه وردية مفتوحة = السطر «درج الوردية» دايمًا؛ ولو المتوقع لسه
          // بيتحسب بنعرض «—» بدل ما نعرض رصيد الدفتر تحت الاسم الغلط.
          label: shiftPending
              ? 'رصيد الدرج'
              : (hasOpenShift
                  ? 'درج الوردية'
                  : (drawer.length == 1
                      ? 'رصيد الدرج الرئيسي'
                      : 'رصيد الدرج (${drawer.length} خزائن)')),
          amount: shiftPending
              ? '—'
              : (hasOpenShift
                  ? (shiftDrawer == null ? '—' : money.format(shiftDrawer!))
                  : money.format(drawerTotal)),
          money: money,
          negative: !shiftPending &&
              (hasOpenShift
                  ? (shiftDrawer != null && shiftDrawer! < 0)
                  : drawerTotal < 0),
        ),
      if (drawer.isNotEmpty &&
          shiftDrawer != null &&
          drawerGap.abs() > 0.005)
        _SummaryRow(
          icon: Icons.hourglass_bottom_outlined,
          label: 'فلوس على الحساب برّه الوردية الحالية',
          subtitle: drawerGap > 0
              ? 'حركات على نفس حساب الدرج مش تابعة للوردية المفتوحة'
              : 'الوردية المفتوحة بتحسب فلوس مش مسجّلة في الدفتر',
          amount: money.format(drawerGap),
          money: money,
          negative: drawerGap < 0,
        ),
      if (custody.isNotEmpty)
        _SummaryRow(
          icon: Icons.groups_outlined,
          label: 'عهد المندوبين',
          subtitle: _custodySubtitle(custody),
          amount: money.format(custodyTotal),
          money: money,
          negative: custodyTotal < 0,
        ),
      for (final TreasuryBalance account in otherAccounts)
        _SummaryRow(
          icon: Icons.credit_card_outlined,
          label: account.name,
          subtitle: _accountTypeLabel(account.cashAccountId),
          amount: money.format(account.balance),
          money: money,
          negative: account.balance < 0,
        ),
    ];

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: (positive ? scheme.primary : scheme.error)
                .withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // العنوان: الإجمالي هو الرقم الكبير.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: positive
                      ? <Color>[scheme.primary, scheme.tertiary]
                      : <Color>[scheme.error, scheme.errorContainer],
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                ),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 16 : 20,
                  compact ? 12 : 18,
                  compact ? 16 : 20,
                  compact ? 12 : 18,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          'إجمالي النقدية',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: headlineColor.withValues(alpha: 0.85),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (!pending) ...<Widget>[
                          const SizedBox(width: AppSpacing.s2),
                          _CopyAmountButton(amount: money.format(total)),
                        ],
                      ],
                    ),
                    SizedBox(height: compact ? 2 : 6),
                    Text(
                      pending ? '—' : money.format(total),
                      style: (compact
                              ? theme.textTheme.headlineMedium
                              : theme.textTheme.displaySmall)
                          ?.copyWith(
                        color: headlineColor,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                    SizedBox(height: compact ? 2 : 6),
                    Text(
                      loading
                          ? 'بيتم تحميل الأرصدة…'
                          : shiftPending
                              ? 'بيتم تحميل الوردية…'
                              : _caption(
                              drawer,
                              custody,
                              otherAccounts,
                              shiftDrawer: hasOpenShift,
                            ),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: headlineColor.withValues(alpha: 0.85),
                      ),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
            // المكوّنات: كل واحد سطره ورقمه.
            for (int i = 0; i < rows.length; i++) ...<Widget>[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  color: scheme.outlineVariant,
                ),
              rows[i],
            ],
          ],
        ),
      ),
    );
  }

  /// عنوان الرقم الكبير لازم يوصف **نفس الصفوف** اللي داخلة فيه. لو الشركة
  /// عندها حساب نقدي من غير خزنة (بطاقة/بنك)، الرقم بيدخل فيه، فالسطر بيتكتب
  /// باسمه — ممنوع عنوان يوصف أقل من الرقم.
  static String _caption(
    List<TreasuryBalance> drawer,
    List<TreasuryBalance> custody,
    List<TreasuryBalance> otherAccounts, {
    bool shiftDrawer = false,
  }) {
    final List<String> parts = <String>[
      if (drawer.isNotEmpty) (shiftDrawer ? 'درج الوردية' : 'رصيد الدرج'),
      if (custody.isNotEmpty) 'عهد المندوبين',
      for (final TreasuryBalance account in otherAccounts) account.name,
    ];
    if (parts.isEmpty) return 'لا توجد خزائن';
    if (parts.length == 1) return parts.single;
    return '${parts.sublist(0, parts.length - 1).join(' و')} و${parts.last}';
  }

  static String _custodySubtitle(List<TreasuryBalance> custody) {
    if (custody.length == 1) {
      final String? name = _custodyRepName(custody.single);
      return name == null ? 'مندوب واحد' : 'مندوب واحد ($name)';
    }
    return '${custody.length} مناديب';
  }

  /// اسم المندوب: من `salesRepName`، ولو الخزنة مش مربوطة بمندوب في الجدول
  /// بناخده من اسم الخزنة نفسها («عهد خالد إبراهيم» → «خالد إبراهيم»).
  /// QA شاف السطر بيقول «مندوب واحد» من غير اسم والاسم موجود في البيانات.
  static String? _custodyRepName(TreasuryBalance treasury) {
    final String? rep = treasury.salesRepName?.trim();
    if (rep != null && rep.isNotEmpty) return rep;
    String name = treasury.name.trim();
    for (final String prefix in <String>['عهدة ', 'عهد ']) {
      if (name.startsWith(prefix)) {
        name = name.substring(prefix.length).trim();
        break;
      }
    }
    return name.isEmpty ? null : name;
  }
}

/// سطر مكوّن تحت الإجمالي: أيقونة + اسم + (سطر توضيحي) + الرقم.
class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.amount,
    required this.money,
    this.subtitle,
    this.negative = false,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final String amount;
  final NumberFormat money;
  final bool negative;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: scheme.primary),
          ),
          const SizedBox(width: AppSpacing.s10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Text(
            amount,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: negative ? scheme.error : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// نسخ الإجمالي — الأيقونة اللي في الموك أب.
class _CopyAmountButton extends StatelessWidget {
  const _CopyAmountButton({required this.amount});
  final String amount;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: 'نسخ الإجمالي',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      icon: Icon(
        Icons.copy_all_outlined,
        size: 18,
        color: scheme.onPrimary.withValues(alpha: 0.9),
      ),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: amount));
        if (!context.mounted) return;
        if (!context.mounted) return;
        showAppMessage(context, 'تم نسخ الإجمالي');
      },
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
          const SizedBox(width: AppSpacing.s8),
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
          const SizedBox(width: AppSpacing.s12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(_movementLabel(transaction), style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: AppSpacing.s2),
            Text('${transaction.accountName} · ${dateTime.format(transaction.transactionDate.toLocal())}', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
          ])),
          const SizedBox(width: AppSpacing.s8),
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
    required this.accountTypes,
    required this.overview,
    required this.shiftDrawer,
    required this.treasuries,
    required this.treasuriesLoading,
    required this.dayTotals,
    required this.transactions,
    required this.shift,
    required this.expectedCash,
    required this.money,
    required this.onOpenShift,
    required this.shiftPending,
    required this.onCloseShift,
    required this.onIncome,
    required this.onExpense,
    required this.onRefresh,
  });

  final CashOverview overview;

  /// «درج الوردية» = متوقع الوردية المفتوحة، أو null لو مفيش وردية.
  final double? shiftDrawer;

  /// أرصدة الخزائن (خزنة الفرع + عهد المندوبين).
  final List<TreasuryBalance> treasuries;

  /// الأرصدة لسه بتتحمّل: بنعرض «—» بدل صفر غلط.
  final bool treasuriesLoading;

  /// وارد/صادر اليوم من الداتابيز — `null` يعني لسه بيحمّل أو فشل، وبنعرض
  /// «—» بدل رقم من قايمة ناقصة.
  final CashFlowSummary? dayTotals;

  final List<CashTransaction> transactions;
  final Shift? shift;

  /// حالة الوردية لسه بتوصل — الشريط بيعرض «—» بدل ادّعاء مفتوحة/مقفولة.
  final bool shiftPending;

  /// المتوقع في الدرج، محسوب بنفس معادلة التقرير. `null` = لسه بيتحسب.
  final double? expectedCash;
  final NumberFormat money;
  final VoidCallback onOpenShift;
  final void Function(Shift shift) onCloseShift;
  final VoidCallback onIncome;
  final VoidCallback onExpense;
  final Future<void> Function() onRefresh;

  final Map<String, CashAccountType> accountTypes;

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

  /// «—» لحد ما الأرقام توصل من الداتابيز. الرقم الناقص بيبان، الغلط لأ.
  /// رقم اليوم في شريط الخزنة.
  ///
  /// السالب بيتكتب والإشارة **جنب الرقم** مش قبل رمز العملة: `format()`
  /// بترجّع «-ج.م 200.00»، وفي سطر RTL الإشارة بتطلع في آخره فمحدش بيشوفها
  /// (٢٥ ديسمبر: «صافي اليوم 200.00» وهو فعلاً -200.00 على وارد 300 وصادر
  /// 500). الرقم كان صح — العرض هو اللي كان بيخبّي الإشارة.
  String _today(double? value) {
    if (value == null) return '—';
    if (value < -0.005) {
      final String body = AppFormatters.moneyPlain(value);
      final String symbol = AppFormatters.amountSymbol.trim();
      return symbol.isEmpty ? body : '$body $symbol';
    }
    return widget.money.format(value);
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
            context.goNamed(AppRouter.shiftsName),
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
                    label: widget.shiftPending
                        ? 'الوردية…'
                        : (shiftOpen
                            ? 'وردية مفتوحة ${_CashRegisterPageState._dateTime.format(shift.openedAt.toLocal())}'
                            : 'لا توجد وردية مفتوحة'),
                    icon: widget.shiftPending
                        ? Icons.hourglass_empty
                        : (shiftOpen
                            ? Icons.lock_open_outlined
                            : Icons.lock_outline),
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
                    onPressed: () => context.goNamed(AppRouter.shiftsName),
                  ),
                  const SizedBox(width: AppSpacing.s6),
                  DesktopBarButton(
                    icon: Icons.assessment_outlined,
                    label: 'تقارير الخزنة',
                    onPressed: () => context.goNamed(AppRouter.cashReportsName),
                  ),
                  const SizedBox(width: AppSpacing.s6),
                  DesktopBarButton(
                    icon: Icons.refresh,
                    label: 'تحديث',
                    shortcut: 'F5',
                    onPressed: () => widget.onRefresh(),
                  ),
                  const SizedBox(width: AppSpacing.s6),
                  DesktopBarButton(
                    icon: shiftOpen ? Icons.lock_outline : Icons.play_arrow,
                    label: shiftOpen ? 'تقفيل الوردية' : 'فتح وردية',
                    primary: true,
                    // الحالة مش معروفة = مفيش زرار بيدّعي إن فيه وردية تقفل
                    // أو مفيش وردية تفتح.
                    onPressed: widget.shiftPending
                        ? null
                        : (shiftOpen
                            ? () => widget.onCloseShift(shift)
                            : widget.onOpenShift),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                // نفس كارت «شكل ب» بتاع الموبايل — الرقم الكبير إجمالي
                // النقدية، والدرج والعهد صفّين تحته.
                child: _CashSummaryCard(
                  treasuries: widget.treasuries,
                  money: widget.money,
                  shiftDrawer: widget.shiftDrawer,
                  hasOpenShift: widget.shift != null,
                  shiftPending: widget.shiftPending,
                  accountTypes: widget.accountTypes,
                  compact: true,
                  loading: widget.treasuriesLoading,
                ),
              ),
              DesktopKpiStrip(
                items: <DesktopKpi>[
                  DesktopKpi(
                    // خزائن فعلية — الحساب النقدي من غير خزنة مش خزنة.
                    // وطول التحميل «—» بدل صفر.
                    'خزائن',
                    widget.treasuriesLoading
                        ? '—'
                        : '${widget.treasuries.where((TreasuryBalance t) => t.kind != 'account').length}',
                  ),
                  DesktopKpi(
                    'وارد اليوم',
                    _today(widget.dayTotals?.totalIn),
                    tone: DesktopKpiTone.success,
                  ),
                  DesktopKpi(
                    'صادر اليوم',
                    _today(widget.dayTotals?.totalOut),
                    tone: DesktopKpiTone.danger,
                  ),
                  DesktopKpi(
                    // «صافي اليوم» = كل حركات الخزنة النهاردة، كل الحسابات
                    // (نقدي + بطاقة + بنك) وكل الورديات. «المتوقع» تحته
                    // = درج الوردية المفتوحة بالنقدي بس. الرقمين مش نفس
                    // الحاجة، والليبل لازم يقول.
                    'صافي اليوم (كل الحسابات)',
                    widget.dayTotals == null
                        ? _today(null)
                        : _today(widget.dayTotals!.totalIn - widget.dayTotals!.totalOut),
                  ),
                  DesktopKpi(
                    // المتوقع في الدرج: الافتتاحي + صافي حركات الوردية، من نفس
                    // مزوّد كل الشاشات. كان الشيبس جنبه «رصيد الافتتاح» بس،
                    // والرقمين اتلخبطوا على الكاشير.
                    'المتوقع في الدرج',
                    widget.expectedCash == null
                        ? '—'
                        : widget.money.format(widget.expectedCash!),
                    tone: DesktopKpiTone.primary,
                    emphasized: true,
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
                                const SizedBox(width: AppSpacing.s8),
                                Text(
                                  '${widget.transactions.length} حركة',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.s6),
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
                              'حركة سريعة',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.s6),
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
                                const SizedBox(width: AppSpacing.s6),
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
                              const SizedBox(height: AppSpacing.s8),
                              Text(
                                'افتح وردية الأول عشان تسجّل وارد أو صادر.',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.s14),
                            if (shift != null) ...<Widget>[
                              Text(
                                'الوردية الحالية',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.s6),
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
                                  <String>[
                                    'المتوقع في الدرج',
                                    widget.expectedCash == null
                                        ? '—'
                                        : widget.money.format(
                                            widget.expectedCash!,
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
