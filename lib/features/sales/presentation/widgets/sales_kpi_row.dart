// lib/features/sales/presentation/widgets/sales_kpi_row.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../providers/sales_providers.dart';
import '../../domain/sales_kpi_error.dart';
import '../../domain/sales_kpi_text.dart';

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
    this.serverUncollectedAllTime,
    this.onRetryUncollected,
    this.serverDayMonth,
    this.onRetryDayMonth,
  });

  /// Server-side «غير محصل» aggregate. Null value means the RPC has not
  /// answered yet or returned nothing; an error state means it failed. Neither
  /// case falls back to the loaded rows.
  final AsyncValue<SalesUncollectedTotals?>? serverUncollected;

  /// نفس الـaggregate بس على كل الفترات. بيتطرح منه رقم الشهر عشان السطر
  /// اللي تحت الكارت يقول للمستخدم إن فيه مستحق قديم مش داخل فلتر الشهر —
  /// من غير ما نغيّر رقم الكارت نفسه.
  final AsyncValue<SalesUncollectedTotals?>? serverUncollectedAllTime;

  /// Invalidate the «غير محصل» RPC, used by the card's retry.
  final VoidCallback? onRetryUncollected;

  /// Server-side «اليوم» and «هذا الشهر». Same rule as «غير محصل»: no local
  /// fallback. A number summed from the loaded page is not a total, so the
  /// cards show an explicit gap instead.
  final AsyncValue<SalesDayMonthTotals?>? serverDayMonth;

  /// Invalidate the «اليوم»/«هذا الشهر» RPC, used by the cards' retry.
  final VoidCallback? onRetryDayMonth;

  @override
  Widget build(BuildContext context) {
    final SalesDayMonthTotals? dayMonth = serverDayMonth?.valueOrNull;
    final bool dayMonthFailed = serverDayMonth?.hasError ?? false;
    final String monthValue;
    final String monthSubtitle;
    // المبلغ بيتعرض من غير «ج.م» جوه نفس النص: الوحدة عنصر تاني أصغر جنبه،
    // فالكارت بيقدر يعرض رقم أكبر بدل ما يقصّه بـ«…».
    final String moneyUnit = AppFormatters.amountSymbol;
    if (dayMonthFailed) {
      monthValue = '—';
      // السبب بكلمتين بدل «تعذّر التحميل»: المستخدم بيبعت سكرين، والسبب
      // بيبقى باين من الصورة.
      monthSubtitle = _failureLabel(serverDayMonth);
    } else if (dayMonth == null) {
      final bool loading = serverDayMonth?.isLoading ?? false;
      monthValue = '—';
      monthSubtitle = loading ? 'جارٍ التحميل…' : 'تعذّر التحميل';
    } else {
      monthValue = AppFormatters.moneyPlain(dayMonth.monthTotal);
      // الرقم لوحده تحت «مبيعات» كان بيتقري كعدد الفواتير كلها. بنقول
      // صريح إنه عدد فواتير الشهر، ومكانه في وصف الكارت.
      monthSubtitle = monthInvoicesLabel(dayMonth.monthCount);
    }
    final SalesUncollectedTotals? uncollected = serverUncollected?.valueOrNull;
    final bool uncollectedFailed = serverUncollected?.hasError ?? false;
    final String uncollectedValue;
    final String uncollectedSubtitle;
    if (uncollectedFailed) {
      uncollectedValue = '—';
      uncollectedSubtitle = _failureLabel(serverUncollected);
    } else if (uncollected == null) {
      uncollectedValue = '—';
      // Loading and "answered with nothing" are different states. Treating
      // them the same left the card on «جارٍ التحميل…» forever when the RPC
      // came back empty.
      uncollectedSubtitle = (serverUncollected?.isLoading ?? false)
          ? 'جارٍ التحميل…'
          : 'تعذّر التحميل';
    } else {
      uncollectedValue = AppFormatters.moneyPlain(uncollected.total);
      // معلومة واحدة قصيرة: عدد الفواتير. الفترة نفسها ظاهرة في فلتر
      // القايمة فوق، ومكانها مش سطر الكارت.
      // وده عدد الفواتير اللي عليها متبقي — مش عدد الفواتير. الفرق بين
      // الرقمين هو اللي كان بيخلي رقمين مختلفين يبانوا لنفس الحاجة.
      uncollectedSubtitle =
          uncollectedInvoicesSubtitle(uncollected.count) ?? '';
    }

    final SalesUncollectedTotals? uncollectedAllTime =
        serverUncollectedAllTime?.valueOrNull;
    // الفرق بين إجمالي كل الفترات ورقم الشهر: مستحق على فواتير خارج الشهر.
    final double outsideMonth =
        (uncollectedAllTime?.total ?? 0) - (uncollected?.total ?? 0);

    // ٣ كروت صغيرة فوق البحث: مبيعات · مدفوع · متبقي.
    // الأرقام من الـRPCs نفسها بنفس فلترة الشهر — مفيش أي رقم محسوب هنا.
    final String paidValue = dayMonth?.monthPaid == null
        ? '—'
        : AppFormatters.moneyPlain(dayMonth!.monthPaid!);
    final String paidSubtitle =
        dayMonth?.monthPaid == null ? 'غير متاح' : 'الشهر';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // الكروت التلاتة بنفس الطول: الوصف ممكن ياخد سطر أو سطرين، ومن غير
        // كده كارت «مدفوع» اللي وصفه كلمة واحدة يبقى أقصر من اللي جنبه.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: GestureDetector(
                  onTap: dayMonthFailed ? onRetryDayMonth : null,
                  child: _KpiCard(
                    icon: Icons.point_of_sale_outlined,
                    iconColor: AppColors.accent,
                    label: 'مبيعات',
                    value: monthValue,
                    unit: monthValue == '—' ? '' : moneyUnit,
                    subtitle: monthSubtitle,
                    emphasize: (dayMonth?.monthTotal ?? 0) > 0,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: GestureDetector(
                  onTap: dayMonthFailed ? onRetryDayMonth : null,
                  child: _KpiCard(
                    icon: Icons.payments_outlined,
                    iconColor: AppColors.success,
                    label: 'مدفوع',
                    value: paidValue,
                    unit: paidValue == '—' ? '' : moneyUnit,
                    subtitle: paidSubtitle,
                    emphasize: (dayMonth?.monthPaid ?? 0) > 0,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: GestureDetector(
                  onTap: uncollectedFailed ? onRetryUncollected : null,
                  child: _KpiCard(
                    icon: Icons.account_balance_wallet_outlined,
                    iconColor: AppColors.warning,
                    label: 'متبقي',
                    value: uncollectedValue,
                    unit: uncollectedValue == '—' ? '' : moneyUnit,
                    subtitle: uncollectedSubtitle,
                    emphasize: (uncollected?.total ?? 0) > 0,
                  ),
                ),
              ),
            ],
          ),
        ),
        // «متبقي» = مستحق فواتير الشهر بعد خصم الإشعارات الدائنة على فواتيرها،
        // فبنقول الخصم بدل ما الرقم يبان أقل من مجموع المبيعات من غير سبب.
        if ((uncollected?.creditNotesTotal ?? 0) > 0.005)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s6, right: AppSpacing.s4),
            child: Row(
              children: <Widget>[
                const Icon(Icons.info_outline,
                    size: 14, color: AppColors.meta),
                const SizedBox(width: AppSpacing.s4),
                Expanded(
                  child: Text(
                    'منها إشعارات دائنة '
                    '${AppFormatters.money(uncollected!.creditNotesTotal)}',
                    style:
                        const TextStyle(fontSize: AppFontSize.f12, color: AppColors.meta),
                  ),
                ),
              ],
            ),
          ),
        // المستحق على فواتير خارج الشهر: رقم الكارت على الشهر زي الكارتين
        // اللي جنبه، والسطر ده بيفسّر ليه الرقم الكلي أكبر منه.
        if (outsideMonth > 0.005)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s6, right: AppSpacing.s4),
            child: Row(
              children: <Widget>[
                const Icon(Icons.history,
                    size: 14, color: AppColors.meta),
                const SizedBox(width: AppSpacing.s4),
                Expanded(
                  child: Text(
                    'منها ${AppFormatters.money(outsideMonth)} '
                    'مستحق على فواتير خارج الشهر',
                    style:
                        const TextStyle(fontSize: AppFontSize.f12, color: AppColors.meta),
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
    this.unit = '',
    this.emphasize = false,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  /// الرقم لوحده من غير وحدة العملة — بيتقصّش أبدًا.
  final String value;

  /// وحدة العملة («ج.م»)، بتتعرض أصغر جنب الرقم. فاضية لما الرقم يبقى «—».
  final String unit;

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
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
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
                const SizedBox(width: AppSpacing.s8),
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
            const SizedBox(height: AppSpacing.s8),
            // الرقم مالوش ellipsis خالص: لو ضاق المكان بيتصغّر بشويش
            // (scaleDown) بدل ما يتقص. الوحدة جوه نفس النص عشان تتصغّر معاه
            // وتحافظ على السطر الأساسي.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    TextSpan(
                      text: value,
                      style: TextStyle(
                        fontSize: AppColors.typeSummaryValue,
                        fontWeight: FontWeight.w800,
                        color: emphasize ? iconColor : scheme.onSurface,
                      ),
                    ),
                    if (unit.isNotEmpty)
                      TextSpan(
                        text: ' $unit',
                        style: TextStyle(
                          fontSize: AppColors.typeSummaryHint,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                maxLines: 1,
                softWrap: false,
              ),
            ),
            if (subtitle.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.s2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: AppColors.typeItemMeta,
                  color: scheme.onSurfaceVariant,
                ),
                // الوصف بيقول بيعدّ إيه، وميصحّش يتقصّ خالص: مفيش ellipsis،
                // والسقف ٣ سطور عشان أطول جملة («لا فواتير هذا الشهر») تدخل
                // كاملة حتى في أضيق خط وأضيق عرض. على الجهاز بتدخل في سطرين.
                maxLines: 3,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// كلمتين تتعرض في الكارت لما التحميل يفشل. أي خطأ مش مغلّف بيتقال عنه «خطأ»،
/// ونصه الأصلي في اللوج (`SalesKpiError.logLine`).
String _failureLabel(AsyncValue<Object?>? value) {
  final Object? error = value?.error;
  if (error is SalesKpiError) {
    return error.label;
  }
  return 'خطأ';
}
