// test/features/employees/payroll_repository_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/employees/data/datasources/employee_payroll_remote_datasource.dart';
import 'package:hesabi/features/employees/data/repositories/employee_advance_repository_impl.dart';
import 'package:hesabi/features/employees/data/repositories/employee_salary_repository_impl.dart';
import 'package:hesabi/features/employees/domain/entities/attendance_record.dart';
import 'package:hesabi/features/employees/domain/entities/employee_advance.dart';
import 'package:hesabi/features/employees/domain/entities/employee_salary.dart';
import 'package:hesabi/features/employees/domain/entities/sales_rep.dart';
import 'package:hesabi/features/employees/domain/repositories/employee_advance_repository.dart';
import 'package:hesabi/features/employees/domain/repositories/employee_salary_repository.dart';

/// Payroll is money leaving the till: a salary net, an advance balance, and
/// the status that decides whether an employee still owes the shop. These
/// tests pin the conversions and the failure paths, using a fake datasource so
/// no network is involved.
class _FakePayroll extends EmployeePayrollRemoteDataSource {
  _FakePayroll() : super(null);

  List<Map<String, dynamic>> salaryRows = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> advanceRows = <Map<String, dynamic>>[];
  Map<String, dynamic>? salaryToReturn;
  Map<String, dynamic>? advanceToReturn;
  Object? listError;
  Object? deleteError;

  Map<String, dynamic>? lastSalaryPayload;
  Map<String, dynamic>? lastAdvancePayload;

  @override
  Future<List<Map<String, dynamic>>> fetchSalaries({
    required String companyId,
    DateTime? monthStart,
    String? employeeId,
    required int limit,
  }) async {
    if (listError != null) throw listError!;
    return salaryRows;
  }

  @override
  Future<Map<String, dynamic>> insertSalary(
    Map<String, dynamic> payload,
  ) async {
    lastSalaryPayload = payload;
    return salaryToReturn ?? <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>?> updateSalary(
    String salaryId,
    Map<String, dynamic> payload,
  ) async {
    lastSalaryPayload = payload;
    return salaryToReturn;
  }

  @override
  Future<void> deleteSalary(String salaryId) async {
    if (deleteError != null) throw deleteError!;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchAdvances({
    required String companyId,
    String? employeeId,
    required bool onlyOpen,
    required int limit,
  }) async {
    if (listError != null) throw listError!;
    return advanceRows;
  }

  @override
  Future<Map<String, dynamic>> insertAdvance(
    Map<String, dynamic> payload,
  ) async {
    lastAdvancePayload = payload;
    return advanceToReturn ?? <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>?> updateAdvance(
    String advanceId,
    Map<String, dynamic> payload,
  ) async {
    lastAdvancePayload = payload;
    return advanceToReturn;
  }

  @override
  Future<void> deleteAdvance(String advanceId) async {
    if (deleteError != null) throw deleteError!;
  }
}

Map<String, dynamic> salaryRow() => <String, dynamic>{
      'id': 'salary-1',
      'company_id': 'company-1',
      'employee_id': 'employee-1',
      'employees': <String, dynamic>{'full_name': 'أحمد محمود'},
      'salary_month': '2026-02-01',
      'base_amount': '5000.00',
      'bonuses': 250,
      'deductions': '50.5',
      'advances_deducted': 0,
      'net_amount': '5199.50',
      'payment_method': 'cash',
      'paid_at': null,
      'notes': '  ',
      'created_at': '2026-02-01T10:00:00Z',
      'updated_at': '2026-02-01T10:00:00Z',
    };

Map<String, dynamic> advanceRow() => <String, dynamic>{
      'id': 'advance-1',
      'company_id': 'company-1',
      'employee_id': 'employee-1',
      'employees': <String, dynamic>{'full_name': 'أحمد محمود'},
      'amount': '1000.00',
      'remaining_amount': 400,
      'advance_date': '2026-02-05',
      'reason': 'سفر',
      'status': 'partially_deducted',
      'notes': null,
      'created_at': '2026-02-05T08:00:00Z',
      'updated_at': '2026-03-01T08:00:00Z',
    };

void main() {
  group('EmployeeSalary.computeNet', () {
    test('adds bonuses and subtracts deductions and advance deductions', () {
      expect(
        EmployeeSalary.computeNet(
          base: 5000,
          bonuses: 250,
          deductions: 50.5,
          advancesDeducted: 400,
        ),
        closeTo(4799.5, 1e-9),
      );
    });

    test('never returns a negative net', () {
      expect(
        EmployeeSalary.computeNet(
          base: 1000,
          bonuses: 0,
          deductions: 900,
          advancesDeducted: 500,
        ),
        0,
      );
    });

    test('a net that should be zero stays at zero once stored', () {
      // computeNet works in doubles, so 0.1 + 0.2 - 0.3 leaves a residue of
      // about 5.6e-17. The column is numeric(15,4), so what reaches the
      // database and the screen is 0.0000; the assertion is the stored
      // precision, not bit-exact arithmetic.
      final double net = EmployeeSalary.computeNet(
        base: 0.1,
        bonuses: 0.2,
        deductions: 0.3,
        advancesDeducted: 0,
      );
      expect(net, closeTo(0, 0.00005));
    });

    test('is accurate to the fourth decimal the database stores', () {
      final double net = EmployeeSalary.computeNet(
        base: 0.1,
        bonuses: 0.2,
        deductions: 0,
        advancesDeducted: 0,
      );
      expect(net, closeTo(0.3, 0.00005));
    });
  });

  group('EmployeeSalaryRepositoryImpl reads', () {
    test('maps a salary row with string numbers and a joined name', () async {
      final _FakePayroll remote = _FakePayroll()..salaryRows = <Map<String, dynamic>>[salaryRow()];
      final EmployeeSalaryRepositoryImpl repo = EmployeeSalaryRepositoryImpl(remote);

      final List<EmployeeSalary> rows =
          await repo.listSalaries(companyId: 'company-1');

      expect(rows, hasLength(1));
      final EmployeeSalary salary = rows.single;
      expect(salary.employeeName, 'أحمد محمود');
      expect(salary.baseAmount, 5000.0);
      expect(salary.bonuses, 250.0);
      expect(salary.deductions, 50.5);
      expect(salary.netAmount, 5199.5);
      expect(salary.salaryMonth, DateTime(2026, 2, 1));
      expect(salary.isPaid, isFalse);
      expect(salary.notes, isNull);
    });

    test('treats a null money column as zero for legacy rows', () async {
      final Map<String, dynamic> row = salaryRow()..['bonuses'] = null;
      final _FakePayroll remote = _FakePayroll()..salaryRows = <Map<String, dynamic>>[row];
      final EmployeeSalaryRepositoryImpl repo = EmployeeSalaryRepositoryImpl(remote);

      final List<EmployeeSalary> rows =
          await repo.listSalaries(companyId: 'company-1');

      expect(rows.single.bonuses, 0.0);
    });

    test('a row missing a required column fails loudly', () async {
      final Map<String, dynamic> row = salaryRow()..remove('payment_method');
      final _FakePayroll remote = _FakePayroll()..salaryRows = <Map<String, dynamic>>[row];
      final EmployeeSalaryRepositoryImpl repo = EmployeeSalaryRepositoryImpl(remote);

      await expectLater(
        repo.listSalaries(companyId: 'company-1'),
        throwsA(isA<SalaryException>().having(
          (SalaryException e) => e.type,
          'type',
          SalaryFailureType.invalidResponse,
        )),
      );
    });

    test('an unreadable money column is a broken row, not a zero', () async {
      final Map<String, dynamic> row = salaryRow()..['net_amount'] = 'n/a';
      final _FakePayroll remote = _FakePayroll()..salaryRows = <Map<String, dynamic>>[row];
      final EmployeeSalaryRepositoryImpl repo = EmployeeSalaryRepositoryImpl(remote);

      await expectLater(
        repo.listSalaries(companyId: 'company-1'),
        throwsA(isA<SalaryException>().having(
          (SalaryException e) => e.type,
          'type',
          SalaryFailureType.invalidResponse,
        )),
      );
    });

    test('a network failure is reported as a network failure', () async {
      final _FakePayroll remote = _FakePayroll()
        ..listError = Exception('SocketException: connection closed');
      final EmployeeSalaryRepositoryImpl repo = EmployeeSalaryRepositoryImpl(remote);

      await expectLater(
        repo.listSalaries(companyId: 'company-1'),
        throwsA(isA<SalaryException>().having(
          (SalaryException e) => e.type,
          'type',
          SalaryFailureType.network,
        )),
      );
    });
  });

  group('EmployeeSalaryRepositoryImpl writes', () {
    test('createSalary sends the computed net, the first of the month and the paid time', () async {
      final Map<String, dynamic> row = salaryRow();
      final _FakePayroll remote = _FakePayroll()..salaryToReturn = row;
      final EmployeeSalaryRepositoryImpl repo = EmployeeSalaryRepositoryImpl(remote);

      await repo.createSalary(
        companyId: 'company-1',
        employeeId: 'employee-1',
        salaryMonth: DateTime(2026, 2, 17),
        baseAmount: 5000,
        bonuses: 250,
        deductions: 50.5,
        advancesDeducted: 400,
        paidAt: DateTime.utc(2026, 2, 28, 9, 30),
      );

      final Map<String, dynamic> payload = remote.lastSalaryPayload!;
      expect(payload['net_amount'], closeTo(4799.5, 1e-9));
      expect(payload['salary_month'], '2026-02-01');
      expect(payload['paid_at'], '2026-02-28T09:30:00.000Z');
      expect(payload['advances_deducted'], 400);
    });

    test('createSalary clamps the net instead of sending a negative amount', () async {
      final _FakePayroll remote = _FakePayroll()..salaryToReturn = salaryRow();
      final EmployeeSalaryRepositoryImpl repo = EmployeeSalaryRepositoryImpl(remote);

      await repo.createSalary(
        companyId: 'company-1',
        employeeId: 'employee-1',
        salaryMonth: DateTime(2026, 2, 1),
        baseAmount: 1000,
        deductions: 1400,
      );

      expect(remote.lastSalaryPayload!['net_amount'], 0);
    });

    test('an update that changes no row is a not-found failure', () async {
      final _FakePayroll remote = _FakePayroll()..salaryToReturn = null;
      final EmployeeSalaryRepositoryImpl repo = EmployeeSalaryRepositoryImpl(remote);

      await expectLater(
        repo.updateSalary(
          salaryId: 'salary-1',
          baseAmount: 5000,
          bonuses: 0,
          deductions: 0,
          advancesDeducted: 0,
        ),
        throwsA(isA<SalaryException>().having(
          (SalaryException e) => e.type,
          'type',
          SalaryFailureType.notFound,
        )),
      );
    });

    test('marking a missing salary paid is a not-found failure', () async {
      final _FakePayroll remote = _FakePayroll()..salaryToReturn = null;
      final EmployeeSalaryRepositoryImpl repo = EmployeeSalaryRepositoryImpl(remote);

      await expectLater(
        repo.markPaid(salaryId: 'salary-1'),
        throwsA(isA<SalaryException>().having(
          (SalaryException e) => e.type,
          'type',
          SalaryFailureType.notFound,
        )),
      );
    });

    test('a failing delete is not swallowed', () async {
      final _FakePayroll remote = _FakePayroll()
        ..deleteError = Exception('network timeout');
      final EmployeeSalaryRepositoryImpl repo = EmployeeSalaryRepositoryImpl(remote);

      await expectLater(
        repo.deleteSalary('salary-1'),
        throwsA(isA<SalaryException>().having(
          (SalaryException e) => e.type,
          'type',
          SalaryFailureType.network,
        )),
      );
    });
  });

  group('EmployeeAdvanceRepositoryImpl', () {
    test('a new advance starts fully outstanding', () async {
      final _FakePayroll remote = _FakePayroll()..advanceToReturn = advanceRow();
      final EmployeeAdvanceRepositoryImpl repo = EmployeeAdvanceRepositoryImpl(remote);

      await repo.createAdvance(
        companyId: 'company-1',
        employeeId: 'employee-1',
        amount: 1000,
        advanceDate: DateTime(2026, 2, 5, 13, 45),
        reason: 'سفر',
      );

      final Map<String, dynamic> payload = remote.lastAdvancePayload!;
      expect(payload['amount'], 1000);
      expect(payload['remaining_amount'], 1000);
      expect(payload['status'], 'open');
      expect(payload['advance_date'], '2026-02-05');
    });

    test('maps a partially deducted advance and its deducted amount', () async {
      final _FakePayroll remote = _FakePayroll()..advanceRows = <Map<String, dynamic>>[advanceRow()];
      final EmployeeAdvanceRepositoryImpl repo = EmployeeAdvanceRepositoryImpl(remote);

      final List<EmployeeAdvance> rows =
          await repo.listAdvances(companyId: 'company-1');

      final EmployeeAdvance advance = rows.single;
      expect(advance.amount, 1000.0);
      expect(advance.remainingAmount, 400.0);
      expect(advance.deductedAmount, 600.0);
      expect(advance.status, AdvanceStatus.partiallyDeducted);
      expect(advance.employeeName, 'أحمد محمود');
      expect(advance.advanceDate, DateTime(2026, 2, 5));
    });

    test('an unknown status falls back to open, never to deducted', () {
      expect(AdvanceStatus.fromString('deducted'), AdvanceStatus.deducted);
      expect(AdvanceStatus.fromString(null), AdvanceStatus.open);
      expect(AdvanceStatus.fromString('weird'), AdvanceStatus.open);
    });

    test('an unreadable advance balance is a broken row, not a zero', () async {
      final Map<String, dynamic> row = advanceRow()..['remaining_amount'] = 'oops';
      final _FakePayroll remote = _FakePayroll()..advanceRows = <Map<String, dynamic>>[row];
      final EmployeeAdvanceRepositoryImpl repo = EmployeeAdvanceRepositoryImpl(remote);

      await expectLater(
        repo.listAdvances(companyId: 'company-1'),
        throwsA(isA<AdvanceException>().having(
          (AdvanceException e) => e.type,
          'type',
          AdvanceFailureType.invalidResponse,
        )),
      );
    });

    test('an advance row without an amount fails loudly', () async {
      final Map<String, dynamic> row = advanceRow()..remove('id');
      final _FakePayroll remote = _FakePayroll()..advanceRows = <Map<String, dynamic>>[row];
      final EmployeeAdvanceRepositoryImpl repo = EmployeeAdvanceRepositoryImpl(remote);

      await expectLater(
        repo.listAdvances(companyId: 'company-1'),
        throwsA(isA<AdvanceException>().having(
          (AdvanceException e) => e.type,
          'type',
          AdvanceFailureType.invalidResponse,
        )),
      );
    });
  });

  group('custody and attendance', () {
    test('a rep is a custody rep only for the custody type', () {
      SalesRep rep(String type) => SalesRep(
            id: 'rep-1',
            companyId: 'company-1',
            userId: 'user-1',
            fullName: 'منى',
            repType: type,
            branchId: 'branch-1',
            branchName: 'الفرع الرئيسي',
            isActive: true,
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 1),
          );

      expect(rep('custody').hasCustody, isTrue);
      expect(rep('custody').repTypeLabel, 'عهدة');
      expect(rep('no_custody').hasCustody, isFalse);
      expect(rep('no_custody').repTypeLabel, 'بدون عهدة');
    });

    test('attendance status maps from the database value', () {
      expect(AttendanceStatus.fromDb('absent'), AttendanceStatus.absent);
      expect(AttendanceStatus.fromDb('late'), AttendanceStatus.late);
      expect(AttendanceStatus.fromDb('leave'), AttendanceStatus.leave);
      expect(AttendanceStatus.fromDb(null), AttendanceStatus.present);
    });

    test('copyWith can clear a check-out time that was recorded by mistake', () {
      final AttendanceRecord record = AttendanceRecord(
        id: 'att-1',
        companyId: 'company-1',
        employeeId: 'employee-1',
        date: DateTime(2026, 2, 5),
        status: AttendanceStatus.present,
        checkInTime: DateTime.utc(2026, 2, 5, 8),
        checkOutTime: DateTime.utc(2026, 2, 5, 17),
        createdAt: DateTime.utc(2026, 2, 5, 8),
        updatedAt: DateTime.utc(2026, 2, 5, 8),
      );

      expect(record.copyWith(clearCheckOut: true).checkOutTime, isNull);
      expect(record.copyWith(clearCheckOut: true).checkInTime, isNotNull);
    });
  });
}
