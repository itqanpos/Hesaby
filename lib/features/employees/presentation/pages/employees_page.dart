// lib/features/employees/presentation/pages/employees_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../companies/presentation/pages/members_page.dart';
import '../../../custody/presentation/pages/custody_page.dart';
import '../../../custody/presentation/providers/custody_providers.dart';
import 'advances_page.dart';
import 'salaries_page.dart';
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
  /// ترتيب التابات بعد نقل الأعضاء/السلف/الرواتب جوه «الفريق».
  static const int _tabsCount = 5;

  /// آخر تاب محتوى اتفتح، عشان نرجّع له بعد ما الحضور يتفتح.

  // حالة الديسكتوب: الصف المختار في كل جدول وحقول البحث اللي F2 بيروح لها.
  final FocusNode _searchFocus = FocusNode();
  final FocusNode _repSearchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabsCount, vsync: this);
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
    final SalesRepFormResult? result = await showSalesRepFormSheet(
      context: context,
      candidates: candidates,
      existing: existing,
    );
    if (result != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(existing == null
                ? 'تم إضافة المندوب'
                : 'تم تحديث بيانات المندوب'),
          ),
        );

      // أي إضافة/تعديل مندوب لازم تنعكس على تاب «العهدة» فوراً — كان
      // بيتنادى admin_list_rep_custody مرة واحدة وبيفضل قديم لحد refresh كامل.
      ref.invalidate(custodyRepsProvider);

      // «عهدة» على الفورم مش بتعمل خزنة ولا مخزن ولا حساب نقدي — ده بيحصل
      // بس في «تفعيل العهدة». قبل كده المستخدم كان بيختار «عهدة»، ياخد
      // «تم الإضافة»، ويلاقي المندوب «لسه ماتقفلش · مفيش خزنة · 0.00»
      // ومش عارف الخطوة اللي بعدها. فبنوديه على شاشة التفعيل على طول.
      if (existing == null && result.isCustody) {
        context.goNamed(
          AppRouter.repCustodyDetailName,
          pathParameters: <String, String>{'id': result.repId},
        );
      }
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
    final bool desktop = isDeskLayout(context);

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor: desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: const Text('الفريق'),
        bottom: desktop
            ? null
            : TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: const <Widget>[
                  Tab(text: 'الأعضاء', icon: Icon(Icons.group_outlined, size: 18)),
                  Tab(text: 'السلف', icon: Icon(Icons.payments_outlined, size: 18)),
                  Tab(
                    text: 'الرواتب',
                    icon: Icon(Icons.account_balance_outlined, size: 18),
                  ),
                  Tab(
                    text: 'الأهداف والعمولات',
                    icon: Icon(Icons.flag_outlined, size: 18),
                  ),
                  Tab(
                    text: 'العهدة',
                    icon: Icon(Icons.inventory_2_outlined, size: 18),
                  ),
                ],
              ),
      ),
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.calendar_month_outlined,
          label: 'سجل الحضور',
          onSelected: () => context.goNamed(AppRouter.attendanceName),
        ),
      ],
      body: desktop
          ? _buildDesktopBody(tabIndex, _tabs)
          : TabBarView(controller: _tabController, children: _tabs),
    );
  }

  /// محتوى التابات الخمسة — واحد للموبايل والديسكتوب.
  List<Widget> get _tabs => <Widget>[
      // الأعضاء: كل الناس (أعضاء + موظفون + مناديب) في لستة واحدة.
      MembersPage(
        embedded: true,
        onAddMember: _openForm,
        onAddRep: _openRepForm,
        employeeCardBuilder: (Employee e) => EmployeeListCard(
          employee: e,
          onEdit: () => _openForm(existing: e),
          onDelete: () => _confirmDelete(e),
          onToggleActive: () => _toggleActive(e),
          onCreateLogin: () => _createLogin(e),
        ),
        repCardBuilder: (SalesRep r) => SalesRepCard(
          rep: r,
          onEdit: () => _openRepForm(existing: r),
          onToggleActive: () => _toggleRepActive(r),
          onTarget: () => _openRepTarget(r),
        ),
      ),
      const AdvancesPage(embedded: true),
      const SalariesPage(embedded: true),
      const RepTargetsTab(),
      CustodyPage(onAddRep: _openRepForm),
        ];

  /// الديسكتوب مالوش AppBar (الشل بيخفيه)، فالتابات بتتبني هنا في شريط
  /// الصفحة. قبل كده مكانش فيه TabBar خالص على الديسكتوب، فالشاشة كانت
  /// واقفة على «الأعضاء» ومفيش طريق لـ«السلف / الرواتب / الأهداف / العهدة».
  Widget _buildDesktopBody(int tabIndex, List<Widget> tabs) {
    return Padding(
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
            chips: <Widget>[
              DeskSegmented<String>(
                value: _desktopTabKeys[tabIndex],
                onSelected: (String key) {
                  final int index = _desktopTabKeys.indexOf(key);
                  if (index >= 0) {
                    setState(() => _tabController.index = index);
                  }
                },
                options: const <(String, String)>[
                  ('members', 'الأعضاء'),
                  ('advances', 'السلف'),
                  ('salaries', 'الرواتب'),
                  ('targets', 'الأهداف والعمولات'),
                  ('custody', 'العهدة'),
                ],
              ),
            ],
            actions: <Widget>[
              DeskIconAction(
                icon: Icons.calendar_month_outlined,
                tooltip: 'سجل الحضور',
                label: 'سجل الحضور',
                onPressed: () => context.goNamed(AppRouter.attendanceName),
              ),
            ],
          ),
          const SizedBox(height: Desk.gap),
          Expanded(
            child: TabBarView(controller: _tabController, children: tabs),
          ),
        ],
      ),
    );
  }

  static const List<String> _desktopTabKeys = <String>[
    'members',
    'advances',
    'salaries',
    'targets',
    'custody',
  ];

  // ═══════════════════ الديسكتوب ═══════════════════

}

// ============================================================================
// KPI للموظفين
// ============================================================================

// ============================================================================
// KPI للمندوبين
// ============================================================================

// ============================================================================
// KPI card مشتركة
// ============================================================================

// ============================================================================
// Desktop rail
// ============================================================================

