// lib/features/employees/presentation/providers/employee_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../../core/utils/logger.dart';
import '../../data/datasources/employee_remote_datasource.dart';
import '../../data/repositories/employee_repository_impl.dart';
import '../../domain/entities/employee.dart';
import '../../domain/repositories/employee_repository.dart';

final Provider<EmployeeRepository> employeeRepositoryProvider =
    Provider<EmployeeRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return EmployeeRepositoryImpl(EmployeeRemoteDataSource(client));
});

/// Whether to show inactive employees in the list.
class EmployeesIncludeInactiveNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
  void setValue(bool value) => state = value;
}

final NotifierProvider<EmployeesIncludeInactiveNotifier, bool>
    employeesIncludeInactiveProvider =
    NotifierProvider<EmployeesIncludeInactiveNotifier, bool>(
  EmployeesIncludeInactiveNotifier.new,
);

/// The list of employees for the current company.
class EmployeesNotifier extends AsyncNotifier<List<Employee>> {
  @override
  Future<List<Employee>> build() async {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    final bool includeInactive = ref.watch(employeesIncludeInactiveProvider);

    if (companyId == null) return const <Employee>[];

    return ref.read(employeeRepositoryProvider).listEmployees(
          companyId,
          includeInactive: includeInactive,
        );
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }

  Future<Employee> create({
    required String fullName,
    required double baseSalary,
    String? phone,
    String? email,
    String? nationalId,
    String? position,
    DateTime? hireDate,
    String? notes,
    String? companyMemberId,
  }) async {
    final String companyId = _requireCompanyId();
    final Employee created =
        await ref.read(employeeRepositoryProvider).createEmployee(
              companyId: companyId,
              fullName: fullName,
              baseSalary: baseSalary,
              phone: phone,
              email: email,
              nationalId: nationalId,
              position: position,
              hireDate: hireDate,
              notes: notes,
              companyMemberId: companyMemberId,
            );
    await refresh();
    return created;
  }

  Future<Employee> updateEmployee({
    required String employeeId,
    String? fullName,
    String? phone,
    bool clearPhone = false,
    String? email,
    bool clearEmail = false,
    String? nationalId,
    bool clearNationalId = false,
    String? position,
    bool clearPosition = false,
    DateTime? hireDate,
    bool clearHireDate = false,
    double? baseSalary,
    String? notes,
    bool clearNotes = false,
    bool? isActive,
    String? companyMemberId,
    bool clearCompanyMember = false,
  }) async {
    final Employee updated =
        await ref.read(employeeRepositoryProvider).updateEmployee(
              employeeId: employeeId,
              fullName: fullName,
              phone: phone,
              clearPhone: clearPhone,
              email: email,
              clearEmail: clearEmail,
              nationalId: nationalId,
              clearNationalId: clearNationalId,
              position: position,
              clearPosition: clearPosition,
              hireDate: hireDate,
              clearHireDate: clearHireDate,
              baseSalary: baseSalary,
              notes: notes,
              clearNotes: clearNotes,
              isActive: isActive,
              companyMemberId: companyMemberId,
              clearCompanyMember: clearCompanyMember,
            );
    await refresh();
    return updated;
  }

  Future<void> delete(String employeeId) async {
    await ref.read(employeeRepositoryProvider).deleteEmployee(employeeId);
    await refresh();
    // لستة «الأعضاء» في شاشة الفريق بتقرا من membersProvider، والموظف كان
    // بيفضل ظاهر فيها بعد الحذف لحد refresh يدوي.
    ref.invalidate(membersProvider);
  }

  /// Provisions a login account for [employeeId] using the given code.
  Future<Employee> createLogin({
    required String employeeId,
    required String loginCode,
    required String password,
    String role = 'cashier',
  }) async {
    final Employee updated =
        await ref.read(employeeRepositoryProvider).createLogin(
              employeeId: employeeId,
              loginCode: loginCode,
              password: password,
              role: role,
            );

    // A member is created with every permission by default (deny-list model).
    // Give a cashier the restricted starting set so a fresh login cannot reach
    // payroll, member management or company settings. Best effort: the login
    // itself is already provisioned, so a failure here must not fail it.
    final String? memberId = updated.companyMemberId;
    if (role == MemberRole.cashier && memberId != null) {
      try {
        await ref.read(membersRepositoryProvider).updateMember(
              memberId: memberId,
              deniedPermissions: MemberPermission.cashierDefaults,
            );
      } on Object catch (error) {
        // Not silent: a cashier that keeps every permission is a real hole, so
        // it is logged as an error, not a warning.
        AppLogger.error(
          'تم إنشاء الدخول لكن تعذّر ضبط صلاحيات الكاشير الافتراضية: $error',
          error,
          StackTrace.current,
        );
      }
    }

    await refresh();
    // الحساب الجديد معناه صف عضوية جديد في company_members — لازم لستة
    // الأعضاء تتحدث، وإلا الموظف يفضل ظاهر «مالوش دور — مش عضو في الشركة»
    // مع إنه بقى عضوًا فعلاً.
    ref.invalidate(membersProvider);
    return updated;
  }

  String _requireCompanyId() {
    final CompanyContextState ctx = ref.read(companyContextProvider);
    final String? id = ctx.currentCompany?.id;
    if (id == null) {
      throw const EmployeeException(
        type: EmployeeFailureType.unauthorized,
        cause: 'No company selected.',
      );
    }
    return id;
  }
}

final AsyncNotifierProvider<EmployeesNotifier, List<Employee>>
    employeesProvider =
    AsyncNotifierProvider<EmployeesNotifier, List<Employee>>(
  EmployeesNotifier.new,
);
