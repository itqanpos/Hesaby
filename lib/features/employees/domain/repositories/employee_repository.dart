// lib/features/employees/domain/repositories/employee_repository.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../entities/employee.dart';

enum EmployeeFailureType {
  network,
  unauthorized,
  notFound,
  invalidInput,
  codeConflict,
  alreadyHasAccount,
  invalidResponse,
  unknown,
}

@immutable
class EmployeeException extends Equatable implements Exception {
  const EmployeeException({
    required this.type,
    this.cause,
    this.stackTrace,
  });

  final EmployeeFailureType type;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  List<Object?> get props => <Object?>[type];

  @override
  String toString() => 'EmployeeException(type: ${type.name})';
}

abstract interface class EmployeeRepository {
  Future<List<Employee>> listEmployees(
    String companyId, {
    bool includeInactive = false,
  });

  Future<Employee> createEmployee({
    required String companyId,
    required String fullName,
    required double baseSalary,
    String? phone,
    String? email,
    String? nationalId,
    String? position,
    DateTime? hireDate,
    String? notes,
    String? companyMemberId,
  });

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
  });

  Future<void> deleteEmployee(String employeeId);

  /// عدد السجلات المرتبطة بالموظف (حضور/سلف/رواتب).
  ///
  /// الحذف بيترفض لو فيه أي سجل: الحضور بيتمسح بـ`CASCADE` في القاعدة،
  /// فالفحص ده هو اللي بيمنع مسح سجل بالغلط.
  Future<int> countRelatedRecords(String employeeId);

  /// Provisions a login account for [employeeId].
  ///
  /// Creates an auth user with email `{code}@hesaby.local` and a
  /// `company_members` row with the given [role].
  ///
  /// Returns the updated employee (with `companyMemberId` and `loginCode`
  /// set).
  Future<Employee> createLogin({
    required String employeeId,
    required String loginCode,
    required String password,
    String role = 'cashier',
  });
}
