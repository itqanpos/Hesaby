// lib/features/assistant/presentation/providers/assistant_providers.dart
//
// كل إجابة بتتجمّع من **نفس** provider التقرير اللي الشاشة بتقرا منه. مفيش
// حساب موازي في الواجهة: لو الرقم في التقرير اتغيّر، الرقم هنا بيتغيّر معاه.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/formatters.dart';
import '../../../cash/domain/entities/cash_entities.dart';
import '../../../cash/presentation/providers/cash_providers.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../custody/domain/entities/custody_dashboard.dart';
import '../../../custody/presentation/providers/custody_providers.dart';
import '../../../inventory/domain/entities/inventory_balance.dart';
import '../../../inventory/presentation/providers/inventory_providers.dart';
import '../../../reports/domain/entities/report_period.dart';
import '../../../reports/domain/entities/inventory_reports.dart';
import '../../../reports/domain/entities/financial_reports.dart';
import '../../../reports/domain/entities/sales_reports.dart';
import '../../../reports/presentation/providers/reports_providers.dart';
import '../../../sales/domain/entities/sale_entities.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../data/assistant_repository.dart';
import '../../domain/assistant_answer.dart';
import '../../domain/assistant_question.dart';

final Provider<AssistantRepository> assistantRepositoryProvider =
    Provider<AssistantRepository>((Ref ref) {
  return AssistantRepository(ref.watch(supabaseClientProvider));
});

/// طلب واحد للمساعد: السؤال + الاختيارات.
class AssistantRequest {
  const AssistantRequest({
    required this.questionId,
    this.period = const ReportPeriod(type: ReportPeriodType.today),
    this.repId,
    this.customerId,
    this.productId,
  });

  final String questionId;
  final ReportPeriod period;
  final String? repId;
  final String? customerId;
  final String? productId;

  @override
  bool operator ==(Object other) =>
      other is AssistantRequest &&
      other.questionId == questionId &&
      other.period.type == period.type &&
      other.period.customRange?.start == period.customRange?.start &&
      other.period.customRange?.end == period.customRange?.end &&
      other.repId == repId &&
      other.customerId == customerId &&
      other.productId == productId;

  @override
  int get hashCode => Object.hash(
        questionId,
        period.type,
        period.customRange?.start,
        period.customRange?.end,
        repId,
        customerId,
        productId,
      );
}

/// نص الفترة اللي بيتعرض تحت الرقم.
String assistantPeriodLabel(ReportPeriod period) {
  switch (period.type) {
    case ReportPeriodType.today:
      return 'النهاردة';
    case ReportPeriodType.thisWeek:
      return 'الأسبوع ده';
    case ReportPeriodType.thisMonth:
      return 'الشهر ده';
    case ReportPeriodType.custom:
      final DateTime? from = period.customRange?.start;
      final DateTime? to = period.customRange?.end;
      if (from == null || to == null) return 'فترة مخصصة';
      return '${AppFormatters.date(from)} إلى ${AppFormatters.date(to)}';
    case ReportPeriodType.thisYear:
      return 'السنة دي';
    case ReportPeriodType.last30Days:
      return 'آخر ٣٠ يوم';
    case ReportPeriodType.all:
      return 'كل الفترة';
  }
}

final FutureProviderFamily<AssistantAnswer, AssistantRequest>
    assistantAnswerProvider = FutureProvider.family<AssistantAnswer,
        AssistantRequest>((Ref ref, AssistantRequest request) async {
  final AssistantQuestion question = kAssistantQuestions
      .firstWhere((AssistantQuestion q) => q.id == request.questionId);
  final String title = question.label;
  final String? companyId = ref.watch(companyContextProvider).currentCompany?.id;

  switch (question.source) {
    case AssistantSource.salesSummary:
      final SalesSummary summary =
          await ref.watch(salesSummaryProvider(request.period).future);
      return AssistantAnswer(
        title: title,
        value: AppFormatters.moneyPlain(summary.totalSales),
        unit: 'ج.م',
        contextLine: '${summary.confirmedCount} فاتورة',
      );

    case AssistantSource.collections:
      if (companyId == null) {
        return AssistantAnswer.empty(
            title: title, contextLine: 'مفيش شركة مختارة');
      }
      final CollectionsResult result = await ref
          .watch(assistantRepositoryProvider)
          .collections(
            companyId: companyId,
            fromDate: request.period.fromDate,
            toDate: request.period.toDate,
          );
      return AssistantAnswer(
        title: title,
        value: AppFormatters.moneyPlain(result.total),
        unit: 'ج.م',
        contextLine: '${result.count} عملية تحصيل',
      );

    case AssistantSource.repSales:
      if (companyId == null) {
        return AssistantAnswer.empty(
            title: title, contextLine: 'مفيش شركة مختارة');
      }
      final List<RepSalesRow> rows =
          await ref.watch(assistantRepositoryProvider).repSales(
                companyId: companyId,
                fromDate: request.period.fromDate,
                toDate: request.period.toDate,
              );
      if (request.repId == null) {
        final double total =
            rows.fold<double>(0, (double sum, RepSalesRow r) => sum + r.total);
        return AssistantAnswer(
          title: title,
          value: AppFormatters.moneyPlain(total),
          unit: 'ج.م',
          contextLine: '${rows.length} مندوب',
        );
      }
      final Iterable<RepSalesRow> match =
          rows.where((RepSalesRow r) => r.salesRepId == request.repId);
      if (match.isEmpty) {
        return AssistantAnswer.empty(
            title: title, contextLine: 'مفيش مبيعات للمندوب ده في الفترة دي');
      }
      final RepSalesRow row = match.first;
      return AssistantAnswer(
        title: '$title — ${row.repName}',
        value: AppFormatters.moneyPlain(row.total),
        unit: 'ج.م',
        contextLine: '${row.count} فاتورة',
      );

    case AssistantSource.lowStock:
      final List<LowStockItem> items = await ref.watch(lowStockProvider.future);
      if (items.isEmpty) {
        return AssistantAnswer.empty(
            title: title, contextLine: 'مفيش صنف وصل للحد الأدنى');
      }
      return AssistantAnswer(
        title: title,
        value: items.length.toString(),
        unit: 'صنف',
        contextLine: 'أقل صنف: ${items.first.productName}',
      );

    case AssistantSource.topProducts:
      final List<TopProduct> products =
          await ref.watch(topProductsProvider(request.period).future);
      if (products.isEmpty) {
        return AssistantAnswer.empty(
            title: title, contextLine: 'مفيش مبيعات في الفترة دي');
      }
      final TopProduct first = products.first;
      return AssistantAnswer(
        title: '$title — ${first.productName}',
        value: AppFormatters.moneyPlain(first.totalRevenue),
        unit: 'ج.م',
        contextLine: '${first.totalQuantity.toStringAsFixed(0)} قطعة',
      );

    case AssistantSource.profitLoss:
      final ProfitLossSummary summary =
          await ref.watch(profitLossProvider(request.period).future);
      return AssistantAnswer(
        title: title,
        value: AppFormatters.moneyPlain(summary.grossProfit),
        unit: 'ج.م',
        contextLine:
            'إيراد ${AppFormatters.money(summary.netRevenue)} قبل المصروفات',
      );

    case AssistantSource.receivables:
      final ReceivablesReport report =
          await ref.watch(receivablesProvider.future);
      if (report.totalBalance <= 0) {
        return AssistantAnswer.empty(title: title, contextLine: 'مفيش مديونيات');
      }
      return AssistantAnswer(
        title: title,
        value: AppFormatters.moneyPlain(report.totalBalance),
        unit: 'ج.م',
        contextLine: '${report.customerCount} عميل عليهم فلوس',
      );

    case AssistantSource.customerBalance:
      if (request.customerId == null) {
        return AssistantAnswer.empty(title: title, contextLine: 'اختار عميل');
      }
      final List<Customer> customers =
          await ref.watch(customersProvider.future);
      final Iterable<Customer> match =
          customers.where((Customer c) => c.id == request.customerId);
      if (match.isEmpty) {
        return AssistantAnswer.empty(
            title: title, contextLine: 'العميل مش موجود');
      }
      final Customer customer = match.first;
      return AssistantAnswer(
        title: '$title — ${customer.name}',
        value: AppFormatters.moneyPlain(customer.balance),
        unit: 'ج.م',
        contextLine: customer.balance > 0 ? 'مديون للشركة' : 'مفيش عليه مديونية',
      );

    case AssistantSource.productStock:
      final String? branchId =
          ref.watch(companyContextProvider).currentBranch?.id;
      if (branchId == null || request.productId == null) {
        return AssistantAnswer.empty(title: title, contextLine: 'اختار صنف');
      }
      final List<InventoryBalance> balances =
          await ref.watch(inventoryBalancesProvider(branchId).future);
      final Iterable<InventoryBalance> match = balances
          .where((InventoryBalance b) => b.productId == request.productId);
      if (match.isEmpty) {
        return AssistantAnswer.empty(
            title: title, contextLine: 'الصنف مش في الفرع');
      }
      final InventoryBalance balance = match.first;
      return AssistantAnswer(
        title: title,
        value: balance.quantityOnHand.toStringAsFixed(0),
        unit: 'قطعة',
        contextLine: 'في الفرع الحالي',
      );

    case AssistantSource.currentShift:
      final Shift? shift = await ref.watch(activeShiftProvider.future);
      if (shift == null) {
        return AssistantAnswer.empty(
            title: title, contextLine: 'مفيش وردية مفتوحة دلوقتي');
      }
      return AssistantAnswer(
        title: title,
        value: AppFormatters.moneyPlain(shift.openingBalance),
        unit: 'ج.م',
        contextLine:
            'وردية مفتوحة · بداية ${AppFormatters.date(shift.openedAt)}',
      );

    case AssistantSource.repCustody:
      final List<CustodyRepSummary> reps =
          await ref.watch(custodyRepsProvider.future);
      if (reps.isEmpty) {
        return AssistantAnswer.empty(title: title, contextLine: 'مفيش مناديب');
      }
      if (request.repId == null) {
        final double total = reps.fold<double>(
            0, (double sum, CustodyRepSummary r) => sum + r.cashBalance);
        return AssistantAnswer(
          title: title,
          value: AppFormatters.moneyPlain(total),
          unit: 'ج.م',
          contextLine: '${reps.length} مندوب',
        );
      }
      final Iterable<CustodyRepSummary> match =
          reps.where((CustodyRepSummary r) => r.salesRepId == request.repId);
      if (match.isEmpty) {
        return AssistantAnswer.empty(
            title: title, contextLine: 'المندوب مش موجود');
      }
      final CustodyRepSummary rep = match.first;
      return AssistantAnswer(
        title: '$title — ${rep.fullName}',
        value: AppFormatters.moneyPlain(rep.cashBalance),
        unit: 'ج.م',
        contextLine: '${rep.totalStockQty.toStringAsFixed(0)} قطعة معاه',
      );
  }
});
