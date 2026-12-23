// test/features/employees/payroll_calculator_test.dart
//
// الحساب الوحيد للراتب: أجر اليوم، الإضافي، الغياب، الإجازة غير المدفوعة،
// والصافي. الأرقام كلها من إعدادات الشركة — مفيش رقم ثابت في الحساب.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/employees/domain/payroll_calculator.dart';

PayrollInputs _inputs({
  double base = 6000,
  int daysInMonth = 30,
  double bonuses = 0,
  double deductions = 0,
  double advances = 0,
  double overtimeHours = 0,
  double absenceDays = 0,
  double paidLeaveDays = 0,
  double unpaidLeaveDays = 0,
  int lateMinutes = 0,
}) =>
    PayrollInputs(
      baseSalary: base,
      daysInMonth: daysInMonth,
      bonuses: bonuses,
      deductions: deductions,
      advancesDeducted: advances,
      overtimeHours: overtimeHours,
      absenceDays: absenceDays,
      paidLeaveDays: paidLeaveDays,
      unpaidLeaveDays: unpaidLeaveDays,
      lateMinutes: lateMinutes,
    );

void main() {
  group('أجر اليوم', () {
    test('÷ ٣٠ افتراضي', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(),
        settings: const PayrollSettings(),
      );
      expect(b.basisDays, 30);
      expect(b.dayRate, 200);
    });

    test('÷ عدد أيام الشهر لما الشركة تختاره', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(daysInMonth: 31),
        settings: const PayrollSettings(dayBasis: PayrollDayBasis.monthDays),
      );
      expect(b.basisDays, 31);
      expect(b.dayRate, 193.55);
    });

    test('عدد الأيام الثابت بيتغيّر من الإعدادات', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(),
        settings: const PayrollSettings(fixedDays: 26),
      );
      expect(b.basisDays, 26);
      expect(b.dayRate, 230.77);
    });
  });

  group('الإضافي', () {
    test('ساعة الإضافي = أجر اليوم ÷ ٨ × المعامل', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(overtimeHours: 5),
        settings: const PayrollSettings(),
      );
      // 200 ÷ 8 = 25 للساعة، × 1.5 = 37.5، × 5 ساعات = 187.5
      expect(b.overtimeAmount, 187.5);
      expect(b.net, 6187.5);
    });

    test('المعامل من إعدادات الشركة مش ثابت', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(overtimeHours: 4),
        settings: const PayrollSettings(overtimeMultiplier: 2),
      );
      expect(b.overtimeAmount, 200); // 4 × 25 × 2
    });
  });

  group('الغياب والإجازات', () {
    test('خصم الغياب = أيام × أجر اليوم × معامل الغياب', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(absenceDays: 2),
        settings: const PayrollSettings(),
      );
      expect(b.absenceDeduction, 400);
      expect(b.net, 5600);
    });

    test('معامل خصم الغياب من الإعدادات', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(absenceDays: 2),
        settings: const PayrollSettings(absenceDayFactor: 0.5),
      );
      expect(b.absenceDeduction, 200);
    });

    test('الإجازة المدفوعة مفيش عليها خصم', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(paidLeaveDays: 3),
        settings: const PayrollSettings(),
      );
      expect(b.unpaidLeaveDeduction, 0);
      expect(b.net, 6000);
    });

    test('الإجازة غير المدفوعة بالمعامل الافتراضي (١)', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(unpaidLeaveDays: 3),
        settings: const PayrollSettings(),
      );
      expect(b.unpaidLeaveDeduction, 600);
      expect(b.net, 5400);
    });

    test('معامل الإجازة غير المدفوعة من الإعدادات', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(unpaidLeaveDays: 2),
        settings: const PayrollSettings(unpaidLeaveFactor: 0.5),
      );
      expect(b.unpaidLeaveDeduction, 200);
      expect(b.net, 5800);
    });

    test('معامل الإجازة صفر = مفيش خصم', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(unpaidLeaveDays: 2),
        settings: const PayrollSettings(unpaidLeaveFactor: 0),
      );
      expect(b.unpaidLeaveDeduction, 0);
    });
  });

  group('الصافي', () {
    test('التأخير مابيتخصمش — تقرير بس', () {
      final PayrollBreakdown a = PayrollCalculator.compute(
        inputs: _inputs(lateMinutes: 0),
        settings: const PayrollSettings(),
      );
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(lateMinutes: 95),
        settings: const PayrollSettings(),
      );
      expect(b.net, a.net);
    });

    test('الحوافز والخصومات والسلف بتتجمع صح', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(
          bonuses: 500,
          deductions: 100,
          advances: 300,
          overtimeHours: 8,
        ),
        settings: const PayrollSettings(),
      );
      // 6000 + 500 + (8×25×1.5=300) − 100 − 300 = 6400
      expect(b.gross, 6800);
      expect(b.net, 6400);
    });

    test('الصافي مش بينزل تحت الصفر', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(deductions: 9000, advances: 2000),
        settings: const PayrollSettings(),
      );
      expect(b.net, 0);
    });

    test('كشف البنود بيرجّع نفس أرقام الحساب', () {
      final PayrollBreakdown b = PayrollCalculator.compute(
        inputs: _inputs(
          overtimeHours: 2,
          absenceDays: 1,
          unpaidLeaveDays: 1,
        ),
        settings: const PayrollSettings(),
      );
      final double manual = b.gross - b.absenceDeduction - b.unpaidLeaveDeduction;
      expect(b.net, manual);
    });
  });
}
