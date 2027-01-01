// lib/features/custody/presentation/pages/custody_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/text/arabic_search.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/custody_repository.dart' show translateCustodyError;
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/stock_request.dart';
import '../providers/custody_providers.dart';
import '../widgets/custody_transfer_dialog.dart';
import 'custody_delivery_page.dart';
import '../widgets/custody_transfer_desktop_dialog.dart';

/// شاشة «العهدة والمندوبين» — نفس التصميم المعتمد (موك محمد):
///
/// ١) كارت إجمالي: إجمالي العهد والنقدية مع المندوبين، وتحته ثلاث شرائح
///    (عدد المندوبين · الورديات المفتوحة · مبيعات النهارده).
/// ٢) صف الأزرار: تحويل عهدة · تحصيل نقدي · طلب توريد.
/// ٣) بحث باسم المندوب.
/// ٤) كارت لكل مندوب: الاسم + شارة الوردية + آخر حركة + العهدة والنقدية
///    ومبيعات النهارده.
/// وعلى الويندوز نفس الحاجات في جدول، وتحته حركات العهدة النهارده.
class CustodyPage extends ConsumerStatefulWidget {
  const CustodyPage({super.key, this.onAddRep, this.embedded = true});

  /// فتح فورم «مندوب جديد» — جاي من صفحة «الفريق» عشان الحالة الفاضية
  /// تبقى قابلة للتنفيذ في نفس المكان.
  final VoidCallback? onAddRep;

  /// جوه تاب «العهدة» في صفحة «الفريق»: الهيدر بتاع صفحة الفريق هو اللي
  /// شايل العنوان، فالصفحة هنا مابترسمش شل تاني.
  ///
  /// بقت كمان بند مستقل في الدرج («العهدة والمندوبين»)، وساعتها بترسم
  /// شلها بنفسها: عنوان + سطر الفرع + جرس + رجوع.
  final bool embedded;

  @override
  ConsumerState<CustodyPage> createState() => _CustodyPageState();
}

class _CustodyPageState extends ConsumerState<CustodyPage> {
  /// بحث بالاسم في القايمة — العميل بيدوّر على مندوب بالاسم، مش بيلف.
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    // الشاشة بتتفتح من الدرج أو من تاب «العهدة» بعد ما المستخدم يضيف مندوب،
    // وساعتها الكاش القديم مش فيه المندوب الجديد — فبنعيد التحميل كل فتحة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(custodyOverviewProvider);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<CustodyRepSummary>> async =
        ref.watch(custodyOverviewProvider);

    final Widget content = async.when(
      loading: () => const AppLoader(),
      error: (Object e, StackTrace _) => AppErrorView(
        title: 'تعذّر التحميل',
        message: translateCustodyError(e),
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.read(custodyOverviewProvider.notifier).refresh(),
      ),
      data: _buildData,
    );

    if (widget.embedded) return content;

    final String subtitle = _headerSubtitle();
    return AppShell(
      // بند رئيسي في السايد بار: زرار القايمة هو اللي فوق، مش سهم رجوع.
      // [AppShell] بيرسمه لوحده لأي راوت جذري، فمابنمررش `leading` هنا.
      appBar: AppBar(title: const Text('العهدة والمندوبين')),
      appBarSubtitle: subtitle.isEmpty ? null : subtitle,
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.notifications_none,
          label: 'الإشعارات',
          onSelected: () => context.goNamed(AppRouter.notificationsName),
        ),
      ],
      body: content,
    );
  }

  /// «اسم الشركة · الفرع» زي الموك — الجزء الناقص بيتشال مش بيتكتب فاضي.
  String _headerSubtitle() {
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    return <String?>[ctx.currentCompany?.name, ctx.currentBranch?.name]
        .whereType<String>()
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .join(' · ');
  }

  Widget _buildData(List<CustodyRepSummary> all) {
    if (all.isEmpty) {
      return AppEmptyView(
        icon: Icons.inventory_2_outlined,
        title: 'لا يوجد مندوبين',
        message: 'ضيف مندوبين من صفحة الفريق الأول.',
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

    // الأعلى عهدة الأول — زي ما الموك المعتمد بيقول.
    final List<CustodyRepSummary> sorted = <CustodyRepSummary>[...all]
      ..sort((CustodyRepSummary a, CustodyRepSummary b) =>
          b.stockValueCost.compareTo(a.stockValueCost));

    // البحث بالاسم بنفس تطبيع البحث العربي المستخدم في باقي التطبيق
    // (أ/إ/آ → ا، ة → ه، ى → ي) عشان «على» يلاقي «علي».
    final String needle = normalizeArabicForSearch(_query.trim());
    final List<CustodyRepSummary> visible = needle.isEmpty
        ? sorted
        : sorted
            .where((CustodyRepSummary r) =>
                normalizeArabicForSearch(r.fullName).contains(needle))
            .toList(growable: false);

    final _Totals totals = _Totals.from(sorted);

    return isDeskLayout(context)
        ? _desktopBody(visible, totals)
        : _mobileBody(visible, totals);
  }

  Future<void> _refresh() async {
    ref.invalidate(custodyRepsProvider);
    await ref.read(custodyOverviewProvider.notifier).refresh();
  }

  // ═══════════════════════════ موبايل ═══════════════════════════

  Widget _mobileBody(List<CustodyRepSummary> reps, _Totals totals) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s12,
          AppSpacing.s12,
          AppSpacing.s12,
          AppSpacing.s24,
        ),
        children: <Widget>[
          _HeroCard(totals: totals),
          const SizedBox(height: AppSpacing.s10),
          _ActionRow(
            onTransfer: _transferCustody,
            onCollect: _collectCash,
            onSupplyRequest: _openSupplyRequests,
            pendingRequests: _pendingRequestsCount(),
          ),
          const SizedBox(height: AppSpacing.s10),
          TextField(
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
          const SizedBox(height: AppSpacing.s14),
          _ListHeader(title: 'المندوبين', trailing: 'الأعلى عهدة الأول'),
          const SizedBox(height: AppSpacing.s8),
          for (final CustodyRepSummary r in reps) ...<Widget>[
            _RepCard(
              rep: r,
              onTap: () => context.goNamed(
                AppRouter.repCustodyDetailName,
                pathParameters: <String, String>{'id': r.salesRepId},
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
          ],
          if (reps.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s16),
              child: Text(
                'مفيش مندوب بالاسم ده',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.meta,
                    ),
              ),
            ),
          const SizedBox(height: AppSpacing.s12),
          const _MainTreasuryCard(),
        ],
      ),
    );
  }

  // ═══════════════════════════ ديسكتوب ═══════════════════════════

  Widget _desktopBody(List<CustodyRepSummary> reps, _Totals totals) {
    return Padding(
      padding: const EdgeInsets.all(Desk.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _DeskSummary(totals: totals),
          const SizedBox(height: Desk.gap),
          Row(
            children: <Widget>[
              DeskPrimaryButton(
                label: 'تحويل عهدة',
                icon: Icons.swap_horiz,
                onPressed: _transferCustody,
              ),
              const SizedBox(width: AppSpacing.s6),
              DeskActionButton(
                label: 'تحصيل نقدي',
                icon: Icons.payments_outlined,
                onPressed: _collectCash,
              ),
              const SizedBox(width: AppSpacing.s6),
              DeskActionButton(
                label: 'طلب توريد',
                icon: Icons.assignment_outlined,
                onPressed: _openSupplyRequests,
              ),
              const SizedBox(width: AppSpacing.s10),
              DeskChip(
                label: '${totals.openShifts} وردية مفتوحة',
                icon: Icons.schedule,
                color: AppColors.infoSky,
              ),
              const Spacer(),
              DeskIconButton(
                icon: Icons.refresh,
                tooltip: 'تحديث',
                onPressed: _refresh,
              ),
              const SizedBox(width: AppSpacing.s6),
              DesktopSearchBox(
                controller: _search,
                hint: 'ابحث باسم المندوب',
                width: Desk.colValue * 2.4,
                onChanged: (String value) => setState(() => _query = value),
              ),
            ],
          ),
          const SizedBox(height: Desk.gap),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _DeskRepsTable(reps: reps),
                  const SizedBox(height: Desk.gap),
                  _MovementsPanel(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════ الإجراءات ═══════════════════════════

  int _pendingRequestsCount() {
    final List<StockRequest>? list =
        ref.watch(allStockRequestsProvider).valueOrNull;
    if (list == null) return 0;
    return list.where((StockRequest r) => r.status == 'pending').length;
  }

  void _openSupplyRequests() =>
      context.goNamed(AppRouter.custodyRequestsName);

  /// «تحويل عهدة»: اختار المندوب، بعدين تسليم أو استرجاع بضاعة — نفس مسار
  /// `CustodyDeliveryPage` الموجود في تفاصيل المندوب، مش مسار جديد.
  Future<void> _transferCustody() async {
    // الديسكتوب: نافذة واحدة فيها المندوبين والأصناف والاتجاه — بدل 3 خطوات.
    if (isDeskLayout(context)) {
      await _transferCustodyDesktop();
      return;
    }
    final CustodyRepSummary? rep = await _pickRep('تحويل عهدة');
    if (rep == null || !mounted) return;
    final String? dir = await _pickStockDirection(rep);
    if (dir == null || !mounted) return;
    await _openStockTransfer(rep, dir);
  }

  Future<void> _transferCustodyDesktop() async {
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) return;

    final List<CustodyRepSummary> reps =
        ref.read(custodyOverviewProvider).valueOrNull ??
            const <CustodyRepSummary>[];
    if (reps.isEmpty) {
      showAppMessage(context, 'مفيش مندوبين. ضيف مندوبين من صفحة الفريق الأول.',
          kind: AppMessageKind.error);
      return;
    }

    // مصدر التسليم = المخزن الرئيسي للفرع.
    String? mainWarehouseId;
    final List<Map<String, dynamic>> warehouses =
        await ref.read(custodyRepositoryProvider).listWarehouses(companyId);
    for (final Map<String, dynamic> w in warehouses) {
      if (w['kind'] == 'main') {
        mainWarehouseId = w['id'] as String;
        break;
      }
    }
    if (!mounted) return;
    if (mainWarehouseId == null) {
      showAppMessage(context, 'مفيش مخزن رئيسي للفرع.',
          kind: AppMessageKind.error);
      return;
    }

    final bool? ok = await showCustodyTransferDesktopDialog(
      context: context,
      reps: reps,
      mainWarehouseId: mainWarehouseId,
    );
    if (ok == true && mounted) {
      showAppMessage(context, 'تم تحويل العهدة');
      await _refresh();
    }
  }

  /// «تحصيل نقدي» = استرجاع نقدي من المندوب للخزنة (`direction: 'return'`).
  Future<void> _collectCash() async {
    final CustodyRepSummary? rep = await _pickRep('تحصيل نقدي');
    if (rep == null || !mounted) return;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (_) => CustodyTransferDialog(
        repId: rep.salesRepId,
        repName: rep.fullName,
        direction: 'return',
      ),
    );
    if (ok == true && mounted) {
      showAppMessage(context, 'تم التحصيل');
      await _refresh();
    }
  }

  Future<CustodyRepSummary?> _pickRep(String title) {
    final List<CustodyRepSummary> reps =
        ref.read(custodyOverviewProvider).valueOrNull ??
            const <CustodyRepSummary>[];
    if (reps.isEmpty) return Future<CustodyRepSummary?>.value();
    return showModalBottomSheet<CustodyRepSummary>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s16,
                vertical: AppSpacing.s8,
              ),
              child: Row(
                children: <Widget>[
                  Text(
                    title,
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const Spacer(),
                  Text(
                    'اختار المندوب',
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                          color: AppColors.meta,
                        ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final CustodyRepSummary r in reps)
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(r.fullName),
                      subtitle: Text(
                        'العهدة ${AppFormatters.money(r.stockValueCost)}'
                        ' · نقدية ${AppFormatters.money(r.cashBalance)}',
                      ),
                      onTap: () => Navigator.pop(ctx, r),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _pickStockDirection(CustodyRepSummary rep) {
    return showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(rep.fullName),
        content: const Text('تحويل بضاعة لمين؟'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'assign'),
            child: const Text('تسليم للمندوب'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'return'),
            child: const Text('استرجاع من المندوب'),
          ),
        ],
      ),
    );
  }

  Future<void> _openStockTransfer(CustodyRepSummary rep, String dir) async {
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) return;

    String? src;
    String srcName = 'مخزن المندوب';
    if (dir == 'assign') {
      final List<Map<String, dynamic>> whs =
          await ref.read(custodyRepositoryProvider).listWarehouses(companyId);
      for (final Map<String, dynamic> w in whs) {
        if (w['kind'] == 'main') {
          src = w['id'] as String;
          srcName = (w['name'] as String?) ?? srcName;
          break;
        }
      }
    } else {
      src = rep.warehouseId;
    }
    if (src == null || !mounted) return;

    final bool? ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CustodyDeliveryPage(
          repId: rep.salesRepId,
          repName: rep.fullName,
          direction: dir,
          sourceWarehouseId: src!,
          sourceWarehouseName: srcName,
        ),
      ),
    );
    if (ok == true && mounted) {
      showAppMessage(
        context,
        dir == 'assign' ? 'تم تسليم البضاعة' : 'تم استرجاع البضاعة',
      );
      await _refresh();
    }
  }

}

// ═══════════════════════════ الإجماليات ═══════════════════════════

class _Totals {
  const _Totals({
    required this.custody,
    required this.cash,
    required this.reps,
    required this.openShifts,
    required this.todaySales,
  });

  final double custody;
  final double cash;
  final int reps;
  final int openShifts;
  final double todaySales;

  factory _Totals.from(List<CustodyRepSummary> reps) {
    return _Totals(
      custody: Money.sum(
        reps.map((CustodyRepSummary r) => r.stockValueCost),
      ).toDouble(),
      cash: Money.sum(reps.map((CustodyRepSummary r) => r.cashBalance))
          .toDouble(),
      reps: reps.length,
      openShifts:
          reps.where((CustodyRepSummary r) => r.shiftOpen).length,
      todaySales:
          Money.sum(reps.map((CustodyRepSummary r) => r.todaySales))
              .toDouble(),
    );
  }
}

// ═══════════════════════════ كارت الإجمالي ═══════════════════════════

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.totals});

  final _Totals totals;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s14),
      decoration: BoxDecoration(
        color: AppColors.tealActionSurface,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: AppColors.posNetBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          IntrinsicHeight(
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _HeroStat(
                    label: 'إجمالي العهد',
                    value: AppFormatters.money(totals.custody),
                    icon: Icons.inventory_2_outlined,
                  ),
                ),
                VerticalDivider(
                  width: AppSpacing.s12,
                  color: AppColors.posNetBorder,
                ),
                Expanded(
                  child: _HeroStat(
                    label: 'النقدية مع المندوبين',
                    value: AppFormatters.money(totals.cash),
                    icon: Icons.account_balance_wallet_outlined,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: AppSpacing.s20, color: AppColors.posNetBorder),
          Row(
            children: <Widget>[
              Expanded(
                child: _Pill(
                  icon: Icons.groups_outlined,
                  label: '${totals.reps} مندوبين',
                ),
              ),
              const SizedBox(width: AppSpacing.s6),
              Expanded(
                child: _Pill(
                  icon: Icons.schedule,
                  label: '${totals.openShifts} وردية مفتوحة',
                  foreground: AppColors.chipInfoFg,
                  background: AppColors.chipInfoBg,
                ),
              ),
              const SizedBox(width: AppSpacing.s6),
              Expanded(
                child: _Pill(
                  icon: Icons.trending_up,
                  label: 'مبيعات النهارده ${AppFormatters.moneyPlain(totals.todaySales)}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(icon, size: AppFontSize.f14, color: AppColors.tealAction),
            const SizedBox(width: AppSpacing.s4),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.label,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.label,
    this.foreground,
    this.background,
  });

  final IconData icon;
  final String label;
  final Color? foreground;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final Color fg = foreground ?? AppColors.label;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s8,
        vertical: AppSpacing.s6,
      ),
      decoration: BoxDecoration(
        color: background ?? AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.r8),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: AppFontSize.f12, color: fg),
          const SizedBox(width: AppSpacing.s4),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: AppFontSize.f11,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════ صف الأزرار ═══════════════════════════

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.onTransfer,
    required this.onCollect,
    required this.onSupplyRequest,
    required this.pendingRequests,
  });

  final VoidCallback onTransfer;
  final VoidCallback onCollect;
  final VoidCallback onSupplyRequest;
  final int pendingRequests;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _BigAction(
            icon: Icons.swap_horiz,
            label: 'تحويل عهدة',
            primary: true,
            onPressed: onTransfer,
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _BigAction(
            icon: Icons.payments_outlined,
            label: 'تحصيل نقدي',
            onPressed: onCollect,
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _BigAction(
            icon: Icons.assignment_outlined,
            label: 'طلب توريد',
            badge: pendingRequests,
            onPressed: onSupplyRequest,
          ),
        ),
      ],
    );
  }
}

class _BigAction extends StatelessWidget {
  const _BigAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool primary;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final Color fg = primary ? AppColors.onAction : AppColors.ink;
    return Material(
      color: primary ? AppColors.tealAction : AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.r12),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.r12),
        onTap: onPressed,
        child: Container(
          height: AppPosBar.actionHeight,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.r12),
            border: primary
                ? null
                : Border.all(color: AppColors.cardBorder),
          ),
          child: Stack(
            children: <Widget>[
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(icon, size: AppFontSize.f18, color: fg),
                    const SizedBox(height: AppSpacing.s4),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: AppFontSize.f12,
                        fontWeight: FontWeight.w800,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
              if (badge > 0)
                PositionedDirectional(
                  top: AppSpacing.s6,
                  end: AppSpacing.s6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s5,
                      vertical: AppSpacing.s2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.pending,
                      borderRadius: BorderRadius.circular(AppRadius.r8),
                    ),
                    child: Text(
                      AppFormatters.integer(badge),
                      style: const TextStyle(
                        fontSize: AppFontSize.f10,
                        fontWeight: FontWeight.w800,
                        color: AppColors.onBrand,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════ كارت المندوب ═══════════════════════════

class _RepCard extends StatelessWidget {
  const _RepCard({required this.rep, required this.onTap});

  final CustodyRepSummary rep;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool known = rep.isProvisioned && rep.isCustody;

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.r12),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.r12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.s12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.r12),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: AppPosBar.drawerSize,
                    height: AppPosBar.drawerSize,
                    decoration: BoxDecoration(
                      color: AppColors.tealActionSurface,
                      borderRadius: BorderRadius.circular(AppRadius.r8),
                    ),
                    child: const Icon(
                      Icons.person_outline,
                      size: AppFontSize.f18,
                      color: AppColors.tealAction,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          rep.fullName,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s4),
                        Row(
                          children: <Widget>[
                            _ShiftBadge(open: rep.shiftOpen),
                            const SizedBox(width: AppSpacing.s6),
                            Flexible(
                              child: Text(
                                rep.cashLastMovement == null
                                    ? 'لسه ماتحركش'
                                    : 'آخر حركة ${_timeLabel(rep.cashLastMovement!)}',
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.meta,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_left,
                    size: AppFontSize.f18,
                    color: AppColors.meta,
                  ),
                ],
              ),
              Divider(height: AppSpacing.s16, color: AppColors.line),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _MiniStat(
                      label: 'العهدة',
                      value: known
                          ? AppFormatters.moneyPlain(rep.stockValueCost)
                          : '—',
                      color: AppColors.ink,
                    ),
                  ),
                  Expanded(
                    child: _MiniStat(
                      label: 'النقدية في يده',
                      value: known
                          ? AppFormatters.moneyPlain(rep.cashBalance)
                          : '—',
                      color: AppColors.tealAction,
                    ),
                  ),
                  Expanded(
                    child: _MiniStat(
                      label: 'مبيعات النهارده',
                      value: known
                          ? AppFormatters.moneyPlain(rep.todaySales)
                          : '—',
                      color: AppColors.tealAction,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: AppFontSize.f10_5,
            color: AppColors.meta,
          ),
        ),
        const SizedBox(height: AppSpacing.s4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _ShiftBadge extends StatelessWidget {
  const _ShiftBadge({required this.open});

  final bool open;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s6,
        vertical: AppSpacing.s2,
      ),
      decoration: BoxDecoration(
        color: open ? AppColors.chipOkBg : AppColors.lineSoft,
        borderRadius: BorderRadius.circular(AppRadius.r8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            open ? Icons.schedule : Icons.lock_outline,
            size: AppFontSize.f10,
            color: open ? AppColors.chipOkFg : AppColors.meta,
          ),
          const SizedBox(width: AppSpacing.s3),
          Text(
            open ? 'وردية مفتوحة' : 'وردية مقفولة',
            style: TextStyle(
              fontSize: AppFontSize.f10_5,
              fontWeight: FontWeight.w700,
              color: open ? AppColors.chipOkFg : AppColors.meta,
            ),
          ),
        ],
      ),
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

// ═══════════════════════════ ديسكتوب ═══════════════════════════

class _DeskSummary extends StatelessWidget {
  const _DeskSummary({required this.totals});

  final _Totals totals;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Desk.pagePadding,
        vertical: AppSpacing.s10,
      ),
      decoration: deskPanelDecoration(context),
      child: IntrinsicHeight(
        child: Row(
          children: <Widget>[
            Expanded(
              child: _DeskCell(
                label: 'إجمالي العهد',
                value: AppFormatters.money(totals.custody),
                icon: Icons.inventory_2_outlined,
                color: AppColors.tealAction,
                highlight: true,
              ),
            ),
            VerticalDivider(width: 1, color: scheme.outlineVariant),
            Expanded(
              child: _DeskCell(
                label: 'النقدية مع المندوبين',
                value: AppFormatters.money(totals.cash),
                icon: Icons.account_balance_wallet_outlined,
              ),
            ),
            VerticalDivider(width: 1, color: scheme.outlineVariant),
            Expanded(
              child: _DeskCell(
                label: 'مبيعات النهارده',
                value: AppFormatters.money(totals.todaySales),
                icon: Icons.trending_up,
              ),
            ),
            VerticalDivider(width: 1, color: scheme.outlineVariant),
            Expanded(
              child: _DeskCell(
                label: 'مندوبين',
                value: AppFormatters.integer(totals.reps),
                note: '${totals.openShifts} وردية مفتوحة',
                icon: Icons.groups_outlined,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeskCell extends StatelessWidget {
  const _DeskCell({
    required this.label,
    required this.value,
    required this.icon,
    this.color,
    this.note,
    this.highlight = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? color;
  final String? note;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: AppFontSize.f14, color: AppColors.tealAction),
              const SizedBox(width: AppSpacing.s4),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: deskText(
                    size: Desk.smallFontSize,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: deskText(
                size: highlight ? AppFontSize.f18 : AppFontSize.f16,
                weight: FontWeight.w800,
                color: color ?? scheme.onSurface,
                tabular: true,
              ),
            ),
          ),
          if ((note ?? '').isNotEmpty)
            Text(
              note!,
              style: deskText(
                size: Desk.smallFontSize,
                color: AppColors.tealAction,
              ),
            ),
        ],
      ),
    );
  }
}

class _DeskRepsTable extends StatelessWidget {
  const _DeskRepsTable({required this.reps});

  final List<CustodyRepSummary> reps;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: (reps.length * Desk.rowHeight + Desk.headerHeight + Desk.tableEdge)
          .clamp(Desk.rowHeight * 3, Desk.rowHeight * 14),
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
              // سطر واحد: صف الجدول 30px، فاسم + سطر تحته بيطفح.
              cell: (BuildContext context, CustodyRepSummary r) => Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    TextSpan(
                      text: r.fullName,
                      style: deskText(
                        size: Desk.fontSize,
                        weight: FontWeight.w700,
                      ),
                    ),
                    TextSpan(
                      text: '  ${AppFormatters.integer(r.distinctProducts)} صنف'
                          ' · ${_qty(r.totalStockQty)} قطعة',
                      style: deskText(
                        size: Desk.smallFontSize,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            DesktopDataColumn<CustodyRepSummary>(
              label: 'الحالة',
              width: Desk.colValue + AppSpacing.s32,
              cell: (BuildContext context, CustodyRepSummary r) => Align(
                alignment: AlignmentDirectional.centerStart,
                child: DeskBadge(
                  label: r.shiftOpen ? 'وردية مفتوحة' : 'وردية مقفولة',
                  foreground:
                      r.shiftOpen ? DeskColors.success : DeskColors.neutral,
                  background:
                      r.shiftOpen ? DeskColors.successBg : DeskColors.neutralBg,
                ),
              ),
            ),
            DesktopDataColumn<CustodyRepSummary>(
              label: 'العهدة (بضاعة)',
              width: Desk.colValue + AppSpacing.s32,
              align: TextAlign.end,
              sortValue: (CustodyRepSummary r) => r.stockValueCost,
              cell: (BuildContext context, CustodyRepSummary r) =>
                  DeskMoneyText(AppFormatters.moneyPlain(r.stockValueCost)),
            ),
            DesktopDataColumn<CustodyRepSummary>(
              label: 'النقدية في يده',
              width: Desk.colValue + AppSpacing.s32,
              align: TextAlign.end,
              sortValue: (CustodyRepSummary r) => r.cashBalance,
              cell: (BuildContext context, CustodyRepSummary r) => r.isProvisioned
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
              label: 'مبيعات النهارده',
              width: Desk.colValue + AppSpacing.s32,
              align: TextAlign.end,
              sortValue: (CustodyRepSummary r) => r.todaySales,
              cell: (BuildContext context, CustodyRepSummary r) =>
                  DeskMoneyText(AppFormatters.moneyPlain(r.todaySales)),
            ),
            DesktopDataColumn<CustodyRepSummary>(
              label: 'آخر حركة',
              width: Desk.colDate,
              align: TextAlign.end,
              sortValue: (CustodyRepSummary r) =>
                  r.cashLastMovement?.millisecondsSinceEpoch ?? 0,
              cell: (BuildContext context, CustodyRepSummary r) => Text(
                r.cashLastMovement == null
                    ? '—'
                    : _timeLabel(r.cashLastMovement!),
                style: deskText(
                  size: Desk.smallFontSize,
                  color: DeskColors.neutral,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MovementsPanel extends ConsumerWidget {
  const _MovementsPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AsyncValue<List<CustodyMovement>> async =
        ref.watch(custodyTodayMovementsProvider);

    final List<CustodyMovement> rows =
        async.valueOrNull ?? const <CustodyMovement>[];

    return Container(
      decoration: deskPanelDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Desk.cellPadding,
              vertical: AppSpacing.s6,
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.swap_vert,
                  size: Desk.iconSizeSmall,
                  color: AppColors.tealAction,
                ),
                const SizedBox(width: AppSpacing.s6),
                Text(
                  'حركات العهدة النهارده',
                  style: deskText(
                    size: Desk.titleFontSize,
                    weight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  '${AppFormatters.integer(rows.length)} حركة',
                  style: deskText(
                    size: Desk.smallFontSize,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          if (async.isLoading)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.s12),
              child: Center(
                child: SizedBox(
                  width: AppSpacing.s16,
                  height: AppSpacing.s16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.s12),
              child: Text(
                'مفيش حركات النهارده',
                style: deskText(
                  size: Desk.smallFontSize,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final CustodyMovement m in rows)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Desk.cellPadding,
                  vertical: AppSpacing.s5,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      flex: 3,
                      child: Text(
                        m.repName,
                        overflow: TextOverflow.ellipsis,
                        style: deskText(
                          size: Desk.smallFontSize,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: Text(
                        m.entry.sourceLabel,
                        overflow: TextOverflow.ellipsis,
                        style: deskText(
                          size: Desk.smallFontSize,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    DeskBadge(
                      label: m.entry.isIncoming ? 'وارد' : 'صادر',
                      foreground: m.entry.isIncoming
                          ? DeskColors.success
                          : DeskColors.danger,
                      background: m.entry.isIncoming
                          ? DeskColors.successBg
                          : DeskColors.dangerBg,
                    ),
                    const SizedBox(width: AppSpacing.s10),
                    SizedBox(
                      width: Desk.colValue,
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: DeskMoneyText(
                          AppFormatters.moneyPlain(m.entry.amount),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: Desk.colDate,
                      child: Text(
                        _timeLabel(m.entry.transactionDate),
                        textAlign: TextAlign.end,
                        style: deskText(
                          size: Desk.smallFontSize,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

// ═══════════════════════════ الخزنة الرئيسية ═══════════════════════════

/// خزنة الفرع الرئيسي + إيداع رصيد افتتاحي.
///
/// الموك المعتمد مافيهوش مكان للكارت ده، بس إيداع الرصيد الافتتاحي مطلوب قبل
/// أول تسليم نقدي — فمكانه تحت القايمة مش فوقها.
class _MainTreasuryCard extends ConsumerWidget {
  const _MainTreasuryCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<double> async = ref.watch(mainTreasuryBalanceProvider);
    return async.when(
      loading: () => const SizedBox(
        height: AppSpacing.s32,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (Object e, StackTrace _) => Text(translateCustodyError(e)),
      data: (double balance) {
        final bool low = balance < 100;
        final Color color =
            low ? AppColors.warningFgStrong : AppColors.tealAction;
        return Container(
          padding: const EdgeInsets.all(AppSpacing.s12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(AppRadius.r12),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.account_balance, color: color, size: AppFontSize.f24),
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
                        color: AppColors.meta,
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
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _seedDialog(context, ref),
                icon: const Icon(Icons.add, size: AppFontSize.f16),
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
                      width: AppFontSize.f16,
                      height: AppFontSize.f16,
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

// ═══════════════════════════ أدوات ═══════════════════════════

/// الوقت زي الموك: «12:10 م» / «أمس 09:15 م».
String _timeLabel(DateTime date) {
  final DateTime local = date.toLocal();
  final DateTime now = DateTime.now();
  final String clock = AppFormatters.time(local);
  final DateTime today = DateTime(now.year, now.month, now.day);
  final DateTime day = DateTime(local.year, local.month, local.day);
  final int diff = today.difference(day).inDays;
  if (diff == 0) return clock;
  if (diff == 1) return 'أمس $clock';
  return '${local.day}/${local.month} $clock';
}

String _qty(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toStringAsFixed(1);
