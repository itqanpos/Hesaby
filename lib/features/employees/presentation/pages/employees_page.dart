// lib/features/employees/presentation/pages/employees_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../custody/presentation/pages/custody_page.dart';
import '../../domain/entities/employee.dart';
import '../../domain/entities/sales_rep.dart';
import '../../domain/repositories/employee_repository.dart';
import '../../domain/repositories/sales_rep_repository.dart';
import '../providers/employee_providers.dart';
import '../providers/sales_rep_providers.dart';
import '../widgets/rep_targets_tab.dart';
import '../widgets/employee_card_widgets.dart';
import '../widgets/employee_form_sheet.dart';
import '../widgets/employee_login_dialog.dart';
import '../widgets/employee_support.dart';
import '../widgets/sales_rep_card.dart';
import '../widgets/sales_rep_form_sheet.dart';
import '../../../targets/presentation/widgets/rep_target_sheet.dart';
import '../../../../shared/widgets/app_feedback.dart';

class EmployeesPage extends ConsumerStatefulWidget {
  const EmployeesPage({super.key});

  @override
  ConsumerState<EmployeesPage> createState() => _EmployeesPageState();
}

class _EmployeesPageState extends ConsumerState<EmployeesPage>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _repSearchController = TextEditingController();
  late final TabController _tabController;

  /// مؤشر تاب «الحضور» — مش شاشة جوه التاب، بيفتح راوته.
  static const int _attendanceTabIndex = 4;

  /// آخر تاب محتوى اتفتح، عشان نرجّع له بعد ما الحضور يتفتح.
  int _lastContentTab = 0;
  String _query = '';
  String _repQuery = '';

  // حالة الديسكتوب: الصف المختار في كل جدول وحقول البحث اللي F2 بيروح لها.
  String? _selectedEmployeeId;
  String? _selectedRepId;
  final FocusNode _searchFocus = FocusNode();
  final FocusNode _repSearchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    _repSearchController.dispose();
    _searchFocus.dispose();
    _repSearchFocus.dispose();
    _tabController.dispose();
    super.dispose();
  }

  // ═══════════════════ فلاتر ═══════════════════

  List<Employee> _filter(List<Employee> all) {
    final String q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all.where((Employee e) {
      return e.fullName.toLowerCase().contains(q) ||
          (e.position ?? '').toLowerCase().contains(q) ||
          (e.phone ?? '').contains(q) ||
          (e.nationalId ?? '').contains(q) ||
          (e.loginCode ?? '').toLowerCase().contains(q);
    }).toList(growable: false);
  }

  List<SalesRep> _filterReps(List<SalesRep> all) {
    final String q = _repQuery.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all.where((SalesRep r) {
      return r.fullName.toLowerCase().contains(q) ||
          r.branchName.toLowerCase().contains(q) ||
          (r.phone ?? '').contains(q) ||
          (r.employeeCode ?? '').toLowerCase().contains(q);
    }).toList(growable: false);
  }

  // ═══════════════════ الموظفون ═══════════════════

  Future<void> _openForm({Employee? existing}) async {
    final bool? saved = await showEmployeeFormSheet(
      context: context,
      existing: existing,
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(existing == null
                ? 'تم إضافة الموظف'
                : 'تم تحديث بيانات الموظف'),
          ),
        );
    }
  }

  Future<void> _createLogin(Employee employee) async {
    final bool? saved = await showCreateLoginDialog(
      context: context,
      employee: employee,
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تم إنشاء حساب الدخول.')),
        );
    }
  }

  Future<void> _confirmDelete(Employee employee) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('حذف الموظف'),
        content: Text(
          'هل تريد حذف "${employee.fullName}"؟\n'
          'لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: <Widget>[
          AppButton(
            label: 'إلغاء',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          AppButton(
            label: 'حذف',
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(employeesProvider.notifier).delete(employee.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف الموظف')),
      );
    } on EmployeeException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(employeeFailureMessage(e.type))),
      );
    }
  }

  Future<void> _toggleActive(Employee employee) async {
    try {
      await ref.read(employeesProvider.notifier).updateEmployee(
            employeeId: employee.id,
            isActive: !employee.isActive,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            employee.isActive ? 'تم تعطيل الموظف' : 'تم تفعيل الموظف',
          ),
        ),
      );
    } on EmployeeException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(employeeFailureMessage(e.type))),
      );
    }
  }

  // ═══════════════════ المندوبون ═══════════════════

  Future<void> _openRepTarget(SalesRep rep) async {
    final bool? saved = await RepTargetSheet.show(
      context,
      companyId: rep.companyId,
      salesRepId: rep.id,
      repName: rep.fullName,
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ الهدف والعمولة.')),
      );
    }
  }

  Future<void> _openRepForm({SalesRep? existing}) async {
    if (!ref.read(repCandidatesProvider).hasValue) {
      try {
        await ref.read(repCandidatesProvider.future);
      } on Object {
        if (!mounted) return;
        showAppError(context, 'تعذّر تحميل قائمة المرشحين');
        return;
      }
    }
    if (!mounted) return;
    final candidates =
        ref.read(repCandidatesProvider).valueOrNull ?? const [];
    final bool? saved = await showSalesRepFormSheet(
      context: context,
      candidates: candidates,
      existing: existing,
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(existing == null
                ? 'تم إضافة المندوب'
                : 'تم تحديث بيانات المندوب'),
          ),
        );
    }
  }

  Future<void> _toggleRepActive(SalesRep rep) async {
    try {
      await ref.read(salesRepsProvider.notifier).toggleActive(rep);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            rep.isActive ? 'تم تعطيل المندوب' : 'تم تفعيل المندوب',
          ),
        ),
      );
    } on SalesRepException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(salesRepFailureMessage(e.type))),
      );
    }
  }

  // ═══════════════════ build ═══════════════════

  @override
  Widget build(BuildContext context) {
    final int tabIndex = _tabController.index;
    if (tabIndex < _attendanceTabIndex) _lastContentTab = tabIndex;
    final bool desktop = isDeskLayout(context);
    final bool showFab = !desktop && (tabIndex == 0 || tabIndex == 1);

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor: desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: const Text('الفريق'),
        bottom: desktop ? null : TabBar(
          controller: _tabController,
          tabs: const <Widget>[
            Tab(text: 'الموظفون', icon: Icon(Icons.badge_outlined, size: 18)),
            Tab(text: 'المندوبون', icon: Icon(Icons.store_outlined, size: 18)),
            Tab(
              text: 'العهدة',
              icon: Icon(Icons.inventory_2_outlined, size: 18),
            ),
            Tab(
              text: 'الأهداف والعمولات',
              icon: Icon(Icons.flag_outlined, size: 18),
            ),
            // «سجل الحضور» تاب بيفتح شاشته بدل ما يعرضها جوه التاب:
            // `AttendancePage` ليها `AppShell` وقايمة خاصة بيها، فلو اتحطت
            // جوه `TabBarView` هيبقى فيه هيدرين وقايمتين.
            const Tab(
              text: 'الحضور',
              icon: Icon(Icons.calendar_month_outlined, size: 18),
            ),
          ],
          onTap: (int index) {
            if (index != _attendanceTabIndex) return;
            // رجّع التاب للاختيار اللي قبله وافتح شاشة الحضور كراوت.
            _tabController.index = _lastContentTab;
            context.goNamed(AppRouter.attendanceName);
          },
        ),
      ),
      pageActions: <PageAction>[
        // «موظف جديد» نزل من الـFAB جوه ⋮ — مكان واحد لكل إجراءات الصفحة،
        // زي المنتجات والموردين والعملاء والمشتريات.
        if (showFab)
          PageAction(
            icon: tabIndex == 0
                ? Icons.person_add_alt
                : Icons.storefront_outlined,
            label: tabIndex == 0 ? 'موظف جديد' : 'مندوب جديد',
            onSelected: () {
              if (tabIndex == 0) {
                _openForm();
              } else {
                _openRepForm();
              }
            },
          ),
        PageAction(
          icon: Icons.admin_panel_settings_outlined,
          label: 'الصلاحيات والأدوار',
          onSelected: () => context.goNamed(AppRouter.membersName),
        ),
        PageAction(
          icon: Icons.calendar_month_outlined,
          label: 'سجل الحضور',
          onSelected: () => context.goNamed(AppRouter.attendanceName),
        ),
      ],
      body: desktop ? _buildDesktopBody(context, tabIndex) : TabBarView(
        controller: _tabController,
        children: <Widget>[
          PullToRefresh(
            onRefresh: () async {
              await ref.read(employeesProvider.notifier).refresh();
            },
            child: _buildEmployeesTabContent(),
          ),
          PullToRefresh(
            onRefresh: () async {
              await ref.read(salesRepsProvider.notifier).refresh();
              ref.invalidate(repCandidatesProvider);
            },
            child: _buildSalesRepsTabContent(),
          ),
          const CustodyPage(),
          const RepTargetsTab(),
          // التاب الخامس بيفتح راوت، فمحتاج child فاضي يعدّي.
          const SizedBox.shrink(),
        ],
      ),
    );
  }

  // ═══════════════════ الديسكتوب ═══════════════════

  Widget _buildDesktopBody(BuildContext context, int tabIndex) {
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final AsyncValue<List<Employee>> employeesAsync = ref.watch(employeesProvider);
    final AsyncValue<List<SalesRep>> repsAsync = ref.watch(salesRepsProvider);

    final List<Employee> employees =
        _filter(employeesAsync.valueOrNull ?? const <Employee>[]);
    final List<SalesRep> reps =
        _filterReps(repsAsync.valueOrNull ?? const <SalesRep>[]);

    final int activeEmployees = employees.where((Employee e) => e.isActive).length;
    final int activeReps = reps.where((SalesRep r) => r.isActive).length;
    final double payroll = employees.fold<double>(
      0,
      (double sum, Employee e) => sum + (e.isActive ? e.baseSalary : 0),
    );

    final bool isPeopleTab = tabIndex <= 1;

    Future<void> refreshCurrent() async {
      if (tabIndex == 0) {
        await ref.read(employeesProvider.notifier).refresh();
      } else if (tabIndex == 1) {
        await ref.read(salesRepsProvider.notifier).refresh();
        ref.invalidate(repCandidatesProvider);
      }
    }

    return DeskShortcuts(
      onSearch: () => (tabIndex == 1 ? _repSearchFocus : _searchFocus).requestFocus(),
      onFilter: () {
        _tabController.index = (tabIndex + 1) % 4;
        setState(() {});
      },
      onRefresh: refreshCurrent,
      onEscape: () => setState(() {
        _selectedEmployeeId = null;
        _selectedRepId = null;
      }),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Desk.pagePadding,
          Desk.gap,
          Desk.pagePadding,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DeskPageBar(
              title: 'الفريق',
              subtitle: 'الموظفون والمناديب والعهد والأهداف',
              chips: <Widget>[
                DeskTopChip(
                  icon: Icons.storefront_outlined,
                  label: 'الفرع',
                  value: ctx.currentBranch?.name ?? 'كل الفروع',
                ),
                DeskTopChip(
                  icon: Icons.badge_outlined,
                  label: 'موظفون',
                  value: DeskFormat.count(employees.length),
                ),
                DeskTopChip(
                  icon: Icons.storefront_outlined,
                  label: 'مناديب',
                  value: DeskFormat.count(reps.length),
                ),
              ],
              actions: <Widget>[
                DeskIconAction(
                  icon: Icons.admin_panel_settings_outlined,
                  tooltip: 'الصلاحيات والأدوار',
                  label: 'الصلاحيات',
                  onPressed: () => context.goNamed(AppRouter.membersName),
                ),
                DeskIconAction(
                  icon: Icons.calendar_month_outlined,
                  tooltip: 'سجل الحضور',
                  label: 'الحضور',
                  onPressed: () {
                    context.goNamed(AppRouter.attendanceName);
                  },
                ),
                if (tabIndex == 0)
                  DeskPrimaryButton(
                    label: 'موظف جديد',
                    icon: Icons.person_add_alt,
                    onPressed: () => _openForm(),
                  ),
                if (tabIndex == 1)
                  DeskPrimaryButton(
                    label: 'مندوب جديد',
                    icon: Icons.storefront_outlined,
                    onPressed: () => _openRepForm(),
                  ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            if (isPeopleTab) ...<Widget>[
              DesktopKpiStrip(
                items: tabIndex == 0
                    ? <DeskKpi>[
                        DeskKpi(
                          'كل الموظفين',
                          DeskFormat.count(employees.length),
                          icon: Icons.badge_outlined,
                        ),
                        DeskKpi(
                          'نشط',
                          DeskFormat.count(activeEmployees),
                          color: DeskColors.success,
                          icon: Icons.check_circle_outline,
                        ),
                        DeskKpi(
                          'معطّل',
                          DeskFormat.count(employees.length - activeEmployees),
                          color: DeskColors.neutral,
                          icon: Icons.block,
                        ),
                        DeskKpi(
                          'إجمالي المرتبات',
                          DeskFormat.amount(payroll),
                          icon: Icons.payments_outlined,
                        ),
                      ]
                    : <DeskKpi>[
                        DeskKpi(
                          'كل المناديب',
                          DeskFormat.count(reps.length),
                          icon: Icons.storefront_outlined,
                        ),
                        DeskKpi(
                          'نشط',
                          DeskFormat.count(activeReps),
                          color: DeskColors.success,
                          icon: Icons.check_circle_outline,
                        ),
                        DeskKpi(
                          'معطّل',
                          DeskFormat.count(reps.length - activeReps),
                          color: DeskColors.neutral,
                          icon: Icons.block,
                        ),
                      ],
              ),
              const SizedBox(height: Desk.gap),
            ],
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(
                    width: 168,
                    child: _TeamRail(
                      index: tabIndex,
                      onSelect: (int index) {
                        _tabController.index = index;
                        setState(() {});
                      },
                    ),
                  ),
                  const SizedBox(width: Desk.gap),
                  Expanded(
                    child: switch (tabIndex) {
                      0 => _employeesDesktop(context, employees, employeesAsync),
                      1 => _repsDesktop(context, reps, repsAsync),
                      2 => const CustodyPage(),
                      _ => const RepTargetsTab(),
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: Desk.gap),
            const DeskKeyBar(
              hints: <(String, String)>[
                ('F2', 'بحث'),
                ('F3', 'القسم التالي'),
                ('F5', 'تحديث'),
                ('↑↓', 'تنقّل'),
                ('Esc', 'إلغاء الاختيار'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _employeesDesktop(
    BuildContext context,
    List<Employee> employees,
    AsyncValue<List<Employee>> async,
  ) {
    if (async.hasError && !async.hasValue) {
      return DeskErrorState(
        icon: Icons.cloud_off_outlined,
        title: 'تعذّر تحميل الموظفين',
        message: '${async.error}',
        danger: true,
        action: DeskActionButton(
          label: 'إعادة المحاولة',
          icon: Icons.refresh,
          onPressed: () => ref.invalidate(employeesProvider),
        ),
      );
    }
    if (async.isLoading && !async.hasValue) {
      return const DeskLoading();
    }

    Employee? selected;
    for (final Employee employee in employees) {
      if (employee.id == _selectedEmployeeId) {
        selected = employee;
        break;
      }
    }
    selected ??= employees.isEmpty ? null : employees.first;

    return Container(
      decoration: deskPanelDecoration(context),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: DesktopDataTable<Employee>(
              rows: employees,
              columns: _employeeColumns,
              rowKey: (Employee e) => e.id,
              selectedKey: selected?.id,
              onSelect: (String key) =>
                  setState(() => _selectedEmployeeId = key),
              onEscape: () => setState(() => _selectedEmployeeId = null),
              empty: const DeskErrorState(
                icon: Icons.badge_outlined,
                title: 'لا يوجد موظفون',
                message: 'مفيش موظف مطابق للبحث.',
              ),
            ),
          ),
          if (selected == null)
            const DeskSidePanel(
              title: 'بيانات الموظف',
              empty: DeskErrorState(
                icon: Icons.touch_app_outlined,
                title: 'اختر موظفاً',
                message: 'اختار صف من الجدول تشوف بياناته ومرتبه.',
              ),
            )
          else
            DeskSidePanel(
              title: selected.fullName,
              subtitle: selected.position ?? 'بدون وظيفة محددة',
              badges: <Widget>[
                DeskBadge(
                  label: selected.isActive ? 'نشط' : 'معطّل',
                  foreground:
                      selected.isActive ? DeskColors.success : DeskColors.neutral,
                  background:
                      selected.isActive ? DeskColors.successBg : DeskColors.neutralBg,
                ),
                if (selected.loginCode != null)
                  DeskBadge(
                    label: selected.loginCode!,
                    foreground: DeskColors.neutral,
                    background: DeskColors.neutralBg,
                    dot: false,
                  ),
              ],
              actions: <Widget>[
                DeskIconAction(
                  icon: Icons.edit_outlined,
                  tooltip: 'تعديل',
                  onPressed: () => _openForm(existing: selected),
                ),
                DeskIconAction(
                  icon: Icons.login,
                  tooltip: 'إنشاء حساب دخول',
                  onPressed: selected.companyMemberId == null
                      ? () => _createLogin(selected!)
                      : null,
                ),
                DeskIconAction(
                  icon: selected.isActive ? Icons.block : Icons.check_circle_outline,
                  tooltip: selected.isActive ? 'تعطيل' : 'تفعيل',
                  onPressed: () => _toggleActive(selected!),
                ),
                DeskIconAction(
                  icon: Icons.delete_outline,
                  tooltip: 'حذف',
                  onPressed: () => _confirmDelete(selected!),
                ),
              ],
              children: <Widget>[
                DeskDetailRow(
                  label: 'المرتب الأساسي',
                  value: DeskFormat.money(selected.baseSalary),
                  strong: true,
                  divider: true,
                ),
                DeskDetailRow(label: 'التليفون', value: selected.phone ?? '—'),
                DeskDetailRow(label: 'البريد', value: selected.email ?? '—'),
                DeskDetailRow(
                  label: 'الرقم القومي',
                  value: selected.nationalId ?? '—',
                ),
                DeskDetailRow(
                  label: 'تاريخ التعيين',
                  value: selected.hireDate == null
                      ? '—'
                      : AppFormatters.date(selected.hireDate!),
                ),
                DeskDetailRow(
                  label: 'كود الدخول',
                  value: selected.loginCode ?? '—',
                ),
                if (selected.notes != null && selected.notes!.isNotEmpty)
                  DeskDetailRow(label: 'ملاحظات', value: selected.notes!),
              ],
            ),
        ],
      ),
    );
  }

  List<DesktopDataColumn<Employee>> get _employeeColumns =>
      <DesktopDataColumn<Employee>>[
        DesktopDataColumn<Employee>(
          label: 'الموظف',
          flex: 31,
          sortValue: (Employee e) => e.fullName,
          cell: (BuildContext context, Employee e) => Row(
            children: <Widget>[
              Icon(
                Icons.badge_outlined,
                size: 15,
                color: e.isActive
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  e.fullName,
                  overflow: TextOverflow.ellipsis,
                  style: deskText(
                    size: Desk.fontSize,
                    weight: FontWeight.w700,
                    color: e.isActive ? null : DeskColors.neutral,
                  ),
                ),
              ),
            ],
          ),
        ),
        DesktopDataColumn<Employee>(
          label: 'الوظيفة',
          flex: 17,
          sortValue: (Employee e) => e.position ?? '',
          cell: (BuildContext context, Employee e) => Text(
            e.position ?? '—',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: deskText(
              size: Desk.smallFontSize,
              color: DeskColors.neutral,
            ),
          ),
        ),
        DesktopDataColumn<Employee>(
          label: 'التليفون',
          width: 118,
          cell: (BuildContext context, Employee e) => Text(
            e.phone ?? '—',
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
          ),
        ),
        DesktopDataColumn<Employee>(
          label: 'المرتب',
          width: 92,
          align: TextAlign.end,
          sortValue: (Employee e) => e.baseSalary,
          cell: (BuildContext context, Employee e) => Text(
            DeskFormat.amount(e.baseSalary),
            style: deskText(size: Desk.fontSize, tabular: true),
          ),
        ),
        DesktopDataColumn<Employee>(
          label: 'الحالة',
          width: 74,
          align: TextAlign.center,
          sortValue: (Employee e) => e.isActive ? 1 : 0,
          cell: (BuildContext context, Employee e) => DeskBadge(
            label: e.isActive ? 'نشط' : 'معطّل',
            foreground: e.isActive ? DeskColors.success : DeskColors.neutral,
            background: e.isActive ? DeskColors.successBg : DeskColors.neutralBg,
          ),
        ),
      ];

  Widget _repsDesktop(
    BuildContext context,
    List<SalesRep> reps,
    AsyncValue<List<SalesRep>> async,
  ) {
    if (async.hasError && !async.hasValue) {
      return DeskErrorState(
        icon: Icons.cloud_off_outlined,
        title: 'تعذّر تحميل المناديب',
        message: '${async.error}',
        danger: true,
        action: DeskActionButton(
          label: 'إعادة المحاولة',
          icon: Icons.refresh,
          onPressed: () => ref.invalidate(salesRepsProvider),
        ),
      );
    }
    if (async.isLoading && !async.hasValue) {
      return const DeskLoading();
    }

    SalesRep? selected;
    for (final SalesRep rep in reps) {
      if (rep.id == _selectedRepId) {
        selected = rep;
        break;
      }
    }
    selected ??= reps.isEmpty ? null : reps.first;

    return Container(
      decoration: deskPanelDecoration(context),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: DesktopDataTable<SalesRep>(
              rows: reps,
              columns: _repColumns,
              rowKey: (SalesRep r) => r.id,
              selectedKey: selected?.id,
              onSelect: (String key) => setState(() => _selectedRepId = key),
              onEscape: () => setState(() => _selectedRepId = null),
              empty: const DeskErrorState(
                icon: Icons.storefront_outlined,
                title: 'لا يوجد مناديب',
                message: 'مفيش مندوب مطابق للبحث.',
              ),
            ),
          ),
          if (selected == null)
            const DeskSidePanel(
              title: 'بيانات المندوب',
              empty: DeskErrorState(
                icon: Icons.touch_app_outlined,
                title: 'اختر مندوباً',
                message: 'اختار صف من الجدول تشوف بياناته.',
              ),
            )
          else
            DeskSidePanel(
              title: selected.fullName,
              subtitle: selected.branchName,
              badges: <Widget>[
                DeskBadge(
                  label: selected.isActive ? 'نشط' : 'معطّل',
                  foreground:
                      selected.isActive ? DeskColors.success : DeskColors.neutral,
                  background:
                      selected.isActive ? DeskColors.successBg : DeskColors.neutralBg,
                ),
                DeskBadge(
                  label: selected.repType == 'custody' ? 'بعهدة' : 'بدون عهدة',
                  foreground: DeskColors.invoice,
                  background: DeskColors.invoiceBg,
                  dot: false,
                ),
              ],
              actions: <Widget>[
                DeskIconAction(
                  icon: Icons.edit_outlined,
                  tooltip: 'تعديل',
                  onPressed: () => _openRepForm(existing: selected),
                ),
                DeskIconAction(
                  icon: selected.isActive ? Icons.block : Icons.check_circle_outline,
                  tooltip: selected.isActive ? 'تعطيل' : 'تفعيل',
                  onPressed: () => _toggleRepActive(selected!),
                ),
              ],
              children: <Widget>[
                DeskDetailRow(
                  label: 'الفرع',
                  value: selected.branchName,
                  strong: true,
                  divider: true,
                ),
                DeskDetailRow(label: 'التليفون', value: selected.phone ?? '—'),
                DeskDetailRow(label: 'البريد', value: selected.email ?? '—'),
                DeskDetailRow(label: 'المنطقة', value: selected.region ?? '—'),
                DeskDetailRow(
                  label: 'الكود',
                  value: selected.employeeCode ?? '—',
                ),
              ],
            ),
        ],
      ),
    );
  }

  List<DesktopDataColumn<SalesRep>> get _repColumns =>
      <DesktopDataColumn<SalesRep>>[
        DesktopDataColumn<SalesRep>(
          label: 'المندوب',
          flex: 26,
          sortValue: (SalesRep r) => r.fullName,
          cell: (BuildContext context, SalesRep r) => Row(
            children: <Widget>[
              Icon(
                Icons.storefront_outlined,
                size: 15,
                color: r.isActive
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  r.fullName,
                  overflow: TextOverflow.ellipsis,
                  style: deskText(
                    size: Desk.fontSize,
                    weight: FontWeight.w700,
                    color: r.isActive ? null : DeskColors.neutral,
                  ),
                ),
              ),
            ],
          ),
        ),
        DesktopDataColumn<SalesRep>(
          label: 'الفرع',
          flex: 20,
          sortValue: (SalesRep r) => r.branchName,
          cell: (BuildContext context, SalesRep r) => Text(
            r.branchName,
            overflow: TextOverflow.ellipsis,
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
          ),
        ),
        DesktopDataColumn<SalesRep>(
          label: 'النوع',
          width: 92,
          sortValue: (SalesRep r) => r.repType,
          cell: (BuildContext context, SalesRep r) => Text(
            r.repType == 'custody' ? 'بعهدة' : 'بدون عهدة',
            style: deskText(size: Desk.fontSize, color: DeskColors.invoice),
          ),
        ),
        DesktopDataColumn<SalesRep>(
          label: 'التليفون',
          width: 118,
          cell: (BuildContext context, SalesRep r) => Text(
            r.phone ?? '—',
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
          ),
        ),
        DesktopDataColumn<SalesRep>(
          label: 'الحالة',
          width: 74,
          align: TextAlign.center,
          sortValue: (SalesRep r) => r.isActive ? 1 : 0,
          cell: (BuildContext context, SalesRep r) => DeskBadge(
            label: r.isActive ? 'نشط' : 'معطّل',
            foreground: r.isActive ? DeskColors.success : DeskColors.neutral,
            background: r.isActive ? DeskColors.successBg : DeskColors.neutralBg,
          ),
        ),
      ];

  // ── محتوى تبويب الموظفين ──
  Widget _buildEmployeesTabContent() {
    final AsyncValue<List<Employee>> async = ref.watch(employeesProvider);
    return async.when(
      loading: () => const AppLoader(),
      error: (Object e, StackTrace _) => AppErrorView(
        title: 'تعذّر تحميل الموظفين',
        message: e is EmployeeException
            ? employeeFailureMessage(e.type)
            : 'حدث خطأ غير متوقع.',
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.read(employeesProvider.notifier).refresh(),
      ),
      data: (List<Employee> all) {
        final List<Employee> filtered = _filter(all);
        final int total = all.length;
        final int active = all.where((Employee e) => e.isActive).length;
        final int withAccount =
            all.where((Employee e) => e.hasAccount).length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 12),
              child: _KpiRow(
                total: total,
                active: active,
                withAccount: withAccount,
                employees: all,
              ),
            ),
            AppSearchField(
              controller: _searchController,
              hint: 'ابحث بالاسم أو المسمى أو الهاتف أو الكود',
              onChanged: (String v) => setState(() => _query = v),
              onClear: () {
                _searchController.clear();
                setState(() => _query = '');
              },
              filter: Consumer(
                builder: (BuildContext context, WidgetRef ref, _) {
                  final bool includeInactive =
                      ref.watch(employeesIncludeInactiveProvider);
                  return AppFilterButton(
                    count: includeInactive ? 1 : 0,
                    tooltip: includeInactive
                        ? 'إخفاء غير النشطين'
                        : 'إظهار غير النشطين',
                    onPressed: () => ref
                        .read(employeesIncludeInactiveProvider.notifier)
                        .toggle(),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: filtered.isEmpty
                  ? AppEmptyView(
                      icon: all.isEmpty
                          ? Icons.badge_outlined
                          : Icons.search_off_outlined,
                      title: all.isEmpty ? 'لا يوجد موظفون' : 'لا نتائج',
                      message: all.isEmpty
                          ? 'ابدأ بإضافة أول موظف لشركتك.'
                          : 'لم يُطابق أي موظف البحث.',
                      action: all.isEmpty
                          ? AppButton(
                              label: 'إضافة موظف',
                              icon: Icons.person_add_alt,
                              onPressed: () => _openForm(),
                            )
                          : null,
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 90),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: 8),
                      itemBuilder: (BuildContext _, int i) {
                        final Employee e = filtered[i];
                        return EmployeeListCard(
                          employee: e,
                          onEdit: () => _openForm(existing: e),
                          onDelete: () => _confirmDelete(e),
                          onToggleActive: () => _toggleActive(e),
                          onCreateLogin: () => _createLogin(e),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  // ── محتوى تبويب المندوبين ──
  Widget _buildSalesRepsTabContent() {
    final AsyncValue<List<SalesRep>> async = ref.watch(salesRepsProvider);
    return async.when(
      loading: () => const AppLoader(),
      error: (Object e, StackTrace _) => AppErrorView(
        title: 'تعذّر تحميل المندوبين',
        message: e is SalesRepException
            ? salesRepFailureMessage(e.type)
            : 'حدث خطأ غير متوقع.',
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.read(salesRepsProvider.notifier).refresh(),
      ),
      data: (List<SalesRep> all) {
        final List<SalesRep> filtered = _filterReps(all);
        final int total = all.length;
        final int active = all.where((SalesRep r) => r.isActive).length;
        final int withCustody = all
            .where((SalesRep r) => r.isActive && r.hasCustody)
            .length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 12),
              child: _RepsKpiRow(
                total: total,
                active: active,
                withCustody: withCustody,
              ),
            ),
            AppTextField(
              controller: _repSearchController,
              hint: 'ابحث بالاسم أو الفرع أو الهاتف',
              prefixIcon: Icons.search,
              suffixIcon: _repQuery.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'مسح',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _repSearchController.clear();
                        setState(() => _repQuery = '');
                      },
                    ),
              onChanged: (String v) => setState(() => _repQuery = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: filtered.isEmpty
                  ? AppEmptyView(
                      icon: all.isEmpty
                          ? Icons.storefront_outlined
                          : Icons.search_off_outlined,
                      title: all.isEmpty ? 'لا يوجد مندوبون' : 'لا نتائج',
                      message: all.isEmpty
                          ? 'أضف أول مندوب من فريق عملك.'
                          : 'لم يُطابق أي مندوب البحث.',
                      action: all.isEmpty
                          ? AppButton(
                              label: 'إضافة مندوب',
                              icon: Icons.storefront_outlined,
                              onPressed: () => _openRepForm(),
                            )
                          : null,
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 90),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: 8),
                      itemBuilder: (BuildContext _, int i) {
                        final SalesRep r = filtered[i];
                        return SalesRepCard(
                          rep: r,
                          onEdit: () => _openRepForm(existing: r),
                          onToggleActive: () => _toggleRepActive(r),
                          onTarget: () => _openRepTarget(r),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

// ============================================================================
// KPI للموظفين
// ============================================================================

class _KpiRow extends StatelessWidget {
  const _KpiRow({
    required this.total,
    required this.active,
    required this.withAccount,
    required this.employees,
  });

  final int total;
  final int active;
  final int withAccount;
  final List<Employee> employees;

  @override
  Widget build(BuildContext context) {
    final double totalSalaries = Money.sum(
      employees
          .where((Employee e) => e.isActive)
          .map((Employee e) => e.baseSalary),
    ).toDouble();

    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiCard(
                icon: Icons.people_outline,
                label: 'الكل',
                value: AppFormatters.integer(total),
                color: const Color(0xFF0288D1),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiCard(
                icon: Icons.check_circle_outline,
                label: 'نشط',
                value: AppFormatters.integer(active),
                color: const Color(0xFF0F7B6C),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiCard(
                icon: Icons.vpn_key_outlined,
                label: 'لديه حساب',
                value: AppFormatters.integer(withAccount),
                color: const Color(0xFF6A1B9A),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _KpiCard(
          icon: Icons.payments_outlined,
          label: 'إجمالي الرواتب الشهرية (النشطون)',
          value: AppFormatters.money(totalSalaries),
          color: const Color(0xFF0F7B6C),
        ),
      ],
    );
  }
}

// ============================================================================
// KPI للمندوبين
// ============================================================================

class _RepsKpiRow extends StatelessWidget {
  const _RepsKpiRow({
    required this.total,
    required this.active,
    required this.withCustody,
  });

  final int total;
  final int active;
  final int withCustody;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _KpiCard(
            icon: Icons.storefront_outlined,
            label: 'الكل',
            value: AppFormatters.integer(total),
            color: const Color(0xFF0288D1),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _KpiCard(
            icon: Icons.check_circle_outline,
            label: 'نشط',
            value: AppFormatters.integer(active),
            color: const Color(0xFF0F7B6C),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _KpiCard(
            icon: Icons.inventory_2_outlined,
            label: 'لديه عهدة',
            value: AppFormatters.integer(withCustody),
            color: const Color(0xFF6A1B9A),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// KPI card مشتركة
// ============================================================================

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: <Widget>[
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    value,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                    overflow: TextOverflow.ellipsis,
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

// ============================================================================
// Desktop rail
// ============================================================================

class _TeamRail extends StatelessWidget {
  const _TeamRail({required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  static const List<(IconData, String)> _items = <(IconData, String)>[
    (Icons.badge_outlined, 'الموظفون'),
    (Icons.storefront_outlined, 'المندوبون'),
    (Icons.inventory_2_outlined, 'العهدة'),
    (Icons.flag_outlined, 'الأهداف والعمولات'),
  ];

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: deskPanelDecoration(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: DeskColors.headerBg,
              border: Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.7),
                ),
              ),
            ),
            child: Row(
              children: <Widget>[
                Text(
                  'أقسام الفريق',
                  style: deskText(
                    size: Desk.titleFontSize,
                    weight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < _items.length; i++)
            InkWell(
              onTap: () => onSelect(i),
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: i == index
                      ? scheme.primary.withValues(alpha: 0.10)
                      : null,
                  border: Border(
                    bottom: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      _items[i].$1,
                      size: 15,
                      color: i == index ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        _items[i].$2,
                        overflow: TextOverflow.ellipsis,
                        style: deskText(
                          size: Desk.smallFontSize,
                          weight: i == index ? FontWeight.w700 : FontWeight.w500,
                          color: i == index ? scheme.primary : scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
