// lib/features/employees/presentation/providers/payroll_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/invalidation/data_invalidation.dart';
import '../../../../core/network/supabase_client_provider.dart';


import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/datasources/employee_payroll_remote_datasource.dart';
import '../../data/repositories/employee_advance_repository_impl.dart';
import '../../data/repositories/employee_salary_repository_impl.dart';
import '../../domain/entities/employee_advance.dart';
import '../../domain/entities/payroll_totals.dart';
import '../../domain/entities/employee_salary.dart';
import '../../domain/payroll_calculator.dart';
import '../../domain/repositories/employee_advance_repository.dart';
import '../../domain/repositories/employee_salary_repository.dart';
import '../../../../core/utils/post_commit.dart';

// ---------------------------------------------------------------------------
// Repositories
// ---------------------------------------------------------------------------

final Provider<EmployeeAdvanceRepository> advanceRepositoryProvider =
    Provider<EmployeeAdvanceRepository>((ref) {
  return EmployeeAdvanceRepositoryImpl(
    EmployeePayrollRemoteDataSource(ref.watch(supabaseClientProvider)),
  );
});

/// Supabase access for payroll inputs (attendance + company settings).
final Provider<EmployeePayrollRemoteDataSource>
    employeePayrollRemoteDataSourceProvider =
    Provider<EmployeePayrollRemoteDataSource>(
  (Ref ref) =>
      EmployeePayrollRemoteDataSource(ref.watch(supabaseClientProvider)),
);

final Provider<EmployeeSalaryRepository> salaryRepositoryProvider =
    Provider<EmployeeSalaryRepository>((ref) {
  return EmployeeSalaryRepositoryImpl(
    EmployeePayrollRemoteDataSource(ref.watch(supabaseClientProvider)),
  );
});

// ---------------------------------------------------------------------------
// Advances — filter & list
// ---------------------------------------------------------------------------

/// When true, the advances list shows only those with `status != deducted`.
class OnlyOpenAdvancesNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void toggle() => state = !state;
  void setValue(bool value) => state = value;
}

final NotifierProvider<OnlyOpenAdvancesNotifier, bool>
    onlyOpenAdvancesProvider =
    NotifierProvider<OnlyOpenAdvancesNotifier, bool>(
  OnlyOpenAdvancesNotifier.new,
);

class AdvancesNotifier extends AsyncNotifier<List<EmployeeAdvance>> {
  @override
  Future<List<EmployeeAdvance>> build() async {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    final bool onlyOpen = ref.watch(onlyOpenAdvancesProvider);

    if (companyId == null) return const <EmployeeAdvance>[];

    return ref.read(advanceRepositoryProvider).listAdvances(
          companyId: companyId,
          onlyOpen: onlyOpen,
        );
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    ref.invalidate(advancesTotalsProvider);
    await future;
  }

  Future<EmployeeAdvance> create({
    required String employeeId,
    required double amount,
    required DateTime advanceDate,
    String? reason,
    String? notes,
  }) async {
    final String companyId = _requireCompanyId();
    final EmployeeAdvance created =
        await ref.read(advanceRepositoryProvider).createAdvance(
              companyId: companyId,
              employeeId: employeeId,
              amount: amount,
              advanceDate: advanceDate,
              reason: reason,
              notes: notes,
            );
    DataInvalidation.afterPayrollFromNotifier(ref);
    await PostCommit.run('تحديث قايمة السلف', refresh);
    return created;
  }

  Future<void> delete(String advanceId) async {
    await ref.read(advanceRepositoryProvider).deleteAdvance(advanceId);
    DataInvalidation.afterPayrollFromNotifier(ref);
    await PostCommit.run('تحديث قايمة السلف', refresh);
  }

  String _requireCompanyId() {
    final CompanyContextState ctx = ref.read(companyContextProvider);
    final String? id = ctx.currentCompany?.id;
    if (id == null) {
      throw const AdvanceException(
        type: AdvanceFailureType.unauthorized,
        cause: 'No company selected.',
      );
    }
    return id;
  }
}

final AsyncNotifierProvider<AdvancesNotifier, List<EmployeeAdvance>>
    advancesProvider =
    AsyncNotifierProvider<AdvancesNotifier, List<EmployeeAdvance>>(
  AdvancesNotifier.new,
);

/// إجماليات السلف من السيرفر.
///
/// الأرقام دي مش مجموع الصفوف المحمّلة: الشاشة بتحمّل 200 سلفة بس، فمجموعها
/// بيبقى ناقص عند أي عميل عدّى الحد. الرقم هنا على كل صفوف الشركة، ومش بيتأثر
/// بفلتر «غير مخصومة» لأن الكارت بيوصف الكل.
final FutureProvider<AdvancesTotals> advancesTotalsProvider =
    FutureProvider<AdvancesTotals>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) return AdvancesTotals.empty;
  return ref.read(advanceRepositoryProvider).advancesTotals(
        companyId: companyId,
      );
});

// ---------------------------------------------------------------------------
// Salaries — month selection & list
// ---------------------------------------------------------------------------

/// Currently selected month (first day of month).
class SalaryMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final DateTime now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  void setMonth(DateTime month) {
    state = DateTime(month.year, month.month, 1);
  }

  void previous() {
    state = DateTime(state.year, state.month - 1, 1);
  }

  void next() {
    state = DateTime(state.year, state.month + 1, 1);
  }
}

final NotifierProvider<SalaryMonthNotifier, DateTime>
    salaryMonthProvider =
    NotifierProvider<SalaryMonthNotifier, DateTime>(
  SalaryMonthNotifier.new,
);

class SalariesNotifier extends AsyncNotifier<List<EmployeeSalary>> {
  @override
  Future<List<EmployeeSalary>> build() async {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    final DateTime month = ref.watch(salaryMonthProvider);

    if (companyId == null) return const <EmployeeSalary>[];

    return ref.read(salaryRepositoryProvider).listSalaries(
          companyId: companyId,
          monthStart: month,
        );
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    ref.invalidate(payrollTotalsProvider);
    await future;
  }

  Future<EmployeeSalary> create({
    required String employeeId,
    required DateTime salaryMonth,
    required double baseAmount,
    double bonuses = 0,
    double deductions = 0,
    double advancesDeducted = 0,
    double overtimeHours = 0,
    double overtimeAmount = 0,
    double absenceDays = 0,
    double absenceDeduction = 0,
    double paidLeaveDays = 0,
    double unpaidLeaveDays = 0,
    double unpaidLeaveDeduction = 0,
    int lateMinutes = 0,
    double dayRate = 0,
    String paymentMethod = 'cash',
    DateTime? paidAt,
    String? notes,
  }) async {
    final String companyId = _requireCompanyId();
    final EmployeeSalary created =
        await ref.read(salaryRepositoryProvider).createSalary(
              companyId: companyId,
              employeeId: employeeId,
              salaryMonth: salaryMonth,
              baseAmount: baseAmount,
              bonuses: bonuses,
              deductions: deductions,
              advancesDeducted: advancesDeducted,
              overtimeHours: overtimeHours,
              overtimeAmount: overtimeAmount,
              absenceDays: absenceDays,
              absenceDeduction: absenceDeduction,
              paidLeaveDays: paidLeaveDays,
              unpaidLeaveDays: unpaidLeaveDays,
              unpaidLeaveDeduction: unpaidLeaveDeduction,
              lateMinutes: lateMinutes,
              dayRate: dayRate,
              paymentMethod: paymentMethod,
              paidAt: paidAt,
              notes: notes,
            );
    if (paidAt != null) {
      // Trigger posted a cash movement AND reduced the employee's open
      // advances (by `advancesDeducted`).
      DataInvalidation.afterCashMovementFromNotifier(ref);
      ref.invalidate(advancesProvider);
    }
    await PostCommit.run('تحديث قايمة المرتبات', refresh);
    return created;
  }

  Future<EmployeeSalary> updateSalary({
    required String salaryId,
    required double baseAmount,
    required double bonuses,
    required double deductions,
    required double advancesDeducted,
    double overtimeHours = 0,
    double overtimeAmount = 0,
    double absenceDays = 0,
    double absenceDeduction = 0,
    double paidLeaveDays = 0,
    double unpaidLeaveDays = 0,
    double unpaidLeaveDeduction = 0,
    int lateMinutes = 0,
    double dayRate = 0,
    String? paymentMethod,
    String? notes,
    bool clearNotes = false,
  }) async {
    final EmployeeSalary updated =
        await ref.read(salaryRepositoryProvider).updateSalary(
              salaryId: salaryId,
              baseAmount: baseAmount,
              bonuses: bonuses,
              deductions: deductions,
              advancesDeducted: advancesDeducted,
              overtimeHours: overtimeHours,
              overtimeAmount: overtimeAmount,
              absenceDays: absenceDays,
              absenceDeduction: absenceDeduction,
              paidLeaveDays: paidLeaveDays,
              unpaidLeaveDays: unpaidLeaveDays,
              unpaidLeaveDeduction: unpaidLeaveDeduction,
              lateMinutes: lateMinutes,
              dayRate: dayRate,
              paymentMethod: paymentMethod,
              notes: notes,
              clearNotes: clearNotes,
            );
    await PostCommit.run('تحديث قايمة المرتبات', refresh);
    return updated;
  }

  Future<EmployeeSalary> markPaid({
    required String salaryId,
    String? paymentMethod,
    DateTime? paidAt,
  }) async {
    final EmployeeSalary updated =
        await ref.read(salaryRepositoryProvider).markPaid(
              salaryId: salaryId,
              paymentMethod: paymentMethod,
              paidAt: paidAt,
            );
    // Trigger posted a cash movement AND reduced advances.
    DataInvalidation.afterCashMovementFromNotifier(ref);
    ref.invalidate(advancesProvider);
    await refresh();
    return updated;
  }

  Future<void> delete(String salaryId) async {
    await ref.read(salaryRepositoryProvider).deleteSalary(salaryId);
    await PostCommit.run('تحديث قايمة المرتبات', refresh);
  }

  String _requireCompanyId() {
    final CompanyContextState ctx = ref.read(companyContextProvider);
    final String? id = ctx.currentCompany?.id;
    if (id == null) {
      throw const SalaryException(
        type: SalaryFailureType.unauthorized,
        cause: 'No company selected.',
      );
    }
    return id;
  }
}

final AsyncNotifierProvider<SalariesNotifier, List<EmployeeSalary>>
    salariesProvider =
    AsyncNotifierProvider<SalariesNotifier, List<EmployeeSalary>>(
  SalariesNotifier.new,
);

/// إجماليات رواتب الشهر المختار من السيرفر — مش مجموع الـ500 صف المحمّلة.
final FutureProvider<PayrollTotals> payrollTotalsProvider =
    FutureProvider<PayrollTotals>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  final DateTime month = ref.watch(salaryMonthProvider);
  if (companyId == null) return PayrollTotals.empty;
  return ref.read(salaryRepositoryProvider).payrollTotals(
        companyId: companyId,
        month: month,
      );
});

// ---------------------------------------------------------------------------
// مدخلات حساب الراتب (حضور + إعدادات الشركة)
// ---------------------------------------------------------------------------

/// مدخلات شهر واحد لموظف واحد: أيام الحضور/الغياب/الإجازات + دقايق التأخير.
///
/// بتتقرا من دالة `employee_payroll_inputs` وقت فتح شيت الراتب، والشيت بيملأ
/// بيها الفورم ويسيبها قابلة للتعديل.
final FutureProviderFamily<PayrollInputs?, ({String employeeId, DateTime month})>
    payrollInputsProvider =
    FutureProvider.family<PayrollInputs?, ({String employeeId, DateTime month})>(
        (Ref ref, ({String employeeId, DateTime month}) args) async {
  final String? companyId =
      ref.watch(companyContextProvider).currentCompany?.id;
  if (companyId == null) return null;

  final Map<String, dynamic> row =
      await ref.read(employeePayrollRemoteDataSourceProvider).fetchPayrollInputs(
            companyId: companyId,
            employeeId: args.employeeId,
            month: args.month,
          );
  if (row.isEmpty) return null;

  double d(String key) {
    final Object? v = row[key];
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0;
    return 0;
  }

  int i(String key) {
    final Object? v = row[key];
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  return PayrollInputs(
    baseSalary: d('base_salary'),
    daysInMonth: i('days_in_month') == 0 ? 30 : i('days_in_month'),
    absenceDays: d('absence_days'),
    paidLeaveDays: d('paid_leave_days'),
    unpaidLeaveDays: d('unpaid_leave_days'),
    lateMinutes: i('late_minutes'),
    overtimeHours: d('overtime_hours'),
  );
});
