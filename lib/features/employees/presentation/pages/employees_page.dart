// lib/features/employees/presentation/pages/employees_page.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../../custody/presentation/pages/custody_page.dart';
import '../../../custody/presentation/providers/custody_providers.dart';
import '../../domain/entities/employee.dart';
import '../../domain/entities/sales_rep.dart';
import '../../domain/repositories/employee_repository.dart';
import '../../domain/repositories/sales_rep_repository.dart';
import '../providers/employee_providers.dart';
import '../providers/sales_rep_providers.dart';
import '../widgets/employee_form_sheet.dart';
import '../widgets/sales_rep_card.dart';
import '../widgets/sales_rep_form_sheet.dart';
import 'attendance_page.dart';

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
  String _query = '';
  String _repQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    _repSearchController.dispose();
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
        SnackBar(content: Text(_failureMessage(e.type))),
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
        SnackBar(content: Text(_failureMessage(e.type))),
      );
    }
  }

  // ═══════════════════ المندوبون ═══════════════════

  Future<void> _openRepForm({SalesRep? existing}) async {
    if (!ref.read(repCandidatesProvider).hasValue) {
      try {
        await ref.read(repCandidatesProvider.future);
      } on Object {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تحميل قائمة المرشحين')),
        );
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
        SnackBar(content: Text(_salesRepFailureMessage(e.type))),
      );
    }
  }

  // ═══════════════════ build ═══════════════════

  @override
  Widget build(BuildContext context) {
    final int tabIndex = _tabController.index;
    final bool showFab = tabIndex == 0 || tabIndex == 1;

    return AppShell(
      appBar: AppBar(
        title: const Text('الفريق'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const <Widget>[
            Tab(text: 'الموظفون', icon: Icon(Icons.badge_outlined, size: 18)),
            Tab(text: 'المندوبون', icon: Icon(Icons.store_outlined, size: 18)),
            Tab(
              text: 'العهدة',
              icon: Icon(Icons.inventory_2_outlined, size: 18),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'الصلاحيات والأدوار',
            icon: const Icon(Icons.admin_panel_settings_outlined),
            onPressed: () => context.pushNamed(AppRouter.membersName),
          ),
          IconButton(
            tooltip: 'سجل الحضور',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AttendancePage(),
                ),
              );
            },
          ),
          if (tabIndex == 0)
            IconButton(
              tooltip: ref.watch(employeesIncludeInactiveProvider)
                  ? 'إخفاء غير النشطين'
                  : 'إظهار غير النشطين',
              icon: Icon(
                ref.watch(employeesIncludeInactiveProvider)
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              onPressed: () => ref
                  .read(employeesIncludeInactiveProvider.notifier)
                  .toggle(),
            ),

        ],
      ),
      floatingActionButton: showFab
          ? FloatingActionButton.extended(
              onPressed: () {
                if (tabIndex == 0) {
                  _openForm();
                } else {
                  _openRepForm();
                }
              },
              icon: Icon(tabIndex == 0
                  ? Icons.person_add_alt
                  : Icons.storefront_outlined),
              label: Text(tabIndex == 0 ? 'موظف جديد' : 'مندوب جديد'),
            )
          : null,
      body: TabBarView(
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
        ],
      ),
    );
  }

  // ── محتوى تبويب الموظفين ──
  Widget _buildEmployeesTabContent() {
    final AsyncValue<List<Employee>> async = ref.watch(employeesProvider);
    return async.when(
      loading: () => const AppLoader(),
      error: (Object e, StackTrace _) => AppErrorView(
        title: 'تعذّر تحميل الموظفين',
        message: e is EmployeeException
            ? _failureMessage(e.type)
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
            AppTextField(
              controller: _searchController,
              hint: 'ابحث بالاسم أو المسمى أو الهاتف أو الكود',
              prefixIcon: Icons.search,
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'مسح',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
              onChanged: (String v) => setState(() => _query = v),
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
                        return _EmployeeCard(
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
            ? _salesRepFailureMessage(e.type)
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
    final double totalSalaries = employees
        .where((Employee e) => e.isActive)
        .fold<double>(0, (double s, Employee e) => s + e.baseSalary);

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
// Employee card
// ============================================================================

class _EmployeeCard extends StatelessWidget {
  const _EmployeeCard({
    required this.employee,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleActive,
    required this.onCreateLogin,
  });

  final Employee employee;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onToggleActive;
  final VoidCallback onCreateLogin;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isActive = employee.isActive;
    final String initial = employee.fullName.trim().isEmpty
        ? '؟'
        : employee.fullName.characters.first.toUpperCase();

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            CircleAvatar(
              radius: 22,
              backgroundColor: isActive
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest,
              foregroundColor: isActive
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
              child: Text(
                initial,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          employee.fullName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!isActive)
                        _Badge(
                          label: 'معطّل',
                          background: scheme.surfaceContainerHighest,
                          foreground: scheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                  if (employee.position != null) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      employee.position!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (employee.phone != null) ...<Widget>[
                    const SizedBox(height: 3),
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.phone_outlined,
                          size: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          employee.phone!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          textDirection: TextDirection.ltr,
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    'راتب: ${AppFormatters.money(employee.baseSalary)}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (employee.hasAccount)
                    _Badge(
                      label: 'حساب نشط: ${employee.loginCode ?? "—"}',
                      background: scheme.tertiaryContainer,
                      foreground: scheme.onTertiaryContainer,
                      icon: Icons.vpn_key_outlined,
                    )
                  else
                    _Badge(
                      label: 'لا يوجد حساب دخول',
                      background: scheme.surfaceContainerHighest,
                      foreground: scheme.onSurfaceVariant,
                      icon: Icons.lock_outline,
                    ),
                ],
              ),
            ),
            PopupMenuButton<_EmployeeAction>(
              tooltip: 'خيارات',
              onSelected: (_EmployeeAction a) {
                switch (a) {
                  case _EmployeeAction.edit:
                    onEdit();
                  case _EmployeeAction.createLogin:
                    onCreateLogin();
                  case _EmployeeAction.toggle:
                    onToggleActive();
                  case _EmployeeAction.delete:
                    onDelete();
                }
              },
              itemBuilder: (BuildContext _) =>
                  <PopupMenuEntry<_EmployeeAction>>[
                const PopupMenuItem<_EmployeeAction>(
                  value: _EmployeeAction.edit,
                  child: ListTile(
                    leading: Icon(Icons.edit_outlined),
                    title: Text('تعديل'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (!employee.hasAccount)
                  const PopupMenuItem<_EmployeeAction>(
                    value: _EmployeeAction.createLogin,
                    child: ListTile(
                      leading: Icon(Icons.vpn_key_outlined),
                      title: Text('إنشاء حساب دخول'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                PopupMenuItem<_EmployeeAction>(
                  value: _EmployeeAction.toggle,
                  child: ListTile(
                    leading: Icon(
                      employee.isActive
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    title: Text(
                      employee.isActive ? 'تعطيل' : 'تفعيل',
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem<_EmployeeAction>(
                  value: _EmployeeAction.delete,
                  child: ListTile(
                    leading: Icon(Icons.delete_outline),
                    title: Text('حذف'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _EmployeeAction { edit, createLogin, toggle, delete }

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 12, color: foreground),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Create login dialog
// ============================================================================

Future<bool?> showCreateLoginDialog({
  required BuildContext context,
  required Employee employee,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext _) => _CreateLoginDialog(employee: employee),
  );
}

class _CreateLoginDialog extends ConsumerStatefulWidget {
  const _CreateLoginDialog({required this.employee});

  final Employee employee;

  @override
  ConsumerState<_CreateLoginDialog> createState() =>
      _CreateLoginDialogState();
}

class _CreateLoginDialogState extends ConsumerState<_CreateLoginDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  String _role = 'cashier';
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  EmployeeFailureType? _failure;

  @override
  void initState() {
    super.initState();
    final String suggested = widget.employee.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .first
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (suggested.length >= 3) {
      _codeController.text = suggested;
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_failure != null) setState(() => _failure = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);

    try {
      await ref.read(employeesProvider.notifier).createLogin(
            employeeId: widget.employee.id,
            loginCode: _codeController.text.trim(),
            password: _passwordController.text,
            role: _role,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on EmployeeException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failure = e.type;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failure = EmployeeFailureType.unknown;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(Icons.vpn_key_outlined, color: scheme.primary),
          const SizedBox(width: 8),
          const Expanded(child: Text('إنشاء حساب دخول')),
        ],
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                widget.employee.fullName,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _codeController,
                enabled: !_isSubmitting,
                textInputAction: TextInputAction.next,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'كود الدخول',
                  hintText: 'ahmed01',
                  helperText:
                      '3-30 حرف (a-z، 0-9، _، -). سيُخزَّن بحروف صغيرة.',
                  border: OutlineInputBorder(),
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(
                    RegExp(r'[a-zA-Z0-9_-]'),
                  ),
                ],
                validator: (String? v) {
                  final String t = (v ?? '').trim();
                  if (t.isEmpty) return 'الرجاء إدخال كود';
                  if (t.length < 3 || t.length > 30) {
                    return '3-30 حرف';
                  }
                  final RegExp pattern = RegExp(r'^[a-zA-Z0-9_-]+$');
                  if (!pattern.hasMatch(t)) return 'حروف وأرقام فقط';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _passwordController,
                enabled: !_isSubmitting,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'كلمة السر',
                  hintText: '6 أحرف على الأقل',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: _isSubmitting
                        ? null
                        : () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (String? v) {
                  final String t = v ?? '';
                  if (t.length < 6) return '6 أحرف على الأقل';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Text(
                'الدور',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: 'cashier',
                    label: Text('كاشير'),
                  ),
                  ButtonSegment<String>(
                    value: 'inventory_clerk',
                    label: Text('أمين مخزن'),
                  ),
                  ButtonSegment<String>(
                    value: 'manager',
                    label: Text('مدير'),
                  ),
                ],
                selected: <String>{_role},
                onSelectionChanged: _isSubmitting
                    ? null
                    : (Set<String> s) => setState(() => _role = s.first),
              ),
              if (_failure != null) ...<Widget>[
                const SizedBox(height: 12),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.error_outline,
                          color: scheme.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _failureMessage(_failure!),
                            style: TextStyle(
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed:
              _isSubmitting ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: 'إنشاء',
          icon: Icons.check_circle_outline,
          isLoading: _isSubmitting,
          onPressed: _isSubmitting ? null : _submit,
        ),
      ],
    );
  }
}

// ============================================================================
// Localization
// ============================================================================

String _failureMessage(EmployeeFailureType type) => switch (type) {
      EmployeeFailureType.network =>
        'تعذّر الاتصال بالخادم. تحقق من اتصالك.',
      EmployeeFailureType.unauthorized =>
        'لا تملك صلاحية إدارة الموظفين.',
      EmployeeFailureType.notFound => 'الموظف غير موجود.',
      EmployeeFailureType.invalidInput => 'تحقق من البيانات المُدخلة.',
      EmployeeFailureType.codeConflict =>
        'كود الدخول مستخدم بالفعل. اختر كودًا آخر.',
      EmployeeFailureType.alreadyHasAccount =>
        'هذا الموظف لديه حساب دخول بالفعل.',
      EmployeeFailureType.invalidResponse =>
        'تعذّر قراءة البيانات من الخادم.',
      EmployeeFailureType.unknown => 'حدث خطأ غير متوقع. حاول مرة أخرى.',
    };

String _salesRepFailureMessage(SalesRepFailureType type) => switch (type) {
      SalesRepFailureType.network =>
        'تعذّر الاتصال بالخادم. تحقق من اتصالك.',
      SalesRepFailureType.unauthorized =>
        'لا تملك صلاحية إدارة المندوبين.',
      SalesRepFailureType.permissionDenied =>
        'يتطلب دور مالك أو مدير أو مشرف.',
      SalesRepFailureType.validationFailed =>
        'تحقق من البيانات المُدخلة.',
      SalesRepFailureType.notFound => 'المندوب غير موجود.',
      SalesRepFailureType.invalidResponse =>
        'تعذّر قراءة البيانات من الخادم.',
      SalesRepFailureType.unknown =>
        'حدث خطأ غير متوقع. حاول مرة أخرى.',
    };
