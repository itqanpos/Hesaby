// lib/features/employees/domain/payroll_calculator.dart
//
// حساب الراتب — المكان الوحيد اللي بيحسب فلوس الرواتب في التطبيق.
//
// قرارات محمد (2026-12-23):
//   • أجر اليوم = الأساس ÷ ٣٠ أو ÷ عدد أيام الشهر — حسب إعداد الشركة.
//   • الإضافي عمود يدوي (ساعات) بمعامل من إعدادات الشركة (١.٥ افتراضي).
//   • خصم الغياب بمعامل من إعدادات الشركة من أجر اليوم (١ افتراضي).
//   • الإجازة نوعين: مدفوعة (مفيش خصم) وغير مدفوعة (بمعامل من أجر اليوم).
//   • التأخير تقرير بس — مفيش خصم، فمش داخل الحساب هنا خالص.
//
// كل الأرقام بتمر على [Money] عشان مفيش كسور عشرية بتتراكم.

import 'package:equatable/equatable.dart';

import '../../../../core/money/money.dart';

/// أساس أجر اليوم كما هو محفوظ على `companies.payroll_day_basis`.
enum PayrollDayBasis {
  /// الأساس ÷ عدد أيام ثابت للشركة (`companies.payroll_fixed_days`).
  fixedDays,

  /// الأساس ÷ عدد أيام الشهر نفسه.
  monthDays;

  static PayrollDayBasis fromDb(String? value) =>
      value == 'month_days' ? PayrollDayBasis.monthDays : PayrollDayBasis.fixedDays;

  String get db => this == PayrollDayBasis.monthDays ? 'month_days' : 'fixed_30';

  String get label => this == PayrollDayBasis.monthDays
      ? 'أيام الشهر'
      : 'عدد أيام ثابت';
}

/// إعدادات حساب الراتب على مستوى الشركة (`companies`).
class PayrollSettings extends Equatable {
  const PayrollSettings({
    this.dayBasis = PayrollDayBasis.fixedDays,
    this.fixedDays = 30,
    this.overtimeMultiplier = 1.5,
    this.absenceDayFactor = 1,
    this.unpaidLeaveFactor = 1,
  });

  final PayrollDayBasis dayBasis;

  /// عدد أيام الأساس لما [dayBasis] = [PayrollDayBasis.fixedDays].
  final int fixedDays;

  /// معامل ساعة الإضافي من أجر الساعة.
  final double overtimeMultiplier;

  /// خصم يوم الغياب كمعامل من أجر اليوم.
  final double absenceDayFactor;

  /// خصم يوم الإجازة غير المدفوعة كمعامل من أجر اليوم.
  final double unpaidLeaveFactor;

  PayrollSettings copyWith({
    PayrollDayBasis? dayBasis,
    int? fixedDays,
    double? overtimeMultiplier,
    double? absenceDayFactor,
    double? unpaidLeaveFactor,
  }) =>
      PayrollSettings(
        dayBasis: dayBasis ?? this.dayBasis,
        fixedDays: fixedDays ?? this.fixedDays,
        overtimeMultiplier: overtimeMultiplier ?? this.overtimeMultiplier,
        absenceDayFactor: absenceDayFactor ?? this.absenceDayFactor,
        unpaidLeaveFactor: unpaidLeaveFactor ?? this.unpaidLeaveFactor,
      );

  @override
  List<Object?> get props =>
      <Object?>[
        dayBasis,
        fixedDays,
        overtimeMultiplier,
        absenceDayFactor,
        unpaidLeaveFactor,
      ];
}

/// مدخلات الشهر لموظف واحد.
class PayrollInputs extends Equatable {
  const PayrollInputs({
    required this.baseSalary,
    required this.daysInMonth,
    this.bonuses = 0,
    this.deductions = 0,
    this.advancesDeducted = 0,
    this.overtimeHours = 0,
    this.absenceDays = 0,
    this.paidLeaveDays = 0,
    this.unpaidLeaveDays = 0,
    this.lateMinutes = 0,
  });

  final double baseSalary;
  final int daysInMonth;
  final double bonuses;
  final double deductions;
  final double advancesDeducted;
  final double overtimeHours;
  final double absenceDays;
  final double paidLeaveDays;
  final double unpaidLeaveDays;

  /// دقايق التأخير — تقرير بس، مابتدخلش الحساب.
  final int lateMinutes;

  PayrollInputs copyWith({
    double? baseSalary,
    int? daysInMonth,
    double? bonuses,
    double? deductions,
    double? advancesDeducted,
    double? overtimeHours,
    double? absenceDays,
    double? paidLeaveDays,
    double? unpaidLeaveDays,
    int? lateMinutes,
  }) =>
      PayrollInputs(
        baseSalary: baseSalary ?? this.baseSalary,
        daysInMonth: daysInMonth ?? this.daysInMonth,
        bonuses: bonuses ?? this.bonuses,
        deductions: deductions ?? this.deductions,
        advancesDeducted: advancesDeducted ?? this.advancesDeducted,
        overtimeHours: overtimeHours ?? this.overtimeHours,
        absenceDays: absenceDays ?? this.absenceDays,
        paidLeaveDays: paidLeaveDays ?? this.paidLeaveDays,
        unpaidLeaveDays: unpaidLeaveDays ?? this.unpaidLeaveDays,
        lateMinutes: lateMinutes ?? this.lateMinutes,
      );

  @override
  List<Object?> get props => <Object?>[
        baseSalary,
        daysInMonth,
        bonuses,
        deductions,
        advancesDeducted,
        overtimeHours,
        absenceDays,
        paidLeaveDays,
        unpaidLeaveDays,
        lateMinutes,
      ];
}

/// كشف البنود: كل رقم اتخصم أو اتضاف، ومصدره.
class PayrollBreakdown extends Equatable {
  const PayrollBreakdown({
    required this.basisDays,
    required this.dayRate,
    required this.overtimeAmount,
    required this.absenceDeduction,
    required this.unpaidLeaveDeduction,
    required this.gross,
    required this.net,
  });

  /// عدد الأيام اللي اتقسم عليها الأساس.
  final int basisDays;

  /// أجر اليوم = الأساس ÷ [basisDays].
  final double dayRate;

  final double overtimeAmount;
  final double absenceDeduction;
  final double unpaidLeaveDeduction;

  /// الأساس + الحوافز + الإضافي.
  final double gross;

  /// الصافي بعد كل الخصومات، ومش أقل من صفر.
  final double net;

  @override
  List<Object?> get props => <Object?>[
        basisDays,
        dayRate,
        overtimeAmount,
        absenceDeduction,
        unpaidLeaveDeduction,
        gross,
        net,
      ];
}

/// الحساب الوحيد لفلوس الراتب.
abstract final class PayrollCalculator {
  /// ساعات يوم العمل — أساس تحويل أجر اليوم لأجر الساعة في الإضافي.
  static const double hoursPerDay = 8;

  static PayrollBreakdown compute({
    required PayrollInputs inputs,
    required PayrollSettings settings,
  }) {
    final int basisDays = settings.dayBasis == PayrollDayBasis.monthDays
        ? (inputs.daysInMonth > 0 ? inputs.daysInMonth : settings.fixedDays)
        : (settings.fixedDays > 0 ? settings.fixedDays : 30);

    final Money base = Money.fromDouble(inputs.baseSalary);
    final Money dayRate = Money.fromDouble(
      base.toDouble() / basisDays,
    ).roundedToCents();
    final Money hourRate =
        Money.fromDouble(dayRate.toDouble() / hoursPerDay);

    final Money overtime = hourRate
        .times(inputs.overtimeHours)
        .times(settings.overtimeMultiplier)
        .roundedToCents();

    final Money absence = dayRate
        .times(inputs.absenceDays)
        .times(settings.absenceDayFactor)
        .roundedToCents();

    final Money unpaidLeave = dayRate
        .times(inputs.unpaidLeaveDays)
        .times(settings.unpaidLeaveFactor)
        .roundedToCents();

    final Money gross = base +
        Money.fromDouble(inputs.bonuses) +
        overtime;

    final Money net = (gross -
            Money.fromDouble(inputs.deductions) -
            Money.fromDouble(inputs.advancesDeducted) -
            absence -
            unpaidLeave)
        .roundedToCents()
        .nonNegative;

    return PayrollBreakdown(
      basisDays: basisDays,
      dayRate: dayRate.toDouble(),
      overtimeAmount: overtime.toDouble(),
      absenceDeduction: absence.toDouble(),
      unpaidLeaveDeduction: unpaidLeave.toDouble(),
      gross: gross.roundedToCents().toDouble(),
      net: net.toDouble(),
    );
  }
}
