// lib/features/sales/presentation/widgets/sales_kpi_row.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../providers/sales_providers.dart';

/// A 2×2 grid of KPI cards shown at the top of the sales page. Every card is
/// server-backed; none of them is computed from the rows the list has loaded.
///
/// «غير محصل على الفواتير» comes **only** from the server aggregate, so it
/// covers every confirmed invoice in the period instead of the page loaded in
/// the list. It has no local fallback: summing the loaded rows gave a number
/// that grew with «تحميل المزيد» and ignored the status filter, which is how a
/// cashier saw 4,219.25 turn into 10,439.00 on one more page. When the RPC is
/// unavailable the card says so and offers a retry.
///
/// It is the unpaid amount on the invoices, not the customer's balance: a
/// credit note lowers the balance without lowering the invoice. The other
/// three KPIs come from `dashboard_totals` for the same reason: a number
/// summed from the loaded page is not a total.
///
/// Numbers are rendered with [AppFormatters] so they always use Latin
/// digits, even when the locale would otherwise default to Arabic-Indic.
class SalesKpiRow extends StatelessWidget {
  const SalesKpiRow({
    super.key,
    this.serverUncollected,
    this.onRetryUncollected,
    this.serverDayMonth,
    this.onRetryDayMonth,
    this.periodLabel,
  });

  /// Server-side «غير محصل» aggregate. Null value means the RPC has not
  /// answered yet or returned nothing; an error state means it failed. Neither
  /// case falls back to the loaded rows.
  final AsyncValue<SalesUncollectedTotals?>? serverUncollected;

  /// Invalidate the «غير محصل» RPC, used by the card's retry.
  final VoidCallback? onRetryUncollected;

  /// Server-side «اليوم» and «هذا الشهر». Same rule as «غير محصل»: no local
  /// fallback. A number summed from the loaded page is not a total, so the
  /// cards show an explicit gap instead.
  final AsyncValue<SalesDayMonthTotals?>? serverDayMonth;

  /// Invalidate the «اليوم»/«هذا الشهر» RPC, used by the cards' retry.
  final VoidCallback? onRetryDayMonth;

  /// The period the «غير محصل» card covers, e.g. «كل الفترات» or
  /// «01/12/2026 - 12/12/2026». Shown on the card so the number is never read
  /// as covering a different period than the list under it.
  final String? periodLabel;

  @override
  Widget build(BuildContext context) {
    final SalesDayMonthTotals? dayMonth = serverDayMonth?.valueOrNull;
    final bool dayMonthFailed = serverDayMonth?.hasError ?? false;
    final String monthValue;
    final String monthSubtitle;
    if (dayMonthFailed) {
      monthValue = '—';
      monthSubtitle = 'تعذّر التحميل — اضغط للتحديث';
    } else if (dayMonth == null) {
      final bool loading = serverDayMonth?.isLoading ?? false;
      monthValue = '—';
      monthSubtitle =
          loading ? 'جارٍ التحميل…' : 'تعذّر التحميل — اضغط للتحديث';
    } else {
      monthValue = AppFormatters.money(dayMonth.monthTotal);
      monthSubtitle = '${AppFormatters.integer(dayMonth.monthCount)} فاتورة';
    }
    final SalesUncollectedTotals? uncollected = serverUncollected?.valueOrNull;
    final bool uncollectedFailed = serverUncollected?.hasError ?? false;
    final String uncollectedValue;
    final String uncollectedSubtitle;
    if (uncollectedFailed) {
      uncollectedValue = '—';
      uncollectedSubtitle = 'تعذّر تحميل الإجمالي — اضغط للتحديث';
    } else if (uncollected == null) {
      uncollectedValue = '—';
      // Loading and "answered with nothing" are different states. Treating
      // them the same left the card on «جارٍ التحميل…» forever when the RPC
      // came back empty.
      uncollectedSubtitle = (serverUncollected?.isLoading ?? false)
          ? 'جارٍ التحميل…'
          : 'تعذّر تحميل الإجمالي — اضغط للتحديث';
    } else {
      uncollectedValue = AppFormatters.money(uncollected.total);
      uncollectedSubtitle = periodLabel == null
          ? '${AppFormatters.integer(uncollected.count)} فاتورة'
          : '${AppFormatters.integer(uncollected.count)} فاتورة • $periodLabel';
    }

    // ٣ كروت صغيرة فوق البحث: مبيعات · مدفوع · متبقي.
    // الأرقام من الـRPCs نفسها بنفس فلترة الشهر — مفيش أي رقم محسوب هنا.
    final String paidValue = dayMonth?.monthPaid == null
        ? '—'
        : AppFormatters.money(dayMonth!.monthPaid!);
    final String paidSubtitle =
        dayMonth?.monthPaid == null ? 'غير متاح من السيرفر' : 'الشهر';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: GestureDetector(
                onTap: dayMonthFailed ? onRetryDayMonth : null,
                child: _KpiCard(
                  icon: Icons.point_of_sale_outlined,
                  iconColor: const Color(0xFF1D4ED8),
                  label: 'مبيعات',
                  value: monthValue,
                  subtitle: monthSubtitle,
                  emphasize: (dayMonth?.monthTotal ?? 0) > 0,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                onTap: dayMonthFailed ? onRetryDayMonth : null,
                child: _KpiCard(
                  icon: Icons.payments_outlined,
                  iconColor: const Color(0xFF0E7440),
                  label: 'مدفوع',
                  value: paidValue,
                  subtitle: paidSubtitle,
                  emphasize: (dayMonth?.monthPaid ?? 0) > 0,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                onTap: uncollectedFailed ? onRetryUncollected : null,
                child: _KpiCard(
                  icon: Icons.account_balance_wallet_outlined,
                  iconColor: const Color(0xFF9C560A),
                  label: 'متبقي',
                  value: uncollectedValue,
                  subtitle: uncollectedSubtitle,
                  emphasize: (uncollected?.total ?? 0) > 0,
                ),
              ),
            ),
          ],
        ),
        // «متبقي» = مستحق الفواتير ناقص الإشعارات الدائنة، فبنقول الخصم بدل
        // ما الرقم يبان أقل من مجموع المبيعات من غير سبب.
        if ((uncollected?.creditNotesTotal ?? 0) > 0.005)
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 4),
            child: Row(
              children: <Widget>[
                const Icon(Icons.info_outline,
                    size: 14, color: Color(0xFF6B7783)),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'منها إشعارات دائنة '
                    '${AppFormatters.money(uncollected!.creditNotesTotal)}',
                    style:
                        const TextStyle(fontSize: 12, color: Color(0xFF6B7783)),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ============================================================================
// Aggregation
// ============================================================================

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.subtitle,
    this.emphasize = false,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String subtitle;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: emphasize
              ? iconColor.withValues(alpha: 0.5)
              : scheme.outlineVariant,
          width: emphasize ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 15, color: iconColor),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: emphasize ? iconColor : scheme.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
