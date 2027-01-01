// lib/features/visits/presentation/pages/customer_assignment_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/customer_balance_chip.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../employees/domain/entities/sales_rep.dart';
import '../../../employees/presentation/providers/sales_rep_providers.dart';
import '../../../sales/domain/entities/sale_entities.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../data/repositories/visits_repository.dart';
import '../../domain/entities/visit_entities.dart';
import '../providers/visits_providers.dart';

/// توزيع العملاء على المناديب.
///
/// العميل الواحد ممكن يكون على أكتر من مندوب، والعميل اللي مالوش مندوب
/// بيفضل يظهر لكل المناديب في خطتهم (زي الأول) لحد ما يتوزّع.
class CustomerAssignmentPage extends ConsumerStatefulWidget {
  const CustomerAssignmentPage({super.key});

  @override
  ConsumerState<CustomerAssignmentPage> createState() =>
      _CustomerAssignmentPageState();
}

class _CustomerAssignmentPageState
    extends ConsumerState<CustomerAssignmentPage> {
  final TextEditingController _search = TextEditingController();
  final Set<String> _selected = <String>{};

  /// العميل اللي لوحة التفاصيل بتعرضه على الديسكتوب.
  String? _focusedId;
  String _query = '';
  String? _filterRepId;
  bool _unassignedOnly = false;

  @override
  void initState() {
    super.initState();
    // `customersProvider` مشترك وبيفضل محتفظ بالليستة، وشاشة «العملاء» هي اللي
    // بتعمله تحديث بعد الإضافة. فعميل جديد يتعمل هناك ويروح يتوزّع هنا ما كانش
    // بيظهر لحد ما التطبيق يتقفل ويتفتح. بنعيد التحميل مرة مع دخول الشاشة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(customersProvider);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Customer>> customersAsync =
        ref.watch(customersProvider);
    final AsyncValue<List<CustomerRepLink>> linksAsync =
        ref.watch(customerAssignmentsProvider);

    return AppShell(
      appBar: AppBar(title: const Text('توزيع العملاء')),
      body: customersAsync.when(
        loading: () => const AppLoader(),
        error: (Object error, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل العملاء',
          message: translateVisitsError(error, 'تعذّر تحميل العملاء'),
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.invalidate(customersProvider),
        ),
        data: (List<Customer> customers) {
          final Map<String, List<CustomerRepLink>> byCustomer =
              <String, List<CustomerRepLink>>{};
          for (final CustomerRepLink link
              in linksAsync.valueOrNull ?? const <CustomerRepLink>[]) {
            byCustomer.putIfAbsent(link.customerId, () => <CustomerRepLink>[])
                .add(link);
          }

          final List<Customer> visible =
              _visible(customers, byCustomer, _query);

          if (isDeskLayout(context)) {
            return _desktopBody(visible, byCustomer);
          }

          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.s14,
                  AppSpacing.s8,
                  AppSpacing.s14,
                  0,
                ),
                child: AppTextField(
                  controller: _search,
                  hint: 'ابحث باسم العميل أو الهاتف',
                  prefixIcon: Icons.search,
                  onChanged: (String value) => setState(() => _query = value),
                ),
              ),
              _FilterBar(
                selectedRepId: _filterRepId,
                unassignedOnly: _unassignedOnly,
                onPick: (String? repId, bool unassigned) => setState(() {
                  _filterRepId = repId;
                  _unassignedOnly = unassigned;
                }),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s14,
                  vertical: AppSpacing.s4,
                ),
                child: Row(
                  children: <Widget>[
                    Text(
                      '${_selected.length} محدد',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => setState(() {
                        if (_selected.length == visible.length) {
                          _selected.clear();
                        } else {
                          _selected
                            ..clear()
                            ..addAll(visible.map((Customer c) => c.id));
                        }
                      }),
                      child: const Text('تحديد الكل'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: visible.isEmpty
                    ? const AppEmptyView(
                        icon: Icons.people_outline,
                        title: 'لا نتائج',
                        message: 'مفيش عملاء مطابقين للفلتر ده.',
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.s14,
                          0,
                          AppSpacing.s14,
                          AppSpacing.s16,
                        ),
                        itemCount: visible.length,
                        itemBuilder: (BuildContext context, int index) {
                          final Customer customer = visible[index];
                          final List<CustomerRepLink> reps =
                              byCustomer[customer.id] ??
                                  const <CustomerRepLink>[];
                          return _CustomerAssignTile(
                            customer: customer,
                            reps: reps,
                            selected: _selected.contains(customer.id),
                            onToggle: () => setState(() {
                              if (!_selected.remove(customer.id)) {
                                _selected.add(customer.id);
                              }
                            }),
                          );
                        },
                      ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.s14,
                    AppSpacing.s8,
                    AppSpacing.s14,
                    AppSpacing.s12,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: AppButton(
                          label: 'توزيع على مندوب',
                          icon: Icons.person_add_alt,
                          expanded: true,
                          onPressed:
                              _selected.isEmpty ? null : _openAssignSheet,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      AppButton(
                        label: 'فك التوزيع',
                        variant: AppButtonVariant.outline,
                        onPressed: _selected.isEmpty ? null : _unassign,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ═══════════════════════════ ديسكتوب ═══════════════════════════

  /// توزيع العملاء على الديسكتوب: جدول العملاء + لوحة تفاصيل جنبه،
  /// بدل قايمة كروت بعرض الشاشة كلها.
  Widget _desktopBody(
    List<Customer> visible,
    Map<String, List<CustomerRepLink>> byCustomer,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String? focusedId = _focusedId != null &&
            visible.any((Customer c) => c.id == _focusedId)
        ? _focusedId
        : (visible.isEmpty ? null : visible.first.id);
    Customer? focused;
    for (final Customer c in visible) {
      if (c.id == focusedId) {
        focused = c;
        break;
      }
    }
    final List<CustomerRepLink> focusedReps = focused == null
        ? const <CustomerRepLink>[]
        : (byCustomer[focused.id] ?? const <CustomerRepLink>[]);

    return Padding(
      padding: const EdgeInsets.all(Desk.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: Desk.colValue * 2.6,
                child: DesktopSearchBox(
                  controller: _search,
                  hint: 'ابحث باسم العميل أو الهاتف',
                  onChanged: (String value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(width: Desk.gap),
              SizedBox(
                width: Desk.colValue * 3.2,
                child: _FilterBar(
                  selectedRepId: _filterRepId,
                  unassignedOnly: _unassignedOnly,
                  onPick: (String? repId, bool unassigned) => setState(() {
                    _filterRepId = repId;
                    _unassignedOnly = unassigned;
                  }),
                ),
              ),
              const Spacer(),
              Text(
                '${AppFormatters.integer(_selected.length)} محدد',
                style: deskText(
                  size: Desk.fontSize,
                  weight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: Desk.gap),
              DeskActionButton(
                label: 'تحديد الكل',
                icon: Icons.checklist,
                onPressed: () => setState(() {
                  if (_selected.length == visible.length) {
                    _selected.clear();
                  } else {
                    _selected
                      ..clear()
                      ..addAll(visible.map((Customer c) => c.id));
                  }
                }),
              ),
              const SizedBox(width: Desk.gap),
              DeskActionButton(
                label: 'فك التوزيع',
                icon: Icons.link_off,
                onPressed: _selected.isEmpty ? null : _unassign,
              ),
              const SizedBox(width: Desk.gap),
              DeskPrimaryButton(
                label: 'توزيع على مندوب',
                icon: Icons.person_add_alt,
                onPressed: _selected.isEmpty ? null : _openAssignSheet,
              ),
            ],
          ),
          const SizedBox(height: Desk.gap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(child: _customersTable(visible, byCustomer)),
                const SizedBox(width: Desk.gap),
                SizedBox(
                  width: Desk.colValue * 3.4,
                  child: _customerDetails(focused, focusedReps),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _customersTable(
    List<Customer> visible,
    Map<String, List<CustomerRepLink>> byCustomer,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    const TextStyle head = TextStyle(fontSize: AppFontSize.f11_5);

    return Container(
      decoration: deskPanelDecoration(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: Desk.headerHeight,
            padding: const EdgeInsets.symmetric(horizontal: Desk.cellPadding),
            color: scheme.surfaceContainerHighest,
            child: Row(
              children: <Widget>[
                Expanded(
                  flex: 4,
                  child: Text(
                    'العميل',
                    style: head.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'الهاتف',
                    style: head.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'المندوبين',
                    style: head.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'الرصيد',
                    textAlign: TextAlign.end,
                    style: head.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Text(
                      'مفيش عملاء مطابقين للفلتر ده.',
                      style: deskText(
                        size: Desk.fontSize,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: visible.length,
                    itemBuilder: (BuildContext context, int index) {
                      final Customer customer = visible[index];
                      final List<CustomerRepLink> reps =
                          byCustomer[customer.id] ?? const <CustomerRepLink>[];
                      final bool selected = _selected.contains(customer.id);
                      final bool focused = customer.id == _focusedId;
                      return InkWell(
                        onTap: () => setState(() => _focusedId = customer.id),
                        child: Container(
                          height: Desk.rowHeight + Desk.gap,
                          padding: const EdgeInsets.symmetric(
                            horizontal: Desk.cellPadding,
                          ),
                          decoration: BoxDecoration(
                            color: focused
                                ? scheme.primary.withValues(alpha: 0.06)
                                : null,
                            border: Border(
                              bottom: BorderSide(
                                color: scheme.outlineVariant
                                    .withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              Checkbox(
                                value: selected,
                                visualDensity: VisualDensity.compact,
                                onChanged: (_) => setState(() {
                                  if (!_selected.remove(customer.id)) {
                                    _selected.add(customer.id);
                                  }
                                }),
                              ),
                              Expanded(
                                flex: 4,
                                child: Text(
                                  customer.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: deskText(
                                    size: Desk.fontSize,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  customer.phone ?? '—',
                                  style: deskText(
                                    size: Desk.fontSize,
                                    tabular: true,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  reps.isEmpty
                                      ? 'مش موزع'
                                      : reps
                                          .map((CustomerRepLink l) =>
                                              l.salesRepName)
                                          .join(' · '),
                                  overflow: TextOverflow.ellipsis,
                                  style: deskText(
                                    size: Desk.smallFontSize,
                                    color: reps.isEmpty
                                        ? scheme.onSurfaceVariant
                                        : scheme.onSurface,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  AppFormatters.money(customer.balance),
                                  textAlign: TextAlign.end,
                                  style: deskText(
                                    size: Desk.fontSize,
                                    tabular: true,
                                    weight: FontWeight.w700,
                                    color: customer.balance > 0.005
                                        ? DeskColors.warning
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _customerDetails(Customer? customer, List<CustomerRepLink> reps) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    if (customer == null) {
      return Container(
        decoration: deskPanelDecoration(context),
        alignment: Alignment.center,
        child: Text(
          'اختار عميل من الجدول',
          style: deskText(size: Desk.fontSize, color: scheme.onSurfaceVariant),
        ),
      );
    }

    return Container(
      decoration: deskPanelDecoration(context),
      padding: const EdgeInsets.all(Desk.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            customer.name,
            style: deskText(size: Desk.titleFontSize, weight: FontWeight.w800),
          ),
          const SizedBox(height: Desk.hairGap),
          Text(
            customer.phone ?? '—',
            style: deskText(
              size: Desk.smallFontSize,
              tabular: true,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Desk.gap),
          Row(
            children: <Widget>[
              Text(
                'الرصيد',
                style: deskText(
                  size: Desk.fontSize,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              Text(
                AppFormatters.money(customer.balance),
                style: deskText(
                  size: Desk.fontSize,
                  weight: FontWeight.w800,
                  tabular: true,
                  color: customer.balance > 0.005
                      ? DeskColors.warning
                      : scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: Desk.gap),
          Divider(height: 1, color: scheme.outlineVariant),
          const SizedBox(height: Desk.gap),
          Text(
            reps.isEmpty ? 'مش موزع على مندوب' : 'موزّع على',
            style: deskText(
              size: Desk.smallFontSize,
              weight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Desk.gap),
          for (final CustomerRepLink link in reps)
            Padding(
              padding: const EdgeInsets.only(bottom: Desk.hairGap + Desk.hairGap),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.person_outline,
                    size: Desk.iconSizeSmall,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: Desk.hairGap + Desk.hairGap),
                  Expanded(
                    child: Text(
                      link.salesRepName,
                      style: deskText(size: Desk.fontSize),
                    ),
                  ),
                  if (link.visitWeekday != null)
                    DeskBadge(
                      label: 'زيارة أسبوعية',
                      foreground: scheme.primary,
                      background: scheme.primary.withValues(alpha: 0.08),
                    ),
                ],
              ),
            ),
          const Spacer(),
          DeskPrimaryButton(
            label: 'توزيع العميل على مندوب',
            icon: Icons.person_add_alt,
            onPressed: () {
              if (!_selected.contains(customer.id)) {
                setState(() => _selected.add(customer.id));
              }
              _openAssignSheet();
            },
          ),
        ],
      ),
    );
  }

  List<Customer> _visible(
    List<Customer> customers,
    Map<String, List<CustomerRepLink>> byCustomer,
    String query,
  ) {
    final String needle = query.trim().toLowerCase();
    return customers.where((Customer customer) {
      if (!customer.isActive) return false;
      final List<CustomerRepLink> reps =
          byCustomer[customer.id] ?? const <CustomerRepLink>[];
      if (_unassignedOnly && reps.isNotEmpty) return false;
      if (_filterRepId != null &&
          !reps.any((CustomerRepLink link) => link.salesRepId == _filterRepId)) {
        return false;
      }
      if (needle.isEmpty) return true;
      return customer.name.toLowerCase().contains(needle) ||
          (customer.phone ?? '').toLowerCase().contains(needle);
    }).toList();
  }

  Future<void> _openAssignSheet() async {
    final List<SalesRep> reps =
        ref.read(salesRepsProvider).valueOrNull ?? const <SalesRep>[];
    if (reps.isEmpty) {
      showAppMessage(
        context,
        'مفيش مناديب في الشركة.',
        kind: AppMessageKind.error,
      );
      return;
    }

    final _AssignChoice? choice = await showModalBottomSheet<_AssignChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext context) => _AssignSheet(
        reps: reps,
        customerCount: _selected.length,
      ),
    );
    if (choice == null || !mounted) return;

    final String? companyId = ref.read(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    if (companyId == null) return;

    final VisitsRepository repo = ref.read(visitsRepositoryProvider);
    try {
      final int added = await repo.assign(
        companyId: companyId,
        customerIds: _selected.toList(),
        salesRepIds: <String>[choice.salesRepId],
      );
      if (choice.weekday != null) {
        await repo.setWeekday(
          companyId: companyId,
          customerIds: _selected.toList(),
          salesRepId: choice.salesRepId,
          weekday: choice.weekday,
        );
      }
      if (!mounted) return;
      setState(_selected.clear);
      ref.invalidate(customerAssignmentsProvider);
      ref.invalidate(visitsPlanProvider);
      ref.invalidate(visitsWeekProvider);
      ref.invalidate(visitsWeekPlanProvider);
      ref.invalidate(visitsFollowupsProvider);
      showAppMessage(
        context,
        added > 0
            ? 'اتوزّع $added عميل على ${choice.salesRepName}'
            : 'العملاء دول متوزّعين على ${choice.salesRepName} بالفعل',
      );
    } on VisitsException catch (error) {
      if (!mounted) return;
      showAppMessage(context, error.message, kind: AppMessageKind.error);
    }
  }

  Future<void> _unassign() async {
    final String? companyId = ref.read(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    if (companyId == null) return;

    try {
      final int removed = await ref.read(visitsRepositoryProvider).unassign(
            companyId: companyId,
            customerIds: _selected.toList(),
          );
      if (!mounted) return;
      setState(_selected.clear);
      ref.invalidate(customerAssignmentsProvider);
      ref.invalidate(visitsPlanProvider);
      ref.invalidate(visitsWeekProvider);
      ref.invalidate(visitsWeekPlanProvider);
      ref.invalidate(visitsFollowupsProvider);
      showAppMessage(context, 'اتفك التوزيع عن $removed عميل');
    } on VisitsException catch (error) {
      if (!mounted) return;
      showAppMessage(context, error.message, kind: AppMessageKind.error);
    }
  }
}

class _FilterBar extends ConsumerWidget {
  const _FilterBar({
    required this.selectedRepId,
    required this.unassignedOnly,
    required this.onPick,
  });

  final String? selectedRepId;
  final bool unassignedOnly;
  final void Function(String? repId, bool unassigned) onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<SalesRep> reps =
        ref.watch(salesRepsProvider).valueOrNull ?? const <SalesRep>[];

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14),
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.s6),
            child: ChoiceChip(
              label: const Text('بدون مندوب'),
              selected: unassignedOnly,
              showCheckmark: false,
              onSelected: (bool _) => onPick(null, !unassignedOnly),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.s6),
            child: ChoiceChip(
              label: const Text('الكل'),
              selected: !unassignedOnly && selectedRepId == null,
              showCheckmark: false,
              onSelected: (bool _) => onPick(null, false),
            ),
          ),
          for (final SalesRep rep in reps)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.s6),
              child: ChoiceChip(
                label: Text(rep.fullName),
                selected: !unassignedOnly && selectedRepId == rep.id,
                showCheckmark: false,
                onSelected: (bool _) => onPick(rep.id, false),
              ),
            ),
        ],
      ),
    );
  }
}

class _CustomerAssignTile extends StatelessWidget {
  const _CustomerAssignTile({
    required this.customer,
    required this.reps,
    required this.selected,
    required this.onToggle,
  });

  final Customer customer;
  final List<CustomerRepLink> reps;
  final bool selected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.s8),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s12,
          vertical: AppSpacing.s10,
        ),
        decoration: BoxDecoration(
          border: Border.all(
            color: selected ? AppColors.tealAction : scheme.outlineVariant,
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: <Widget>[
            // مكان الاختيار ظاهر على كل صف بنفس المكان ونفس المقاس:
            // دايرة فاضية لما الصف مش محدد، ودايرة مليانة بعلامة صح لما محدد.
            // الصف من غير أي علامة كان مش بيقول إنه قابل للاختيار أصلًا.
            SizedBox(
              width: AppSpacing.s20,
              height: AppSpacing.s20,
              child: Icon(
                selected ? Icons.check_circle : Icons.radio_button_unchecked,
                size: AppSpacing.s20,
                color: selected ? AppColors.tealAction : scheme.outline,
              ),
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    customer.name,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Row(
                    children: <Widget>[
                      CustomerBalanceChip(
                        balance: customer.balance,
                        dense: true,
                      ),
                      const SizedBox(width: AppSpacing.s6),
                      if (reps.isEmpty)
                        Text(
                          'بدون مندوب',
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: AppColors.orange),
                        )
                      else
                        Flexible(
                          child: Text(
                            reps
                                .map((CustomerRepLink link) =>
                                    '${link.salesRepName}'
                                    '${link.visitWeekday == null ? '' : ' · ${visitWeekdayLabel(link.visitWeekday)}'}')
                                .join(' ، '),
                            style: theme.textTheme.labelSmall
                                ?.copyWith(color: AppColors.label),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AssignChoice {
  const _AssignChoice({
    required this.salesRepId,
    required this.salesRepName,
    this.weekday,
  });

  final String salesRepId;
  final String salesRepName;
  final int? weekday;
}

class _AssignSheet extends StatefulWidget {
  const _AssignSheet({required this.reps, required this.customerCount});

  final List<SalesRep> reps;
  final int customerCount;

  @override
  State<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends State<_AssignSheet> {
  String? _repId;
  int? _weekday;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    SalesRep? picked;
    for (final SalesRep rep in widget.reps) {
      if (rep.id == _repId) picked = rep;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s12,
        AppSpacing.s16,
        AppSpacing.s16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s12),
          Text(
            'تعيين ${widget.customerCount} من العملاء إلى',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.s8),
          // اختيار المندوب: صفوف بسيطة بدل RadioListTile (اللي بقى deprecated
          // في نسخة Flutter الحالية — نفس سبب تحويل شاشة إعدادات الطباعة).
          for (final SalesRep rep in widget.reps)
            InkWell(
              onTap: () => setState(() => _repId = rep.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
                child: Row(
                  children: <Widget>[
                    Icon(
                      _repId == rep.id
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: _repId == rep.id
                          ? AppColors.tealAction
                          : theme.colorScheme.outline,
                    ),
                    const SizedBox(width: AppSpacing.s10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            rep.fullName,
                            style: theme.textTheme.bodyLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            rep.branchName,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.s8),
          Text(
            'يوم الزيارة (اختياري)',
            style: theme.textTheme.labelMedium,
          ),
          const SizedBox(height: AppSpacing.s6),
          Wrap(
            spacing: AppSpacing.s6,
            runSpacing: AppSpacing.s6,
            children: <Widget>[
              ChoiceChip(
                label: const Text('تلقائي'),
                selected: _weekday == null,
                showCheckmark: false,
                onSelected: (bool _) => setState(() => _weekday = null),
              ),
              for (int index = 0; index < kVisitWeekdayLabels.length; index++)
                ChoiceChip(
                  label: Text(kVisitWeekdayLabels[index]),
                  selected: _weekday == index,
                  showCheckmark: false,
                  onSelected: (bool _) => setState(() => _weekday = index),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s14),
          AppButton(
            label: 'تعيين',
            expanded: true,
            onPressed: picked == null
                ? null
                : () => Navigator.of(context).pop(
                      _AssignChoice(
                        salesRepId: picked!.id,
                        salesRepName: picked.fullName,
                        weekday: _weekday,
                      ),
                    ),
          ),
        ],
      ),
    );
  }
}
