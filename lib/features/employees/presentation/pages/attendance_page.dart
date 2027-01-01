// lib/features/employees/presentation/pages/attendance_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

// ✅ [تم الحذف]: import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../domain/entities/attendance_record.dart';
import '../../domain/entities/employee.dart';
import '../../domain/repositories/attendance_repository.dart';
import '../providers/attendance_providers.dart';
import '../providers/employee_providers.dart';
import '../widgets/attendance_status_sheet.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/utils/server_error_message.dart';

class AttendancePage extends ConsumerStatefulWidget {
  const AttendancePage({super.key, this.embedded = false});

  /// متضمّنة جوّه تابات «الفريق»: الهيدر والتنقّل بيتعملوا في صفحة الفريق،
  /// فالصفحة هنا مابترسمش شل ولا هيدر تاني (زي «السلف» و«الرواتب»).
  final bool embedded;

  @override
  ConsumerState<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends ConsumerState<AttendancePage> {
  /// فلتر اسم الموظف (جوه التاب).
  final TextEditingController _employeeFilter = TextEditingController();

  /// فلتر الحالة: all / present / late / leave / absent / none.
  String _statusFilter = 'all';

  @override
  void dispose() {
    _employeeFilter.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final DateTime current = ref.read(attendanceDateProvider);
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      helpText: 'اختر تاريخ الحضور',
    );
    if (picked != null) {
      ref.read(attendanceDateProvider.notifier).setDate(picked);
    }
  }

  /// تسجيل/تعديل/إلغاء حضور موظف واحد.
  ///
  /// قبل كده كان `ref.read(...).upsert(...)` من غير `await` ولا `try/catch`،
  /// فأي خطأ كان بيتبلع في صمت: مفيش توست ومفيش تغيير، والمستخدم يفتكر إنه
  /// سجّل. والحضور بيدخل الرواتب، فالصمت هنا غلط.
  ///
  /// دوسة على الحالة النشطة تشيل التسجيل (إلغاء فردي).
  /// تسجيل وقت الانصراف على السجل الموجود.
  Future<void> _setCheckOut(Employee employee, AttendanceRecord record) async {
    final AttendanceNotifier notifier = ref.read(attendanceProvider.notifier);
    try {
      await notifier.upsert(
        employeeId: employee.id,
        status: record.status,
        checkInTime: record.checkInTime,
        checkOutTime: DateTime.now(),
      );
      _snack('انصراف: ${employee.fullName}');
    } on Object {
      _snack('مش اتسجل. حاول تاني.');
    }
  }

  /// شيت التسجيل: الحالة + الأوقات.
  Future<void> _openStatusSheet(
    Employee employee,
    AttendanceRecord? record,
  ) async {
    final DateTime date = ref.read(attendanceDateProvider);
    final AttendanceSheetResult? result = await showAttendanceStatusSheet(
      context: context,
      employee: employee,
      record: record,
      date: date,
    );
    if (result == null || !mounted) return;

    try {
      await ref.read(attendanceProvider.notifier).upsert(
            employeeId: employee.id,
            status: result.status,
            checkInTime: result.checkInTime,
            checkOutTime: result.checkOutTime,
            overtimeHours: result.overtimeHours,
          );
      _snack('${result.status.label}: ${employee.fullName}');
    } on Object {
      _snack('مش اتسجل. حاول تاني.');
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    showAppMessage(context, message);
  }

  Future<void> _markAllPresent(List<Employee> employees) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('تحضير الباقي (${employees.length})'),
        content: const Text('هيتسجل حضور بالوقت الحالي لللي لسه مالوش تسجيل.'),
        actions: <Widget>[
          AppButton(
            label: 'إلغاء',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          AppButton(
            label: 'تأكيد',
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    final notifier = ref.read(attendanceProvider.notifier);
    int success = 0;
    int failed = 0;

    for (final Employee e in employees) {
      try {
        await notifier.upsert(
          employeeId: e.id,
          status: AttendanceStatus.present,
          checkInTime: DateTime.now(),
        );
        success++;
      } on Object {
        failed++;
      }
    }

    if (!mounted) return;
    if (failed == 0) {
      showAppMessage(context, 'تم تحضير $success موظف.');
    } else {
      showAppError(context, 'تم تحضير $success، وفشل $failed.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final DateTime selectedDate = ref.watch(attendanceDateProvider);
    // يوم الراحة الأسبوعي للشركة: اليوم ده مش غياب.
    final bool restDay =
        isRestWeekday(selectedDate, ref.watch(restWeekdayProvider));
    final AsyncValue<List<AttendanceRecord>> attendanceAsync =
        ref.watch(attendanceProvider);
    final AsyncValue<List<Employee>> employeesAsync =
        ref.watch(employeesProvider);

    final bool isLoading =
        attendanceAsync.isLoading || employeesAsync.isLoading;
    final Object? error = attendanceAsync.error ?? employeesAsync.error;

    final bool desk = !widget.embedded && isDeskLayout(context);
    return AppShell(
      hideAppBar: desk || widget.embedded,
      // جوه تاب في صفحة الفريق: الصفحة الأم عندها الشل والتنقّل، فلو رسمنا
      // تنقّل هنا كمان بيطلع مرتين جنب بعض.
      includeNavigation: !widget.embedded,
      constrainContentWidth: !desk,
      applyHorizontalPadding: !desk,
      appBar: desk || widget.embedded
          ? null
          : AppBar(
              title: const Text('سجل الحضور'),
              leading: BackButton(
                onPressed: () => context.goNamed(AppRouter.employeesName),
              ),
            ),
      body: PullToRefresh(
        onRefresh: () async {
          await ref.read(attendanceProvider.notifier).refresh();
        },
        child: Builder(
        builder: (BuildContext context) {
          if (isLoading) return const AppLoader();

          if (error != null) {
            return AppErrorView(
              title: 'تعذّر تحميل الحضور',
              message: error is AttendanceException
                  ? _failureMessage(error.type)
                  : (serverMessageOf(error) ?? 'حدث خطأ غير متوقع.'),
              retryLabel: 'إعادة المحاولة',
              onRetry: () {
                ref.invalidate(attendanceProvider);
                ref.invalidate(employeesProvider);
              },
            );
          }

          final List<AttendanceRecord> records =
              attendanceAsync.valueOrNull ?? const <AttendanceRecord>[];
          final List<Employee> employees = (employeesAsync.valueOrNull ??
                  const <Employee>[])
              .where((Employee e) => e.isActive)
              .toList(growable: false);

          // ساعة بداية العمل من إعدادات الشركة — منها بيتحسب التأخير.
          final int absentCount = records
              .where((r) => r.status == AttendanceStatus.absent)
              .length;

          final int? workStartMinutes =
              ref.watch(companySettingsProvider).valueOrNull?.workStartMinutes;

          // تحويل السجلات إلى خريطة لسهولة الوصول
          final Map<String, AttendanceRecord> recordMap = {
            for (final r in records) r.employeeId: r,
          };

          // «تحضير الباقي»: اللي لسه مالوش سجل بس — اللي متسجل مايتغيّرش.
          final List<Employee> unrecorded = employees
              .where((Employee e) => recordMap[e.id] == null)
              .toList(growable: false);

          // فلتر الموظف/الحالة على القايمة بس: ملخص اليوم فوق بيفضل لكل
          // الموظفين، عشان أرقام اليوم ماتتغيّرش لمجرد إنك بتدوّر على واحد.
          final String nameQuery = _employeeFilter.text.trim();
          final List<Employee> visible = employees.where((Employee e) {
            if (nameQuery.isNotEmpty && !e.fullName.contains(nameQuery)) {
              return false;
            }
            final AttendanceRecord? rec = recordMap[e.id];
            switch (_statusFilter) {
              case 'all':
                return true;
              case 'none':
                return rec == null;
              default:
                return rec?.status.dbValue == _statusFilter;
            }
          }).toList(growable: false);


          // الويندوز: شريط فيه العنوان والتاريخ وزر «تحضير الجميع» (الـFAB
          // بيتخفي مع الـAppBar)، وكروت الموظفين في شبكة عمودين.
          if (desk) {
            // نفس عدّادات الموبايل: «غائب» محسوب جوه _KpiRow (الكل −
            // حاضر − متأخر − إجازة)، فالواجهتين بيجمعوا للكل.
            final int presentCount = records
                .where((r) => r.status == AttendanceStatus.present)
                .length;
            final int lateCount = records
                .where((r) => r.status == AttendanceStatus.late)
                .length;
            final int leaveCount = records
                .where((r) => r.status == AttendanceStatus.leave)
                .length;
            final int absentCount = records
                .where((r) => r.status == AttendanceStatus.absent)
                .length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: Row(
                    children: <Widget>[
                      Text(
                        'سجل الحضور',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: AppSpacing.s16),
                      SizedBox(
                        width: 260,
                        child: _DateSelectorCard(
                          date: selectedDate,
                          onTap: _pickDate,
                        ),
                      ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: unrecorded.isEmpty
                            ? null
                            : () => _markAllPresent(unrecorded),
                        icon: const Icon(Icons.done_all, size: 18),
                        label: Text('تحضير الباقي (${unrecorded.length})'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: _KpiRow(
                    total: employees.length,
                    present: presentCount,
                    late: lateCount,
                    leave: leaveCount,
                    absent: absentCount,
                    restDay: restDay,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s10),
                  child: _AttendanceFilters(
                    controller: _employeeFilter,
                    status: _statusFilter,
                    onQueryChanged: (_) => setState(() {}),
                    onStatusChanged: (String value) =>
                        setState(() => _statusFilter = value),
                  ),
                ),
                Expanded(
                  child: visible.isEmpty
                      ? AppEmptyView(
                          icon: employees.isEmpty
                              ? Icons.people_outline
                              : Icons.filter_alt_off_outlined,
                          title: employees.isEmpty
                              ? 'لا يوجد موظفون'
                              : 'مفيش نتايج',
                          message: employees.isEmpty
                              ? 'قم بإضافة موظفين أولاً من صفحة الفريق.'
                              : 'مفيش موظف مطابق للفلتر.',
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                          children: <Widget>[
                            LayoutBuilder(
                              builder:
                                  (BuildContext context, BoxConstraints c) {
                                final int columns = c.maxWidth >= 900 ? 2 : 1;
                                const double gap = 10;
                                final double width =
                                    (c.maxWidth - gap * (columns - 1)) /
                                        columns;
                                return Wrap(
                                  spacing: gap,
                                  runSpacing: gap,
                                  children: <Widget>[
                                    for (final Employee emp in visible)
                                      SizedBox(
                                        width: width,
                                        child: _AttendanceCard(
                                          employee: emp,
                                          record: recordMap[emp.id],
                                          workStartMinutes: workStartMinutes,
                                          onTap: () => _openStatusSheet(
                                              emp, recordMap[emp.id]),
                                          onCheckOut: recordMap[emp.id] == null
                                              ? null
                                              : () => _setCheckOut(emp,
                                                  recordMap[emp.id]!),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // ---- Date Selector ----
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 12),
                child: _DateSelectorCard(
                  date: selectedDate,
                  onTap: _pickDate,
                ),
              ),

              // ---- KPI ----
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _KpiRow(
                  total: employees.length,
                  present: records
                      .where((r) => r.status == AttendanceStatus.present)
                      .length,
                  late: records
                      .where((r) => r.status == AttendanceStatus.late)
                      .length,
                  leave: records
                      .where((r) => r.status == AttendanceStatus.leave)
                      .length,
                  absent: absentCount,
                  restDay: restDay,
                ),
              ),

              // ---- فلاتر الموظف/الحالة ----
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s10),
                child: _AttendanceFilters(
                  controller: _employeeFilter,
                  status: _statusFilter,
                  onQueryChanged: (_) => setState(() {}),
                  onStatusChanged: (String value) =>
                      setState(() => _statusFilter = value),
                ),
              ),

              // صف الفلتر: الإجراء الأساسي فوق القايمة، مفيش زرار عائم.
              Row(
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: unrecorded.isEmpty
                        ? null
                        : () => _markAllPresent(unrecorded),
                    icon: const Icon(Icons.done_all, size: 18),
                    label: Text('تحضير الباقي (${unrecorded.length})'),
                  ),
                ],
              ),

              // ---- List ----
              Expanded(
                child: visible.isEmpty
                    ? AppEmptyView(
                        icon: employees.isEmpty
                            ? Icons.people_outline
                            : Icons.filter_alt_off_outlined,
                        title:
                            employees.isEmpty ? 'لا يوجد موظفون' : 'مفيش نتايج',
                        message: employees.isEmpty
                            ? 'قم بإضافة موظفين أولاً من صفحة الفريق.'
                            : 'مفيش موظف مطابق للفلتر.',
                      )
                    : ListView.separated(physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 20),
                        itemCount: visible.length,
                        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.s8),
                        itemBuilder: (BuildContext _, int i) {
                          final Employee emp = visible[i];
                          final AttendanceRecord? record = recordMap[emp.id];
                          return _AttendanceCard(
                            employee: emp,
                            record: record,
                            workStartMinutes: workStartMinutes,
                            onTap: () => _openStatusSheet(emp, record),
                            onCheckOut: record == null
                                ? null
                                : () => _setCheckOut(emp, record),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      ),
    );
  }
}

// ============================================================================
// Date Selector
// ============================================================================

class _DateSelectorCard extends StatelessWidget {
  const _DateSelectorCard({required this.date, required this.onTap});

  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String formattedDate =
        DateFormat('EEEE, d MMMM yyyy', 'ar').format(date);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.calendar_today_outlined, color: scheme.primary),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Text(
                formattedDate,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Icon(Icons.arrow_drop_down, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// KPI Row
// ============================================================================

class _KpiRow extends StatelessWidget {
  const _KpiRow({
    required this.total,
    required this.present,
    required this.late,
    required this.leave,
    required this.absent,
    this.restDay = false,
  });

  final int total;
  final int present;
  final int late;
  final int leave;

  /// الغياب **المثبّت** بس (سجلات بحالة «غائب»). الموظف اللي لسه مالوش
  /// سجل مش غايب — الشاشة بتقول عليه «مش متسجل».
  final int absent;

  /// النهاردة يوم الراحة الأسبوعي للشركة: اللي مالوش سجل **راحة** مش غايب.
  final bool restDay;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 2, bottom: 6),
          child: Text(
            'الموظفون: $total',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (restDay)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 2, bottom: 8),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.beach_access_outlined,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.s6),
                Expanded(
                  child: Text(
                    'يوم راحة أسبوعي — الغياب مش بيتحسب النهاردة.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiCard(
                icon: Icons.check_circle_outline,
                label: 'حاضر',
                value: present.toString(),
                color: DeskColors.success,
              ),
            ),
            const SizedBox(width: AppSpacing.s6),
            Expanded(
              child: _KpiCard(
                icon: Icons.schedule_outlined,
                label: 'متأخر',
                value: late.toString(),
                color: AppColors.warningFgStrong,
              ),
            ),
            const SizedBox(width: AppSpacing.s6),
            Expanded(
              child: _KpiCard(
                icon: Icons.beach_access_outlined,
                label: 'إجازة',
                value: leave.toString(),
                color: AppColors.info,
              ),
            ),
            const SizedBox(width: AppSpacing.s6),
            Expanded(
              child: _KpiCard(
                icon: restDay
                    ? Icons.beach_access_outlined
                    : Icons.cancel_outlined,
                label: restDay ? 'راحة' : 'غائب',
                value: absent.toString(),
                color: restDay
                    ? AppColors.meta
                    : DeskColors.danger,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 20, color: color),
            const SizedBox(height: AppSpacing.s4),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Attendance Card
// ============================================================================

class _AttendanceCard extends StatelessWidget {
  const _AttendanceCard({
    required this.employee,
    required this.record,
    required this.onTap,
    this.workStartMinutes,
    this.onCheckOut,
  });

  final Employee employee;
  final AttendanceRecord? record;

  /// فتح شيت التسجيل (الحالة + الأوقات).
  final VoidCallback onTap;

  /// دقايق بداية العمل من أول اليوم — `null` لو الإعدادات لسه بتتحمل.
  final int? workStartMinutes;

  /// `null` = مفيش سجل، فمفيش انصراف يتسجل.
  final VoidCallback? onCheckOut;

  AttendanceStatus? get _status => record?.status;

  Color _color(BuildContext context, AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return AppColors.success;
      case AttendanceStatus.absent:
        return AppColors.danger;
      case AttendanceStatus.late:
        return AppColors.warning;
      case AttendanceStatus.leave:
        return AppColors.info;
    }
  }

  /// دقايق التأخير = وقت الحضور − بداية العمل. **تقرير بس، مفيش خصم.**
  int? get _lateMinutes {
    final DateTime? checkIn = record?.checkInTime;
    final int? start = workStartMinutes;
    if (checkIn == null || start == null) return null;
    final int diff = checkIn.hour * 60 + checkIn.minute - start;
    return diff > 0 ? diff : null;
  }

  String _time(DateTime? value) => value == null
      ? '—'
      : '${value.hour.toString().padLeft(2, '0')}:'
          '${value.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AttendanceStatus? status = _status;
    final int? late = _lateMinutes;

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.r12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s10,
            vertical: AppSpacing.s8,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.r12),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: <Widget>[
              CircleAvatar(
                radius: AppSpacing.s14,
                backgroundColor: scheme.surfaceContainerHighest,
                foregroundColor: scheme.onSurfaceVariant,
                child: Text(
                  employee.fullName.trim().isEmpty
                      ? '؟'
                      : employee.fullName.characters.first,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            employee.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s6),
                        _statusChip(context, status),
                      ],
                    ),
                    if (employee.position != null)
                      Text(
                        'الوظيفة: ${employee.position}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: AppFontSize.f10_5,
                          color: AppColors.meta,
                        ),
                      ),
                  ],
                ),
              ),
              // الأوقات: LTR عشان الأرقام تتقري صح.
              if (status == AttendanceStatus.present ||
                  status == AttendanceStatus.late) ...<Widget>[
                const SizedBox(width: AppSpacing.s6),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _timeLine('حضور', _time(record?.checkInTime),
                          late == null ? AppColors.ink : AppColors.danger),
                      _timeLine('انصراف', _time(record?.checkOutTime),
                          AppColors.ink),
                    ],
                  ),
                ),
              ],
              if (onCheckOut != null && record?.checkOutTime == null)
                IconButton(
                  onPressed: onCheckOut,
                  tooltip: 'تسجيل انصراف',
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: const Icon(Icons.logout, size: AppSpacing.s18),
                )
              else if (status == null)
                TextButton(
                  onPressed: onTap,
                  child: const Text('تسجيل'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusChip(BuildContext context, AttendanceStatus? status) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color color = status == null
        ? scheme.onSurfaceVariant
        : _color(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s8,
        vertical: AppSpacing.s2,
      ),
      decoration: BoxDecoration(
        color: status == null
            ? scheme.surfaceContainerHighest
            : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.r8),
      ),
      child: Text(
        status?.label ?? 'مش متسجل',
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _timeLine(String label, String value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(label,
            style: const TextStyle(fontSize: AppFontSize.f9_5, color: AppColors.meta)),
        const SizedBox(width: AppSpacing.s3),
        Text(
          value,
          style: TextStyle(
            fontSize: AppFontSize.f10_5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// فلاتر الموظف/الحالة
// ============================================================================

class _AttendanceFilters extends StatelessWidget {
  const _AttendanceFilters({
    required this.controller,
    required this.status,
    required this.onStatusChanged,
    required this.onQueryChanged,
  });

  final TextEditingController controller;
  final String status;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<String> onQueryChanged;

  /// (مفتاح الفلتر، اللي بيظهر على الشيب).
  static const List<(String, String)> _options = <(String, String)>[
    ('all', 'الكل'),
    ('present', 'حاضر'),
    ('late', 'متأخر'),
    ('leave', 'إجازة'),
    ('absent', 'غائب'),
    ('none', 'مش متسجل'),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onQueryChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              hintText: 'ابحث باسم الموظف',
              prefixIcon: const Icon(Icons.search, size: AppSpacing.s18),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.r8),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          flex: 2,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                for (final (String key, String label) in _options)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.s4,
                    ),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: status == key,
                      onSelected: (_) => onStatusChanged(key),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// Localization
// ============================================================================

String _failureMessage(AttendanceFailureType type) => switch (type) {
      AttendanceFailureType.network =>
        'تعذّر الاتصال بالخادم. تحقق من اتصالك.',
      AttendanceFailureType.unauthorized =>
        'لا تملك صلاحية إدارة الحضور.',
      AttendanceFailureType.notFound => 'السجل غير موجود.',
      AttendanceFailureType.invalidInput => 'تحقق من البيانات المدخلة.',
      AttendanceFailureType.invalidResponse =>
        'تعذّر قراءة البيانات من الخادم.',
      AttendanceFailureType.unknown => 'حدث خطأ غير متوقع. حاول مرة أخرى.',
    };
