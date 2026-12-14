// lib/features/accounting/domain/default_chart.dart

import 'entities/gl_account.dart';

/// The account numbers the posting rules refer to.
///
/// These are the same numbers `gl_seed_default_chart` writes in
/// `supabase/migrations/202612140071_gl_chart_and_journal.sql`; a test reads
/// that file and fails if the two drift apart.
abstract final class GlCodes {
  static const String cash = '1101';
  static const String bank = '1102';
  static const String receivable = '1201';
  static const String inventory = '1301';
  static const String inventoryVariance = '1302';
  static const String vatReceivable = '1401';
  static const String vatPayable = '2101';
  static const String payables = '2201';
  static const String salariesPayable = '2301';
  static const String capital = '3101';
  static const String retainedEarnings = '3201';
  static const String salesRevenue = '4101';
  static const String salesDiscount = '4102';
  static const String otherRevenue = '4201';
  static const String costOfSales = '5101';
  static const String generalExpense = '5201';
  static const String payroll = '5301';
  static const String rounding = '5401';
}

/// The starting chart every company gets, in the same order and with the same
/// names as the SQL seed.
const List<GlAccount> kDefaultChart = <GlAccount>[
  GlAccount(
    code: GlCodes.cash,
    name: 'النقدية بالخزنة',
    kind: GlAccountKind.asset,
    normalSide: GlNormalSide.debit,
  ),
  GlAccount(
    code: GlCodes.bank,
    name: 'النقدية بالبنوك',
    kind: GlAccountKind.asset,
    normalSide: GlNormalSide.debit,
  ),
  GlAccount(
    code: GlCodes.receivable,
    name: 'العملاء',
    kind: GlAccountKind.asset,
    normalSide: GlNormalSide.debit,
  ),
  GlAccount(
    code: GlCodes.inventory,
    name: 'المخزون',
    kind: GlAccountKind.asset,
    normalSide: GlNormalSide.debit,
  ),
  GlAccount(
    code: GlCodes.inventoryVariance,
    name: 'فروق الجرد',
    kind: GlAccountKind.expense,
    normalSide: GlNormalSide.debit,
  ),
  GlAccount(
    code: GlCodes.vatReceivable,
    name: 'ضريبة القيمة المضافة (مدين)',
    kind: GlAccountKind.asset,
    normalSide: GlNormalSide.debit,
  ),
  GlAccount(
    code: GlCodes.vatPayable,
    name: 'ضريبة القيمة المضافة المستحقة',
    kind: GlAccountKind.liability,
    normalSide: GlNormalSide.credit,
  ),
  GlAccount(
    code: GlCodes.payables,
    name: 'الموردون',
    kind: GlAccountKind.liability,
    normalSide: GlNormalSide.credit,
  ),
  GlAccount(
    code: GlCodes.salariesPayable,
    name: 'رواتب مستحقة',
    kind: GlAccountKind.liability,
    normalSide: GlNormalSide.credit,
  ),
  GlAccount(
    code: GlCodes.capital,
    name: 'رأس المال',
    kind: GlAccountKind.equity,
    normalSide: GlNormalSide.credit,
  ),
  GlAccount(
    code: GlCodes.retainedEarnings,
    name: 'الأرباح المحتجزة',
    kind: GlAccountKind.equity,
    normalSide: GlNormalSide.credit,
  ),
  GlAccount(
    code: GlCodes.salesRevenue,
    name: 'إيرادات المبيعات',
    kind: GlAccountKind.revenue,
    normalSide: GlNormalSide.credit,
  ),
  GlAccount(
    code: GlCodes.salesDiscount,
    name: 'خصم مسموح به',
    kind: GlAccountKind.revenue,
    normalSide: GlNormalSide.debit,
  ),
  GlAccount(
    code: GlCodes.otherRevenue,
    name: 'إيرادات أخرى',
    kind: GlAccountKind.revenue,
    normalSide: GlNormalSide.credit,
  ),
  GlAccount(
    code: GlCodes.costOfSales,
    name: 'تكلفة المبيعات',
    kind: GlAccountKind.expense,
    normalSide: GlNormalSide.debit,
  ),
  GlAccount(
    code: GlCodes.generalExpense,
    name: 'مصروفات عمومية',
    kind: GlAccountKind.expense,
    normalSide: GlNormalSide.debit,
  ),
  GlAccount(
    code: GlCodes.payroll,
    name: 'الرواتب والأجور',
    kind: GlAccountKind.expense,
    normalSide: GlNormalSide.debit,
  ),
  GlAccount(
    code: GlCodes.rounding,
    name: 'فروق تقريب',
    kind: GlAccountKind.expense,
    normalSide: GlNormalSide.debit,
  ),
];
