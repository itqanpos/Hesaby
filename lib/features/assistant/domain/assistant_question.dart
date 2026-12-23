// lib/features/assistant/domain/assistant_question.dart
//
// قايمة أسئلة المساعد — نسخة ثابتة (المجاني): مفيش ذكاء اصطناعي ولا API،
// قايمة معروفة والاختيارات بتتبني من بيانات الشركة.
//
// كل سؤال معلّم بمصدره: نفس provider التقرير اللي الشاشة بتقرا منه، عشان
// الرقم في المساعد يطابق الرقم في التقرير بالحرف.

import 'package:flutter/material.dart';

/// إدخال بيحتاجه السؤال قبل ما يجاوب.
enum AssistantInput {
  /// الفترة (النهاردة / الأسبوع / الشهر / مخصصة).
  period,

  /// مندوب معيّن.
  rep,

  /// عميل معيّن.
  customer,

  /// صنف معيّن.
  product,
}

/// مصدر الرقم — بيحدد إيه اللي بيتنفّذ لما السؤال يتسأل.
enum AssistantSource {
  /// `salesSummaryProvider` — ملخص المبيعات (نفس تقرير ملخص المبيعات).
  salesSummary,

  /// `report_rep_sales` — مبيعات كل مندوب.
  repSales,

  /// `report_collections` — تحصيلات الفترة.
  collections,

  /// `topProductsProvider`.
  topProducts,

  /// `lowStockProvider`.
  lowStock,

  /// `profitLossProvider`.
  profitLoss,

  /// `receivablesProvider`.
  receivables,

  /// رصيد عميل واحد — من `customersProvider`.
  customerBalance,

  /// مخزون صنف — من `inventoryBalancesProvider`.
  productStock,

  /// الخزنة/الوردية الحالية.
  currentShift,

  /// عهدة مندوب — من `custodyRepsProvider`.
  repCustody,
}

/// قسم في القايمة.
enum AssistantSection {
  sales('مبيعات'),
  money('تحصيلات ورصيد'),
  stock('مخزون'),
  profit('أرباح وخزنة');

  const AssistantSection(this.label);

  final String label;
}

@immutable
class AssistantQuestion {
  const AssistantQuestion({
    required this.id,
    required this.label,
    required this.hint,
    required this.icon,
    required this.section,
    required this.source,
    this.inputs = const <AssistantInput>{AssistantInput.period},
  });

  final String id;
  final String label;
  final String hint;
  final IconData icon;
  final AssistantSection section;
  final AssistantSource source;
  final Set<AssistantInput> inputs;
}

/// الأسئلة الاثنا عشر اللي محمد اعتمدها (وقايمة التقرير).
const List<AssistantQuestion> kAssistantQuestions = <AssistantQuestion>[
  AssistantQuestion(
    id: 'sales_today',
    label: 'مبيعات اليوم',
    hint: 'إجمالي النهاردة وعدد الفواتير',
    icon: Icons.today_outlined,
    section: AssistantSection.sales,
    source: AssistantSource.salesSummary,
    inputs: <AssistantInput>{},
  ),
  AssistantQuestion(
    id: 'sales_period',
    label: 'مبيعات فترة',
    hint: 'من تاريخ لتاريخ',
    icon: Icons.date_range_outlined,
    section: AssistantSection.sales,
    source: AssistantSource.salesSummary,
  ),
  AssistantQuestion(
    id: 'sales_rep',
    label: 'مبيعات مندوب',
    hint: 'مندوب معيّن وفترة',
    icon: Icons.person_outline,
    section: AssistantSection.sales,
    source: AssistantSource.repSales,
    inputs: <AssistantInput>{AssistantInput.rep, AssistantInput.period},
  ),
  AssistantQuestion(
    id: 'collections',
    label: 'تحصيلات',
    hint: 'اللي اتلم من العملاء',
    icon: Icons.payments_outlined,
    section: AssistantSection.money,
    source: AssistantSource.collections,
  ),
  AssistantQuestion(
    id: 'customer_balance',
    label: 'رصيد عميل',
    hint: 'العميل مديون بكام',
    icon: Icons.account_balance_wallet_outlined,
    section: AssistantSection.money,
    source: AssistantSource.customerBalance,
    inputs: <AssistantInput>{AssistantInput.customer},
  ),
  AssistantQuestion(
    id: 'debts',
    label: 'مديونيات',
    hint: 'أكبر العملاء اللي عليهم فلوس',
    icon: Icons.receipt_long_outlined,
    section: AssistantSection.money,
    source: AssistantSource.receivables,
    inputs: <AssistantInput>{},
  ),
  AssistantQuestion(
    id: 'product_stock',
    label: 'مخزون صنف',
    hint: 'كام قطعة في الفرع',
    icon: Icons.inventory_2_outlined,
    section: AssistantSection.stock,
    source: AssistantSource.productStock,
    inputs: <AssistantInput>{AssistantInput.product},
  ),
  AssistantQuestion(
    id: 'low_stock',
    label: 'أصناف ناقصة',
    hint: 'وصلت للحد الأدنى',
    icon: Icons.warning_amber_rounded,
    section: AssistantSection.stock,
    source: AssistantSource.lowStock,
    inputs: <AssistantInput>{},
  ),
  AssistantQuestion(
    id: 'top_products',
    label: 'أعلى أصناف',
    hint: 'الأكثر بيعًا في الفترة',
    icon: Icons.leaderboard_outlined,
    section: AssistantSection.stock,
    source: AssistantSource.topProducts,
  ),
  AssistantQuestion(
    id: 'period_profit',
    label: 'أرباح الفترة',
    hint: 'الربح الإجمالي قبل المصروفات',
    icon: Icons.trending_up,
    section: AssistantSection.profit,
    source: AssistantSource.profitLoss,
  ),
  AssistantQuestion(
    id: 'current_shift',
    label: 'خزنة / وردية حالية',
    hint: 'الكاش اللي في الدرج',
    icon: Icons.point_of_sale_outlined,
    section: AssistantSection.profit,
    source: AssistantSource.currentShift,
    inputs: <AssistantInput>{},
  ),
  AssistantQuestion(
    id: 'rep_custody',
    label: 'عهدة مندوب',
    hint: 'الفلوس اللي معاه',
    icon: Icons.badge_outlined,
    section: AssistantSection.profit,
    source: AssistantSource.repCustody,
    inputs: <AssistantInput>{AssistantInput.rep},
  ),
];
