// lib/features/custody/presentation/pages/custody_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/mobile_split_table.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../../core/text/arabic_search.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../providers/custody_providers.dart';

class CustodyPage extends ConsumerStatefulWidget {
  const CustodyPage({super.key, this.onAddRep, this.embedded = true});

  /// فتح فورم «مندوب جديد» — جاي من صفحة «الفريق» عشان الحالة الفاضية
  /// تبقى قابلة للتنفيذ في نفس المكان.
  final VoidCallback? onAddRep;

  /// جوه تاب «العهدة» في صفحة «الفريق»: الهيدر بتاع صفحة الفريق هو اللي
  /// شايل العنوان، فالصفحة هنا مابترسمش شل تاني.
  ///
  /// بقت كمان بند مستقل في الدرج («العهدة والمندوبين»)، وساعتها بترسم
  /// شلها بنفسها: عنوان + سطر الفرع + رجوع.
  final bool embedded;

  @override
  ConsumerState<CustodyPage> createState() => _CustodyPageState();
}

class _CustodyPageState extends ConsumerState<CustodyPage> {
  /// بحث بالاسم في القايمة — العميل بيدوّر على مندوب بالاسم، مش بيلف.
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // القايمة بتتبني من admin_list_rep_custody مرة واحدة وقت أول قراءة.
    // الشاشة بتتفتح من تاب «العهدة» بعد ما المستخدم يضيف مندوب من «الفريق»،
    // وساعتها البيانات المتخزنة قديمة والمندوب الجديد مش بيظهر غير بعد
    // refresh كامل للصفحة. فبنعيد التحميل كل مرة الشاشة تتفتح.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(custodyRepsProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(custodyRepsProvider);
    final Widget content = async.when(
      loading: () => const AppLoader(),
      error: (Object e, StackTrace _) => AppErrorView(
        title: 'تعذّر التحميل',
        message: translateCustodyError(e),
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.read(custodyRepsProvider.notifier).refresh(),
      ),
      data: (List<CustodyRepSummary> all) {
        if (all.isEmpty) {
          return AppEmptyView(
            icon: Icons.inventory_2_outlined,
            title: 'لا يوجد مندوبين',
            message: 'ضيف مندوبين من صفحة الفريق الأول.',
            // البند المستقل مش جاي من «الفريق»، فمفيش `onAddRep`: بنروح
            // لصفحة الفريق اللي فيها «إضافة مندوب» بدل ما الحالة الفاضية
            // تفضل من غير أي إجراء.
            action: widget.onAddRep != null
                ? AppButton(
                    label: 'إضافة مندوب',
                    icon: Icons.person_add_alt,
                    onPressed: widget.onAddRep!,
                  )
                : widget.embedded
                    ? null
                    : AppButton(
                        label: 'إضافة مندوب من الفريق',
                        icon: Icons.person_add_alt,
                        onPressed: () =>
                            context.goNamed(AppRouter.employeesName),
                      ),
          );
        }

        // الأعلى عهدة الأول — زي ما الموك أب المعتمد بيقول.
        final List<CustodyRepSummary> sorted = <CustodyRepSummary>[...all]
          ..sort((CustodyRepSummary a, CustodyRepSummary b) =>
              b.cashBalance.compareTo(a.cashBalance));

        // البحث بالاسم، وبنفس تطبيع البحث العربي المستخدم في باقي التطبيق
        // (أ/إ/آ → ا، ة → ه، ى → ي) عشان «على» يلاقي «علي».
        final String needle = normalizeArabicForSearch(_query.trim());
        final List<CustodyRepSummary> visible = needle.isEmpty
            ? sorted
            : sorted
                .where((CustodyRepSummary r) =>
                    normalizeArabicForSearch(r.fullName).contains(needle))
                .toList(growable: false);

        final double totalCash =
            Money.sum(sorted.map((CustodyRepSummary r) => r.cashBalance))
                .toDouble();
        final int withCash =
            sorted.where((CustodyRepSummary r) => r.hasCash).length;
        final int notClosed = sorted
            .where((CustodyRepSummary r) => !r.isProvisioned || !r.isCustody)
            .length;

        DateTime? lastUpdate;
        for (final CustodyRepSummary r in sorted) {
          final DateTime? at = r.cashLastMovement;
          if (at != null && (lastUpdate == null || at.isAfter(lastUpdate))) {
            lastUpdate = at;
          }
        }

        return RefreshIndicator(
          onRefresh: () => ref.read(custodyRepsProvider.notifier).refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s10),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'ابحث باسم المندوب',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.r12),
                    ),
                  ),
                  onChanged: (String value) => setState(() => _query = value),
                ),
              ),
              _TotalCustodyCard(total: totalCash, lastUpdate: lastUpdate),
              const SizedBox(height: AppSpacing.s10),
              _SummaryChips(withCash: withCash, notClosed: notClosed),
              const SizedBox(height: AppSpacing.s14),
              const _ListHeader(title: 'المندوبين', trailing: 'الأعلى عهدة الأول'),
              const SizedBox(height: AppSpacing.s8),
              if (isDeskLayout(context))
                _CustodyRepsDesktopTable(reps: visible)
              else
              MobileSplitTable(
                headers: const <String>[
                  'المندوب',
                  'أصناف',
                  'كمية',
                  'نقدية',
                ],
                moneyColumn: 3,
                flex: const <double>[3, 1, 1.1, 1.8],
                rows: <List<String>>[
                  for (final CustodyRepSummary r in visible)
                    <String>[
                      r.fullName,
                      AppFormatters.integer(r.distinctProducts),
                      _qty(r.totalStockQty),
                      r.isProvisioned && r.isCustody
                          ? AppFormatters.moneyPlain(r.cashBalance)
                          : '—',
                    ],
                ],
                // زرار الإجراءات بيودّي لنفس صفحة تفاصيل المندوب اللي كان
                // الضغط على الصف بيفتحها.
                rowActions: <List<PageAction>?>[
                  for (final CustodyRepSummary r in visible)
                    <PageAction>[
                      PageAction(
                        icon: Icons.chevron_left,
                        label: 'تفاصيل المندوب',
                        onSelected: () => context.goNamed(
                          AppRouter.repCustodyDetailName,
                          pathParameters: <String, String>{
                            'id': r.salesRepId,
                          },
                        ),
                      ),
                    ],
                ],
              ),
              const SizedBox(height: AppSpacing.s8),
              // أدوات موجودة قبل التصميم ده: الخزنة الرئيسية وطلبات البضاعة.
              // الموك أب مافيهاش، فمكانها تحت القائمة لحد ما محمد يقرر.
              const _MainTreasuryCard(),
              const SizedBox(height: AppSpacing.s10),
              const _PendingRequestsBanner(),
            ],
          ),
        );
      },
    );

    if (widget.embedded) return content;

    // بند مستقل في الدرج: الصفحة بترسم شلها بنفسها.
    return AppShell(
      appBar: AppBar(
        title: const Text('العهدة والمندوبين'),
        leading: BackButton(onPressed: _back),
      ),
      appBarSubtitle: ref
          .watch(companyContextProvider)
          .currentBranch
          ?.name,
      body: content,
    );
  }

  /// رجوع البند المستقل: للصفحة اللي تحتها لو فيه ستاك، وإلا «الفريق»
  /// (اللي البند عايش تحته في الدرج).
  void _back() {
    final GoRouter router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go(AppRouter.employeesPath);
    }
  }
}

// ═══════════════════════════ القائمة ═══════════════════════════

class _TotalCustodyCard extends StatelessWidget {
  const _TotalCustodyCard({required this.total, this.lastUpdate});

  final double total;
  final DateTime? lastUpdate;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    lastUpdate == null
                        ? 'مفيش تحديث'
                        : 'آخر تحديث ${AppFormatters.time(lastUpdate!)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.storage_outlined,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.s6),
                        Text(
                          'إجمالي العهود',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s10),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                AppFormatters.balanceWithCurrency(total),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryChips extends StatelessWidget {
  const _SummaryChips({required this.withCash, required this.notClosed});

  final int withCash;
  final int notClosed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    Widget chip(IconData icon, String label, Color fg, Color bg) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: AppSpacing.s6),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        chip(
          Icons.groups_outlined,
          '$withCash مندوبين عليهم عهدة',
          scheme.onSurfaceVariant,
          scheme.surfaceContainerHighest,
        ),
        if (notClosed > 0)
          chip(
            Icons.warning_amber_rounded,
            '$notClosed لسه ماتقفّلش',
            AppColors.warning,
            scheme.surfaceContainerHighest,
          ),
      ],
    );
  }
}

class _ListHeader extends StatelessWidget {
  const _ListHeader({required this.title, required this.trailing});

  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const Spacer(),
        Text(
          trailing,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}


String _qty(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toStringAsFixed(1);

// ═══════════════════════ Pending Requests Banner ═══════════════════════

class _PendingRequestsBanner extends ConsumerWidget {
  const _PendingRequestsBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(allStockRequestsProvider);
    final pendingCount =
        async.valueOrNull?.where((r) => r.status == 'pending').length ?? 0;

    if (pendingCount == 0) return const SizedBox.shrink();

    return Material(
      color: AppColors.pending,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.goNamed(AppRouter.custodyRequestsName),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: <Widget>[
              const Icon(Icons.notifications_active, color: AppColors.onBrand),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: Text(
                  'لديك $pendingCount طلب توريد بضاعة جديد',
                  style: const TextStyle(
                      color: AppColors.onBrand, fontWeight: FontWeight.bold),
                ),
              ),
              const Icon(Icons.chevron_left, color: AppColors.onBrand),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════ Main Treasury Card ═══════════════════════

class _MainTreasuryCard extends ConsumerWidget {
  const _MainTreasuryCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(mainTreasuryBalanceProvider);
    return async.when(
      loading: () => const SizedBox(
        height: 80,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (Object e, StackTrace _) => Text(translateCustodyError(e)),
      data: (double balance) {
        final bool low = balance < 100;
        final Color color =
            low ? AppColors.warningFgStrong : AppColors.tealAction;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: <Color>[
                color.withValues(alpha: 0.15),
                color.withValues(alpha: 0.05),
              ],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.account_balance, color: color, size: 28),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // الرقم ده خزنة الفرع الرئيسي لوحدها، مش إجمالي النقد:
                    // الخزنة فيها كمان خزنة المندوب، وتقرير الخزنة بيجمع
                    // الحساب كله. الاسم لازم يقول كده عشان الرقم ما يضلّلش.
                    Text(
                      'خزنة الفرع الرئيسي',
                      style: TextStyle(
                        fontSize: AppFontSize.f12,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      AppFormatters.money(balance),
                      style: TextStyle(
                        fontSize: AppFontSize.f20,
                        fontWeight: FontWeight.w900,
                        color: color,
                      ),
                    ),
                    if (low)
                      Text(
                        'أضف رصيداً قبل التسليم',
                        style: TextStyle(fontSize: AppFontSize.f11, color: color),
                      ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _seedDialog(context, ref),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('إيداع'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _seedDialog(BuildContext context, WidgetRef ref) async {
    final TextEditingController ctrl = TextEditingController();
    bool loading = false;
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setSt) => AlertDialog(
          title: const Text('إيداع رصيد افتتاحي'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'المبلغ',
              prefixIcon: Icon(Icons.attach_money),
              border: OutlineInputBorder(),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: loading ? null : () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton.icon(
              onPressed: loading
                  ? null
                  : () async {
                      final double? d = double.tryParse(ctrl.text.trim());
                      if (d == null || d <= 0) return;
                      setSt(() => loading = true);
                      try {
                        await ref
                            .read(custodyRepsProvider.notifier)
                            .seedMainTreasury(d);
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        if (!context.mounted) return;
                        showAppMessage(context, 'تم الإيداع');
                      } on Object catch (e) {
                        setSt(() => loading = false);
                        if (!ctx.mounted) return;
                        showAppMessage(ctx, translateCustodyError(e),
                            kind: AppMessageKind.error);
                      }
                    },
              icon: loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: const Text('إيداع'),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════ جدول المندوبين (ديسكتوب) ═══════════════════════

/// نفس بيانات جدول الموبايل، بس بأعمدة ديسكتوب حقيقية بعرض معقول بدل ما
/// الجدول يتمدّد على الشاشة.
class _CustodyRepsDesktopTable extends StatelessWidget {
  const _CustodyRepsDesktopTable({required this.reps});

  final List<CustodyRepSummary> reps;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: (reps.length * Desk.rowHeight + Desk.headerHeight + 2)
          .clamp(120.0, 460.0),
      child: Container(
        decoration: deskPanelDecoration(context),
        clipBehavior: Clip.antiAlias,
        child: DesktopDataTable<CustodyRepSummary>(
          rows: reps,
          rowKey: (CustodyRepSummary r) => r.salesRepId,
          openOnTap: true,
          onOpen: (String id) => context.goNamed(
            AppRouter.repCustodyDetailName,
            pathParameters: <String, String>{'id': id},
          ),
          columns: <DesktopDataColumn<CustodyRepSummary>>[
            DesktopDataColumn<CustodyRepSummary>(
              label: 'المندوب',
              flex: 4,
              sortValue: (CustodyRepSummary r) => r.fullName,
              cell: (BuildContext context, CustodyRepSummary r) => Text(
                r.fullName,
                style: deskText(
                  size: Desk.fontSize,
                  weight: FontWeight.w700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            DesktopDataColumn<CustodyRepSummary>(
              label: 'أصناف',
              width: 90,
              align: TextAlign.end,
              sortValue: (CustodyRepSummary r) => r.distinctProducts,
              cell: (BuildContext context, CustodyRepSummary r) => Text(
                AppFormatters.integer(r.distinctProducts),
                style: deskText(size: Desk.fontSize, tabular: true),
              ),
            ),
            DesktopDataColumn<CustodyRepSummary>(
              label: 'كمية',
              width: 90,
              align: TextAlign.end,
              sortValue: (CustodyRepSummary r) => r.totalStockQty,
              cell: (BuildContext context, CustodyRepSummary r) => Text(
                _qty(r.totalStockQty),
                style: deskText(size: Desk.fontSize, tabular: true),
              ),
            ),
            DesktopDataColumn<CustodyRepSummary>(
              label: 'نقدية',
              width: 130,
              align: TextAlign.end,
              sortValue: (CustodyRepSummary r) => r.cashBalance,
              cell: (BuildContext context, CustodyRepSummary r) =>
                  r.isProvisioned && r.isCustody
                      ? DeskMoneyText(AppFormatters.moneyPlain(r.cashBalance))
                      : Text(
                          '—',
                          style: deskText(
                            size: Desk.fontSize,
                            color: DeskColors.neutral,
                          ),
                        ),
            ),
            DesktopDataColumn<CustodyRepSummary>(
              label: 'آخر حركة',
              width: 120,
              align: TextAlign.end,
              sortValue: (CustodyRepSummary r) =>
                  r.cashLastMovement?.millisecondsSinceEpoch ?? 0,
              cell: (BuildContext context, CustodyRepSummary r) => Text(
                r.cashLastMovement == null
                    ? '—'
                    : AppFormatters.date(r.cashLastMovement!),
                style: deskText(
                  size: Desk.smallFontSize,
                  color: DeskColors.neutral,
                ),
              ),
            ),
            DesktopDataColumn<CustodyRepSummary>(
              label: 'الحالة',
              width: 96,
              cell: (BuildContext context, CustodyRepSummary r) =>
                  r.isProvisioned && r.isCustody
                      ? const DeskBadge(
                          label: 'عهدة',
                          foreground: DeskColors.success,
                          background: DeskColors.successBg,
                        )
                      : const DeskBadge(
                          label: 'غير مفعّل',
                          foreground: DeskColors.neutral,
                          background: DeskColors.neutralBg,
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
