// lib/features/companies/presentation/pages/members_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../domain/entities/company_member.dart';
import '../../domain/entities/member_permission.dart';
import '../widgets/member_role_sheet.dart';
import '../../domain/repositories/company_members_repository.dart';
import '../providers/members_providers.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/row_actions.dart';
import '../../../employees/domain/entities/employee.dart';
import '../../../employees/domain/entities/sales_rep.dart';
import '../../../employees/domain/entities/sales_rep_candidate.dart';
import '../../../employees/domain/repositories/employee_repository.dart';
import '../../../employees/presentation/providers/employee_providers.dart';
import '../../../employees/presentation/providers/sales_rep_providers.dart';
import '../../../employees/presentation/widgets/employee_form_sheet.dart';
import '../../../employees/presentation/widgets/employee_support.dart';
import '../../../employees/presentation/widgets/sales_rep_form_sheet.dart';
import '../../../settings/domain/entities/company_settings.dart';

/// Members management page.
class MembersPage extends ConsumerStatefulWidget {
  const MembersPage({
    super.key,
    this.embedded = false,
    this.employeeCardBuilder,
    this.repCardBuilder,
    this.onAddMember,
    this.onAddRep,
  });

  /// جوّه تاب في صفحة «الفريق»: من غير AppShell (هيدر وقايمة).
  final bool embedded;

  /// كروت الموظف/المندوب جاية من صفحة «الفريق» (هي اللي عندها شيتات
  /// التعديل والإيقاف)، فاللستة الموحّدة بتعرضها زي ما هي.
  final Widget Function(Employee employee)? employeeCardBuilder;
  final Widget Function(SalesRep rep)? repCardBuilder;

  /// الإضافة الأساسية فوق القايمة. صفحة «الفريق» هي اللي عندها الشيتات،
  /// فبتمرق الإجراءين هنا بدل ما يفضلوا مدفونين في قائمة القائمة.
  final VoidCallback? onAddMember;
  final VoidCallback? onAddRep;

  @override
  ConsumerState<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends ConsumerState<MembersPage> {
  static const String _allPeople = 'all';
  static const String _employeesOnly = 'employee';
  static const String _repsOnly = 'rep';

  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  /// فلتر نوع الشخص في تاب «الأعضاء»: الكل / موظف / مندوب.
  String _typeFilter = _allPeople;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<CompanyMember> _filter(List<CompanyMember> members) {
    final String q = _query.trim().toLowerCase();
    if (q.isEmpty) return members;
    return members.where((CompanyMember m) {
      final String name = (m.displayName ?? '').toLowerCase();
      final String email = (m.email ?? '').toLowerCase();
      final String phone = (m.phone ?? '').toLowerCase();
      return name.contains(q) || email.contains(q) || phone.contains(q);
    }).toList(growable: false);
  }

  /// تغيير دور عضو. القاعدة هي الحكم الأخير: لو المستخدم مش مالك ومش معاه
  /// صلاحية «تغيير أدوار الأعضاء»، الطلب بيترفض من السيرفر برسالة عربية.
  Future<void> _changeRole(BuildContext context, CompanyMember member) async {
    final String? role = await showMemberRoleSheet(
      context: context,
      member: member,
    );
    if (role == null || role == member.role || !context.mounted) {
      return;
    }
    try {
      await ref.read(membersProvider.notifier).updateMember(
            memberId: member.id,
            role: role,
          );
      if (!context.mounted) return;
      showAppMessage(
        context,
        'الدور اتغيّر لـ«${MemberRole.label(role)}»',
        kind: AppMessageKind.success,
      );
    } on Object {
      if (!context.mounted) return;
      showAppMessage(
        context,
        'مقدرناش نغيّر الدور. حاول تاني.',
        kind: AppMessageKind.error,
      );
    }
  }

  Future<void> _toggleActive(BuildContext context, CompanyMember member) async {
    try {
      await ref.read(membersProvider.notifier).updateMember(
            memberId: member.id,
            isActive: !member.isActive,
          );
      if (!context.mounted) return;
      showAppMessage(context, member.isActive ? 'تم تعطيل العضو' : 'تم تفعيل العضو');
    } on MemberException catch (e) {
      if (!context.mounted) return;
      showAppError(context, 'تعذّر تغيير الحالة: ${e.type.name}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<CompanyMember>> membersAsync =
        ref.watch(membersProvider);
    // الموظفون والمناديب بقوا في نفس اللستة، كل واحد بنوعه.
    final AsyncValue<List<Employee>> employeesAsync =
        ref.watch(employeesProvider);
    final AsyncValue<List<SalesRep>> repsAsync = ref.watch(salesRepsProvider);
    final bool desk = isDeskLayout(context);
    // تغيير الأدوار: المالك أو مين معاه صلاحية «تغيير أدوار الأعضاء».
    final CompanyMember? me = ref.watch(currentMemberProvider).valueOrNull;
    final bool canChangeRoles = me != null &&
        (me.role == MemberRole.owner ||
            me.hasPermission(MemberPermission.membersRoles));

    final Widget content = PullToRefresh(
        onRefresh: () async {
          await ref.read(membersProvider.notifier).refresh();
        },
        child: membersAsync.when(
        loading: () => const AppLoader(),
        error: (Object error, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل الأعضاء',
          message: _errorMessage(error),
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.read(membersProvider.notifier).refresh(),
        ),
        data: (List<CompanyMember> members) {
          final List<CompanyMember> visible = _filter(members);
          // كل الناس في لستة واحدة: الأعضاء + الموظفون + المناديب.
          final List<_PersonRow> people = _people(
            members: visible,
            employees: employeesAsync.valueOrNull ?? const <Employee>[],
            reps: repsAsync.valueOrNull ?? const <SalesRep>[],
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (desk) ...<Widget>[
                const SizedBox(height: AppSpacing.s10),
                Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () {
                        if (context.mounted) {
                          context.pop();
                        }
                      },
                      icon: const Icon(Icons.arrow_forward),
                      tooltip: 'رجوع',
                    ),
                    const SizedBox(width: AppSpacing.s4),
                    Text(
                      'الأعضاء والصلاحيات',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: AppSpacing.s10),
                    Expanded(
                      child: Text(
                        'أدوار الموظفين في الشركة وصلاحيات كل واحد فيهم.',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(
                              color:
                                  Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s8),
              ],
              const SizedBox(height: AppSpacing.s8),
              _KpiRow(people: people),
              const SizedBox(height: AppSpacing.s12),
              AppTextField(
                controller: _searchController,
                hint: 'ابحث بالاسم أو البريد أو الهاتف',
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
              const SizedBox(height: AppSpacing.s10),
              // فلتر نوع الشخص: الكل / موظف / مندوب.
              Wrap(
                spacing: 8,
                children: <Widget>[
                  for (final (String value, String label) in <(String, String)>[
                    (_allPeople, 'الكل'),
                    (_employeesOnly, 'موظف'),
                    (_repsOnly, 'مندوب'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _typeFilter == value,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _typeFilter = value),
                    ),
                ],
              ),
              // صف الفلتر: الإضافة الأساسية فوق القايمة، موبايل وديسكتوب.
              if (members.isNotEmpty &&
                  (widget.onAddMember != null || widget.onAddRep != null))
                // Wrap مش Row: الزرارين جانب بعض على 1280، ولو العرض ضاق
                // (390) بينزلوا سطرين بدل ما يفيضوا 2px.
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Wrap(
                    spacing: AppSpacing.s8,
                    runSpacing: AppSpacing.s8,
                    children: <Widget>[
                      if (widget.onAddRep != null)
                        AppButton(
                          label: 'مندوب جديد',
                          icon: Icons.storefront_outlined,
                          variant: AppButtonVariant.secondary,
                          onPressed: widget.onAddRep!,
                        ),
                      if (widget.onAddMember != null)
                        AppButton(
                          label: 'موظف جديد',
                          icon: Icons.person_add_alt,
                          onPressed: widget.onAddMember!,
                        ),
                    ],
                  ),
                ),
              // مسافة فوق الكروت: على 390 كانوا لازقين في شريط التابات.
              const SizedBox(height: AppSpacing.s12),
              Expanded(
                child: members.isEmpty
                    ? AppEmptyView(
                        icon: Icons.people_outline,
                        title: 'لا يوجد أعضاء',
                        message: 'لم يُعثر على أي عضو في هذه الشركة.',
                        // القايمة الفاضية: الزرار هنا بس، مش في صف الفلتر.
                        action: widget.onAddMember == null &&
                                widget.onAddRep == null
                            ? null
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (widget.onAddMember != null)
                                    AppButton(
                                      label: 'موظف جديد',
                                      icon: Icons.person_add_alt,
                                      onPressed: widget.onAddMember!,
                                    ),
                                  if (widget.onAddRep != null) ...<Widget>[
                                    const SizedBox(height: AppSpacing.s8),
                                    AppButton(
                                      label: 'مندوب جديد',
                                      icon: Icons.storefront_outlined,
                                      variant: AppButtonVariant.secondary,
                                      onPressed: widget.onAddRep!,
                                    ),
                                  ],
                                ],
                              ),
                      )
                    : visible.isEmpty
                        ? const AppEmptyView(
                            icon: Icons.search_off_outlined,
                            title: 'لا نتائج',
                            message: 'لم يُطابق أي عضو كلمة البحث.',
                          )
                        : desk
                            ? _MembersTable(
                                people: people,
                                onChangeRole: canChangeRoles
                                    ? (CompanyMember member) =>
                                        _changeRole(context, member)
                                    : null,
                                onEditPerson: _editPerson,
                                onDeletePerson: _deletePerson,
                                onEditPermissions: (CompanyMember member) =>
                                    context.pushNamed(
                                  AppRouter.memberPermissionsName,
                                  pathParameters: <String, String>{
                                    'id': member.id,
                                  },
                                ),
                                onToggleActive: (CompanyMember member) =>
                                    _toggleActive(context, member),
                              )
                            : ListView.separated(physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(bottom: 24),
                            itemCount: people.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: AppSpacing.s8),
                            itemBuilder: (BuildContext context, int index) {
                              final _PersonRow person = people[index];
                              final CompanyMember? member = person.member;
                              if (member != null) {
                                return _MemberCard(
                                  member: member,
                                  onChangeRole:
                                      canChangeRoles && !member.isProtectedRole
                                          ? () => _changeRole(context, member)
                                          : null,
                                  onEditRestDay: () =>
                                      _editRestDay(context, member),
                                  onEditPermissions: () => context.pushNamed(
                                    AppRouter.memberPermissionsName,
                                    pathParameters: <String, String>{
                                      'id': member.id,
                                    },
                                  ),
                                  onToggleActive: () =>
                                      _toggleActive(context, member),
                                );
                              }
                              final Employee? employee = person.employee;
                              if (employee != null &&
                                  widget.employeeCardBuilder != null) {
                                return widget.employeeCardBuilder!(employee);
                              }
                              final SalesRep? rep = person.rep;
                              if (rep != null && widget.repCardBuilder != null) {
                                return widget.repCardBuilder!(rep);
                              }
                              return _PersonCard(person: person);
                            },
                          ),
              ),
            ],
          );
        },
      ),
      );

    if (widget.embedded) return content;

    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      backgroundColor: desk ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: const Text('الأعضاء والصلاحيات'),
      ),
      body: content,
    );
  }

  /// لستة الناس الموحّدة: الأعضاء أولًا، وبعدهم الموظفون والمناديب.
  List<_PersonRow> _people({
    required List<CompanyMember> members,
    required List<Employee> employees,
    required List<SalesRep> reps,
  }) {
    final String q = _query.trim().toLowerCase();
    bool match(String? text) =>
        q.isEmpty || (text ?? '').toLowerCase().contains(q);

    // التلات مصادر بتتكلم عن نفس الناس: الشخص اللي ليه عضوية وموظف ومندوب
    // كان بيطلع ٣ صفوف والعدّاد بيعدّه ٣. الترتيب بالأولوية: العضو، بعده
    // المندوب، بعده الموظف (لو مش مرتبط بعضو).
    final Set<String> memberUserIds = <String>{
      for (final CompanyMember m in members) m.userId,
    };
    final Set<String> memberIds = <String>{
      for (final CompanyMember m in members) m.id,
    };

    // كل مندوب عنده عضوية في الشركة (sales_reps.user_id → company_members).
    // فلما نفلتر على «مندوب» لازم نقرا من sales_reps نفسها، مش من الأعضاء:
    // قبل كده كان المندوب بيتشال في إزالة التكرار (لأنه عضو) والأعضاء
    // مستبعدين بالفلتر، فالقايمة تطلع فاضية والعدادات أصفار.
    final Set<String> repUserIds = <String>{
      for (final SalesRep r in reps) r.userId,
    };

    final List<_PersonRow> rows = <_PersonRow>[];

    // «مندوب»: صف لكل مندوب من sales_reps، بغض النظر عن عضويته.
    if (_typeFilter == _repsOnly) {
      for (final SalesRep r in reps) {
        if (match(r.fullName) || match(r.phone)) rows.add(_PersonRow.rep(r));
      }
      return rows;
    }

    // «موظف»: الأعضاء اللي مش مناديب + الموظفين اللي مش مرتبطين بعضو.
    if (_typeFilter == _employeesOnly) {
      for (final CompanyMember m in members) {
        if (repUserIds.contains(m.userId)) continue;
        rows.add(_PersonRow.member(m));
      }
      for (final Employee e in employees) {
        final String? linkedMemberId = e.companyMemberId;
        if (linkedMemberId != null && memberIds.contains(linkedMemberId)) {
          continue;
        }
        if (match(e.fullName) || match(e.phone)) rows.add(_PersonRow.employee(e));
      }
      return rows;
    }

    // «الكل»: صف واحد لكل شخص — العضو، بعده المندوب، بعده الموظف.
    for (final CompanyMember m in members) {
      rows.add(_PersonRow.member(m));
    }
    for (final SalesRep r in reps) {
      if (memberUserIds.contains(r.userId)) continue;
      if (match(r.fullName) || match(r.phone)) rows.add(_PersonRow.rep(r));
    }
    for (final Employee e in employees) {
      final String? linkedMemberId = e.companyMemberId;
      if (linkedMemberId != null && memberIds.contains(linkedMemberId)) {
        continue;
      }
      if (match(e.fullName) || match(e.phone)) rows.add(_PersonRow.employee(e));
    }
    return rows;
  }

  /// تعديل موظف/مندوب من جدول الديسكتوب - نفس الشيت المستخدم في شاشاته.
  Future<void> _editPerson(_PersonRow person) async {
    final Employee? employee = person.employee;
    if (employee != null) {
      final bool? saved = await showEmployeeFormSheet(
        context: context,
        existing: employee,
      );
      if (saved == true) ref.invalidate(employeesProvider);
      return;
    }
    final SalesRep? rep = person.rep;
    if (rep != null) {
      final List<SalesRepCandidate> candidates =
          ref.read(repCandidatesProvider).valueOrNull ??
              const <SalesRepCandidate>[];
      final SalesRepFormResult? saved = await showSalesRepFormSheet(
        context: context,
        candidates: candidates,
        existing: rep,
      );
      if (saved != null) ref.invalidate(salesRepsProvider);
    }
  }

  /// حذف موظف من جدول الديسكتوب.
  ///
  /// بيترفض لو فيه اي سجل مرتبط: الحضور في القاعدة بيتمسح بـCASCADE
  /// والرواتب/السلف بـRESTRICT، فالفحص هنا هو اللي بيمنع مسح سجل بالغلط.
  Future<void> _deletePerson(_PersonRow person) async {
    final Employee? employee = person.employee;
    if (employee == null) {
      _snack('حذف المناديب مش متاح. عطّل المندوب من شاشة العهدة.');
      return;
    }

    int related;
    try {
      related = await ref
          .read(employeeRepositoryProvider)
          .countRelatedRecords(employee.id);
    } on EmployeeException catch (e) {
      _snack(employeeFailureMessage(e.type));
      return;
    }
    if (!mounted) return;

    if (related > 0) {
      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('مش ممكن الحذف'),
          content: Text(
            '"${employee.fullName}" عليه $related سجل مرتبط '
            '(حضور أو سلف أو رواتب).\n'
            'لو مسحت الموظف السجلات دي هتضيع. عطّله بدل ما تحذفه.',
          ),
          actions: <Widget>[
            AppButton(
              label: 'تمام',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      );
      return;
    }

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
      _snack('تم حذف الموظف');
    } on EmployeeException catch (e) {
      _snack(employeeFailureMessage(e.type));
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    showAppMessage(context, message);
  }

  /// شيت اختيار يوم راحة العضو — نفس شيت الإعدادات بس على مستوى العضو.
  Future<void> _editRestDay(BuildContext context, CompanyMember member) async {
    // التمساك بالـmessenger والألوان قبل أي await: بعد الـawait الـcontext
    // ممكن ما يبقاش صالح.
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Object? picked = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'يوم راحة ${member.displayName ?? member.email ?? ''}',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: AppSpacing.s12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ChoiceChip(
                      label: const Text('مفيش'),
                      selected: member.restWeekday == null,
                      showCheckmark: false,
                      onSelected: (_) => Navigator.of(sheetContext).pop(0),
                    ),
                    for (final MapEntry<int, String> day in kWeekdayNames.entries)
                      ChoiceChip(
                        label: Text(day.value),
                        selected: member.restWeekday == day.key,
                        showCheckmark: false,
                        onSelected: (_) => Navigator.of(sheetContext).pop(day.key),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s8),
              ],
            ),
          ),
        );
      },
    );

    if (picked is! int) return;
    try {
      await ref.read(membersProvider.notifier).updateMember(
            memberId: member.id,
            restWeekday: picked == 0 ? null : picked,
            clearRestWeekday: picked == 0,
          );
    } on Object {
      showAppMessageWith(messenger, scheme, 'تعذّر حفظ يوم الراحة — جرّب تاني');
    }
  }

  static String _errorMessage(Object error) {
    if (error is MemberException) {
      switch (error.type) {
        case MemberFailureType.network:
          return 'تعذّر الاتصال بالخادم.';
        case MemberFailureType.unauthorized:
          return 'ليس لديك صلاحية لعرض الأعضاء.';
        case MemberFailureType.notFound:
          return 'لم يُعثر على الشركة.';
        default:
          return 'تعذّر تحميل الأعضاء.';
      }
    }
    return 'تعذّر تحميل الأعضاء.';
  }
}

// ============================================================================
// Dense members table (desktop)
// ============================================================================

/// عرض عمود الأزرار في جدول الأعضاء - عمود واحد في الهيدر وكل صف.
const double _kActionsColumnWidth = 96;

/// جدول الأعضاء على الويندوز: صف ٣٠px، أعمدة ثابتة، والإجراءات في آخر عمود.
class _MembersTable extends StatelessWidget {
  const _MembersTable({
    required this.people,
    required this.onEditPermissions,
    required this.onToggleActive,
    required this.onEditPerson,
    required this.onDeletePerson,
    this.onChangeRole,
  });

  /// نفس اللستة اللي الموبايل والعدّاد بيقروا منها: الأعضاء + المناديب +
  /// الموظفين بعد إزالة التكرار. الجدول كان بيعرض الأعضاء بس، فالموظف اللي
  /// ماعندوش حساب دخول كان في القاعدة ومش ظاهر في أي مكان على الديسكتوب.
  final List<_PersonRow> people;
  final void Function(CompanyMember member) onEditPermissions;
  final void Function(CompanyMember member) onToggleActive;
  final void Function(CompanyMember member)? onChangeRole;
  final void Function(_PersonRow person) onEditPerson;
  final void Function(_PersonRow person) onDeletePerson;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: deskPanelDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: Desk.headerHeight,
            padding: const EdgeInsets.symmetric(horizontal: Desk.cellPadding),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
              border: Border(
                bottom: BorderSide(color: scheme.outlineVariant),
              ),
            ),
            child: Row(
              children: <Widget>[
                _headerCell('العضو', flex: 4),
                _headerCell('الدور', flex: 2),
                _headerCell('الحالة', flex: 2),
                _headerCell('الهاتف', flex: 3),
                const SizedBox(width: _kActionsColumnWidth),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.zero,
              itemCount: people.length,
              itemBuilder: (BuildContext context, int index) {
                final _PersonRow person = people[index];
                final CompanyMember? member = person.member;
                if (member == null) {
                  return _PersonTableRow(
                    person: person,
                    isLast: index == people.length - 1,
                    onEdit: () => onEditPerson(person),
                    onDelete: () => onDeletePerson(person),
                  );
                }
                return _MembersTableRow(
                  member: member,
                  isLast: index == people.length - 1,
                  onEditPermissions: () => onEditPermissions(member),
                  onToggleActive: () => onToggleActive(member),
                  onChangeRole: onChangeRole == null || member.isProtectedRole
                      ? null
                      : () => onChangeRole!(member),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerCell(String label, {required int flex}) {
    return Expanded(
      flex: flex,
      child: Text(
        label,
        style: const TextStyle(
          fontSize: Desk.smallFontSize,
          fontWeight: FontWeight.w700,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _MembersTableRow extends StatelessWidget {
  const _MembersTableRow({
    required this.member,
    required this.isLast,
    required this.onEditPermissions,
    required this.onToggleActive,
    this.onChangeRole,
  });

  final CompanyMember member;
  final bool isLast;
  final VoidCallback onEditPermissions;
  final VoidCallback onToggleActive;
  final VoidCallback? onChangeRole;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final (Color roleBg, Color roleFg) =
        _MemberCard._roleColors(scheme, member.role);
    final String displayName = _MemberCard._displayName(member);

    return Container(
      height: Desk.rowHeight,
      padding: const EdgeInsets.symmetric(horizontal: Desk.cellPadding),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5))),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: 4,
            child: Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 10,
                  backgroundColor: member.isActive
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHighest,
                  foregroundColor: member.isActive
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                  child: Text(
                    displayName.characters.first.toUpperCase(),
                    style: const TextStyle(
                      fontSize: Desk.smallFontSize,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Flexible(
                  child: Text(
                    displayName,
                    style: TextStyle(
                      fontSize: Desk.fontSize,
                      fontWeight: FontWeight.w600,
                      color: member.isActive ? null : scheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (member.email != null && member.email!.isNotEmpty) ...<Widget>[
                  const SizedBox(width: AppSpacing.s8),
                  Flexible(
                    child: Text(
                      member.email!,
                      style: TextStyle(
                        fontSize: Desk.smallFontSize,
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _Chip(
                label: MemberRole.label(member.role),
                background: roleBg,
                foreground: roleFg,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _Chip(
                label: member.isActive ? 'نشط' : 'معطّل',
                background: member.isActive
                    ? scheme.primaryContainer
                    : scheme.errorContainer,
                foreground: member.isActive
                    ? scheme.onPrimaryContainer
                    : scheme.onErrorContainer,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              member.phone ?? '—',
              style: TextStyle(
                fontSize: Desk.smallFontSize,
                color: scheme.onSurfaceVariant,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            width: 96,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                if (onChangeRole != null)
                  IconButton(
                    onPressed: onChangeRole,
                    tooltip: 'تغيير الدور',
                    iconSize: 16,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: const Icon(Icons.badge_outlined),
                  ),
                IconButton(
                  onPressed: onEditPermissions,
                  tooltip: 'الصلاحيات',
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: const Icon(Icons.tune),
                ),
                IconButton(
                  onPressed: member.isProtectedRole ? null : onToggleActive,
                  tooltip: member.isActive ? 'تعطيل' : 'تفعيل',
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: Icon(
                    member.isActive
                        ? Icons.toggle_on_outlined
                        : Icons.toggle_off_outlined,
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

// ============================================================================
// KPI row
// ============================================================================

/// صف في جدول الديسكتوب لشخص مش عضو: موظف أو مندوب.
///
/// مالوش صلاحيات ولا تفعيل من هنا (دي بتتدار من شاشة الموظفين/المناديب)،
/// بس لازم يبان: السجل موجود في القاعدة، ولو مش ظاهر مفيش طريقة توصله.
class _PersonTableRow extends StatelessWidget {
  const _PersonTableRow({
    required this.person,
    required this.isLast,
    required this.onEdit,
    required this.onDelete,
  });

  final _PersonRow person;
  final bool isLast;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isEmployee = person.employee != null;
    // الموظف اللي مالوش حساب دخول مش عضو في الشركة — الرسالة لازم تقول
    // الخطوة اللي بعده، مش تستنكر إنه مش عضو.
    final String noRoleHint = isEmployee
        ? 'مالوش حساب دخول — اعمل له حساب من كارت الموظف'
        : 'مالوش دور — مش عضو في الشركة';

    return Container(
      height: Desk.rowHeight,
      padding: const EdgeInsets.symmetric(horizontal: Desk.cellPadding),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: 4,
            child: Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 10,
                  backgroundColor: scheme.surfaceContainerHighest,
                  foregroundColor: scheme.onSurfaceVariant,
                  child: Text(
                    person.name.characters.first.toUpperCase(),
                    style: const TextStyle(
                      fontSize: Desk.smallFontSize,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Flexible(
                  child: Text(
                    person.name,
                    style: TextStyle(
                      fontSize: Desk.fontSize,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                // النوع (موظف/مندوب) مكانه هنا جنب الاسم — مش في عمود الدور.
                Flexible(
                  child: _Chip(
                    label: isEmployee ? 'موظف' : 'مندوب',
                    background: scheme.surfaceContainerHighest,
                    foreground: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              // عمود الدور للأدوار بس. الشخص ده مالوش عضوية = مالوش دور.
              child: Tooltip(
                message: noRoleHint,
                child: Text(
                  '—',
                  style: TextStyle(
                    fontSize: Desk.fontSize,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _Chip(
                label: person.isActive ? 'نشط' : 'معطّل',
                background: person.isActive
                    ? scheme.primaryContainer
                    : scheme.errorContainer,
                foreground: person.isActive
                    ? scheme.onPrimaryContainer
                    : scheme.onErrorContainer,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              person.employee?.phone ?? person.rep?.phone ?? '—',
              style: TextStyle(
                fontSize: Desk.smallFontSize,
                color: scheme.onSurfaceVariant,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            width: _kActionsColumnWidth,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                // نفس زرار إجراءات باقي جداول الديسكتوب: DeskIconButton
                // بيدّي الزرار **اسم** في شجرة الوصول. الأيقونة اللي بتتعمل
                // بالإيد كانت بتظهر في شجرة الوصول كزرار من غير اسم.
                DeskIconButton(
                  icon: Icons.edit_outlined,
                  tooltip: 'تعديل',
                  onPressed: onEdit,
                ),
                const SizedBox(width: AppSpacing.s4),
                DeskIconButton(
                  icon: Icons.delete_outline,
                  tooltip: 'حذف',
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiRow extends StatelessWidget {
  const _KpiRow({required this.people});

  /// نفس اللستة اللي بتترسم تحت: الأعضاء + المناديب + الموظفين، **بعد**
  /// إزالة التكرار. العدّاد كان بيعدّ الأعضاء بس، فالموظف اللي ماعندوش عضوية
  /// (زي «لا يوجد حساب دخول») كان ظاهر في القايمة ومش محسوب في الإجمالي —
  /// 4 صفوف و«الإجمالي 3».
  final List<_PersonRow> people;

  @override
  Widget build(BuildContext context) {
    int active = 0;
    int inactive = 0;
    for (final _PersonRow p in people) {
      if (p.isActive) {
        active++;
      } else {
        inactive++;
      }
    }

    return Row(
      children: <Widget>[
        Expanded(
          child: _KpiCard(
            icon: Icons.groups_outlined,
            color: AppColors.info,
            label: 'الإجمالي',
            value: people.length.toString(),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _KpiCard(
            icon: Icons.check_circle_outline,
            color: AppColors.tealAction,
            label: 'نشط',
            value: active.toString(),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _KpiCard(
            icon: Icons.pause_circle_outline,
            color: AppColors.brownSoft,
            label: 'معطّل',
            value: inactive.toString(),
            emphasize: inactive > 0,
          ),
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: emphasize ? color.withValues(alpha: 0.5) : scheme.outlineVariant,
          width: emphasize ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(icon, size: 14, color: color),
                ),
                const SizedBox(width: AppSpacing.s6),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s6),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: emphasize ? color : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Member card (New Layout)
// ============================================================================

class _MemberCard extends StatelessWidget {
  const _MemberCard({
    required this.member,
    required this.onEditPermissions,
    required this.onEditRestDay,
    required this.onToggleActive,
    this.onChangeRole,
  });

  final CompanyMember member;
  final VoidCallback onEditPermissions;
  final VoidCallback onEditRestDay;
  final VoidCallback onToggleActive;

  /// `null` = المستخدم مالوش حق تغيير الأدوار، أو العضو مالك.
  final VoidCallback? onChangeRole;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final String displayName = _displayName(member);
    final String? email = member.email;
    final (Color roleBg, Color roleFg) = _roleColors(scheme, member.role);

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // ---- الصف الأول: الصورة والبيانات الأساسية ----
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 20,
                  backgroundColor: member.isActive
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHighest,
                  foregroundColor: member.isActive
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                  child: Text(
                    displayName.characters.first.toUpperCase(),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              displayName,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: !member.isActive ? scheme.onSurfaceVariant : null,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (!member.isActive)
                            _Chip(
                              label: 'معطّل',
                              background: scheme.errorContainer,
                              foreground: scheme.onErrorContainer,
                            ),
                        ],
                      ),
                      if (email != null && email.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.s2),
                        Text(
                          email,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.s6),
                      Row(
                        children: <Widget>[
                          _Chip(
                            label: MemberRole.label(member.role),
                            background: roleBg,
                            foreground: roleFg,
                          ),
                          if (member.deniedCount > 0) ...[
                            const SizedBox(width: AppSpacing.s6),
                            _Chip(
                              label: '${member.deniedCount} مُلغاة',
                              background: scheme.errorContainer,
                              foreground: scheme.onErrorContainer,
                            ),
                          ],
                          const SizedBox(width: AppSpacing.s6),
                          // يوم راحة العضو: ظاهر على الكارت عشان تعرف مين
                          // ناقص امتى من غير ما تفتح كل واحد.
                          _Chip(
                            label: member.restWeekday == null
                                ? 'راحة: مفيش'
                                : 'راحة: ${kWeekdayNames[member.restWeekday] ?? '—'}',
                            background: scheme.surfaceContainerHighest,
                            foreground: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // إجراءات العضو في قايمة واحدة زي باقي الشاشات، بدل صف
                // أزرار تحت الكارت.
                RowActionsButton(
                  actions: <PageAction>[
                    PageAction(
                      icon: Icons.security,
                      label: 'الصلاحيات',
                      onSelected: onEditPermissions,
                    ),
                    PageAction(
                      icon: Icons.event_available_outlined,
                      label: 'يوم الراحة',
                      onSelected: onEditRestDay,
                    ),
                    // المالك مايتعطّلش: تريجر في القاعدة بيمنعه، فالبند كان
                    // بيوعد بحاجة السيرفر بيرفضها.
                    PageAction(
                      icon: member.isActive
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      label: member.isActive ? 'تعطيل العضو' : 'تفعيل العضو',
                      isDestructive: member.isActive,
                      isEnabled: !member.isProtectedRole,
                      onSelected: onToggleActive,
                    ),
                  ],
                ),
              ],
            ),
          ),

        ],
      ),
    );
  }

  static String _displayName(CompanyMember member) {
    final String? name = member.displayName;
    if (name != null && name.trim().isNotEmpty) return name.trim();
    final String? email = member.email;
    if (email != null && email.trim().isNotEmpty) return email.split('@').first;
    final String id = member.userId;
    return id.length > 6 ? 'مستخدم ${id.substring(id.length - 6)}' : id;
  }

  static (Color, Color) _roleColors(ColorScheme scheme, String role) {
    switch (role) {
      case MemberRole.owner:
        return (const Color(0xFFF57F17).withValues(alpha: 0.15), const Color(0xFFF57F17));
      case MemberRole.admin:
        return (DeskColors.invoice.withValues(alpha: 0.15), DeskColors.invoice);
      case MemberRole.manager:
        return (AppColors.infoDeep.withValues(alpha: 0.15), AppColors.infoDeep);
      case MemberRole.cashier:
        return (AppColors.tealAction.withValues(alpha: 0.15), AppColors.tealAction);
      case MemberRole.inventoryClerk:
        return (AppColors.textBrown.withValues(alpha: 0.15), AppColors.textBrown);
      default:
        return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
    }
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.background, required this.foreground});
  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(color: foreground, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// صف واحد في لستة «الأعضاء» الموحّدة.
class _PersonRow {
  const _PersonRow.member(CompanyMember this.member)
      : employee = null,
        rep = null;
  const _PersonRow.employee(Employee this.employee)
      : member = null,
        rep = null;
  const _PersonRow.rep(SalesRep this.rep)
      : member = null,
        employee = null;

  final CompanyMember? member;
  final Employee? employee;
  final SalesRep? rep;

  String get name =>
      member?.displayName ??
      employee?.fullName ??
      rep?.fullName ??
      'بدون اسم';

  String get subtitle {
    final Employee? e = employee;
    if (e != null) {
      final String? position = e.position;
      if (position != null && position.trim().isNotEmpty) return position;
      return e.phone ?? 'موظف';
    }
    final SalesRep? r = rep;
    if (r != null) {
      final String region = r.region?.trim() ?? '';
      return region.isEmpty ? r.branchName : '${r.branchName} · $region';
    }
    return member?.email ?? '';
  }

  String get typeLabel {
    if (member != null) return MemberRole.label(member!.role);
    if (employee != null) return 'موظف';
    return 'مندوب';
  }

  int? get restWeekday => member?.restWeekday;

  bool get isActive =>
      member?.isActive ?? employee?.isActive ?? rep?.isActive ?? false;
}

/// كارت مختصر للموظف/المندوب في اللستة الموحّدة (الأعضاء ليهم كارتهم).
class _PersonCard extends StatelessWidget {
  const _PersonCard({required this.person});

  final _PersonRow person;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int? rest = person.restWeekday;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: <Widget>[
          CircleAvatar(
            radius: 20,
            backgroundColor: scheme.surfaceContainerHighest,
            foregroundColor: scheme.onSurfaceVariant,
            child: Text(
              person.name.characters.first.toUpperCase(),
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: AppSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  person.name,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.s2),
                Text(
                  person.subtitle,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.s6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    _Chip(
                      label: person.typeLabel,
                      background: scheme.surfaceContainerHighest,
                      foreground: scheme.onSurfaceVariant,
                    ),
                    _Chip(
                      label: rest == null
                          ? 'راحة: مفيش'
                          : 'راحة: ${kWeekdayNames[rest] ?? '—'}',
                      background: scheme.surfaceContainerHighest,
                      foreground: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
