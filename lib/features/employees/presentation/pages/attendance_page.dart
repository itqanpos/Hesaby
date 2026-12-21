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
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../../../shared/widgets/app_feedback.dart';

class AttendancePage extends ConsumerStatefulWidget {
  const AttendancePage({super.key});

  @override
  ConsumerState<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends ConsumerState<AttendancePage> {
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
  Future<void> _setStatus(
    Employee employee,
    AttendanceRecord? current,
    AttendanceStatus status,
  ) async {
    final AttendanceNotifier notifier = ref.read(attendanceProvider.notifier);
    try {
      if (current != null && current.status == status) {
        await notifier.delete(current.id);
        _snack('اتشال تسجيل ${employee.fullName}');
        return;
      }
      await notifier.upsert(employeeId: employee.id, status: status);
      _snack('${status.label}: ${employee.fullName}');
    } on AttendanceException catch (error) {
      _snack('مش اتسجل: ${error.cause ?? error.type.name}');
    } on Object catch (error) {
      // مؤقت: بنعرض السبب نفسه لحد ما نعرف الخطأ الحقيقي.
      _snack('مش اتسجل: $error');
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _markAllPresent(List<Employee> employees) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('تحضير الجميع'),
        content: const Text('هل تريد تسجيل حضور جميع الموظفين النشطين لهذا اليوم؟'),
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
        );
        success++;
      } on Object {
        failed++;
      }
    }

    if (!mounted) return;
    if (failed == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تحضير $success موظف.')),
      );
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

    final bool desk = isDeskLayout(context);
    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      applyHorizontalPadding: !desk,
      appBar: desk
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
                  : 'حدث خطأ غير متوقع.',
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

          // تحويل السجلات إلى خريطة لسهولة الوصول
          final Map<String, AttendanceRecord> recordMap = {
            for (final r in records) r.employeeId: r,
          };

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
                        onPressed: employees.isEmpty
                            ? null
                            : () => _markAllPresent(employees),
                        icon: const Icon(Icons.done_all, size: 18),
                        label: const Text('تحضير الجميع'),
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
                    restDay: restDay,
                  ),
                ),
                Expanded(
                  child: employees.isEmpty
                      ? const AppEmptyView(
                          icon: Icons.people_outline,
                          title: 'لا يوجد موظفون',
                          message: 'قم بإضافة موظفين أولاً من صفحة الفريق.',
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
                                    for (final Employee emp in employees)
                                      SizedBox(
                                        width: width,
                                        child: _AttendanceCard(
                                          employee: emp,
                                          record: recordMap[emp.id],
                                          onStatusChanged:
                                              (AttendanceStatus status) =>
                                                  _setStatus(
                                                    emp,
                                                    recordMap[emp.id],
                                                    status,
                                                  ),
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
                  restDay: restDay,
                ),
              ),

              // صف الفلتر: الإجراء الأساسي فوق القايمة، مفيش زرار عائم.
              Row(
                children: <Widget>[
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: employees.isEmpty
                        ? null
                        : () => _markAllPresent(employees),
                    icon: const Icon(Icons.done_all, size: 18),
                    label: const Text('تحضير الجميع'),
                  ),
                ],
              ),

              // ---- List ----
              Expanded(
                child: employees.isEmpty
                    ? const AppEmptyView(
                        icon: Icons.people_outline,
                        title: 'لا يوجد موظفون',
                        message: 'قم بإضافة موظفين أولاً من صفحة الفريق.',
                      )
                    : ListView.separated(physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 20),
                        itemCount: employees.length,
                        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.s8),
                        itemBuilder: (BuildContext _, int i) {
                          final Employee emp = employees[i];
                          final AttendanceRecord? record = recordMap[emp.id];
                          return _AttendanceCard(
                            employee: emp,
                            record: record,
                            onStatusChanged: (AttendanceStatus status) =>
                                _setStatus(emp, record, status),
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
    this.restDay = false,
  });

  final int total;
  final int present;
  final int late;
  final int leave;

  /// النهاردة يوم الراحة الأسبوعي للشركة: اللي مالوش سجل **راحة** مش غايب.
  final bool restDay;

  /// «غائب» هنا = كل اللي مش حاضر ولا متأخر ولا إجازة — **بما فيهم الموظف
  /// اللي مالوش سجل خالص في اليوم**. قبل كده كان بيعدّ `status == absent`
  /// بس، فالموظف من غير سجل مكانش بيتحسب في أي خانة والشريط ماكانش بيجمع
  /// للعدد الكلي (4 موظفين · حاضر 1 · غائب 0).
  int get absent {
    final int rest = total - present - late - leave;
    return rest < 0 ? 0 : rest;
  }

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
                color: const Color(0xFF2E7D32),
              ),
            ),
            const SizedBox(width: AppSpacing.s6),
            Expanded(
              child: _KpiCard(
                icon: Icons.schedule_outlined,
                label: 'متأخر',
                value: late.toString(),
                color: const Color(0xFFE65100),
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
                    : const Color(0xFFC62828),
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
    required this.onStatusChanged,
  });

  final Employee employee;
  final AttendanceRecord? record;
  final ValueChanged<AttendanceStatus> onStatusChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AttendanceStatus? current = record?.status;

    Color getColor(AttendanceStatus status) {
      switch (status) {
        case AttendanceStatus.present:
          return const Color(0xFF2E7D32);
        case AttendanceStatus.absent:
          return const Color(0xFFC62828);
        case AttendanceStatus.late:
          return const Color(0xFFE65100);
        case AttendanceStatus.leave:
          return AppColors.info;
      }
    }

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 18,
                  backgroundColor: scheme.primaryContainer,
                  foregroundColor: scheme.onPrimaryContainer,
                  child: Text(
                    employee.fullName.trim().isEmpty
                        ? '؟'
                        : employee.fullName.characters.first.toUpperCase(),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        employee.fullName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (employee.position != null)
                        Text(
                          employee.position!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (current != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: getColor(current).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      current.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: getColor(current),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            // أزرار الحضور
            Row(
              children: AttendanceStatus.values.map((status) {
                final bool isSelected = current == status;
                final Color color = getColor(status);
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: InkWell(
                      onTap: () => onStatusChanged(status),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? color.withValues(alpha: 0.15)
                              : scheme.surfaceContainerHighest,
                          border: Border.all(
                            color: isSelected ? color : Colors.transparent,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          children: <Widget>[
                            Icon(
                              _getIcon(status),
                              size: 18,
                              color: isSelected ? color : scheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: AppSpacing.s4),
                            Text(
                              status.label,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isSelected ? color : scheme.onSurfaceVariant,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getIcon(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return Icons.check;
      case AttendanceStatus.absent:
        return Icons.close;
      case AttendanceStatus.late:
        return Icons.access_time;
      case AttendanceStatus.leave:
        return Icons.beach_access;
    }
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
