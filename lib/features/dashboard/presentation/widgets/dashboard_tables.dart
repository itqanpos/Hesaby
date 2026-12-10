// lib/features/dashboard/presentation/widgets/dashboard_tables.dart

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/dashboard_models.dart';
import 'dashboard_widgets.dart';

/// جدول أحدث الفواتير.
class DashRecentInvoices extends StatelessWidget {
  const DashRecentInvoices({
    super.key,
    required this.invoices,
    required this.totalCount,
  });

  final List<RecentInvoiceRow> invoices;
  final int totalCount;

  @override
  Widget build(BuildContext context) {
    if (invoices.isEmpty) {
      return const SizedBox(
        height: 120,
        child: Center(
          child: Text('مفيش فواتير في الفترة المختارة',
              style: TextStyle(fontSize: 12, color: DashColors.muted)),
        ),
      );
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // تحت 430 بكسل الأعمدة الثابتة بتزحم الصف، فنحوّل الفاتورة لكارت صغير.
        final bool compact = constraints.maxWidth < 430;
        final Widget footer = totalCount > invoices.length
            ? Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'معروض ${invoices.length} من $totalCount فاتورة',
                    style: const TextStyle(fontSize: 10.5, color: DashColors.muted),
                  ),
                ),
              )
            : const SizedBox.shrink();

        if (compact) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final RecentInvoiceRow invoice in invoices) ...<Widget>[
                _InvoiceTile(invoice: invoice),
                const SizedBox(height: 6),
              ],
              footer,
            ],
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const _InvoiceHeaderRow(),
            const Divider(height: 12, color: DashColors.border),
            for (final RecentInvoiceRow invoice in invoices) ...<Widget>[
              _InvoiceRow(invoice: invoice),
              const SizedBox(height: 2),
            ],
            footer,
          ],
        );
      },
    );
  }
}

/// نسخة الموبايل من صف الفاتورة: بلا أعمدة ثابتة، فالرقم والعميل والوقت
/// والإجمالي بيفضلوا مقروءين على عرض صغير.
class _InvoiceTile extends StatelessWidget {
  const _InvoiceTile({required this.invoice});

  final RecentInvoiceRow invoice;

  @override
  Widget build(BuildContext context) {
    final (Color background, Color foreground) = _InvoiceRow._statusColors(invoice.status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DashColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                invoice.number,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: DashColors.purple,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  invoice.statusLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: foreground,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                AppFormatters.moneyPlain(invoice.total),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF12201E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            invoice.customerName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF1D2A28)),
          ),
          const SizedBox(height: 3),
          Row(
            children: <Widget>[
              Icon(
                switch (invoice.method) {
                  'cash' => Icons.payments_outlined,
                  'card' => Icons.credit_card,
                  'instapay' => Icons.phone_iphone,
                  _ => Icons.schedule,
                },
                size: 13,
                color: DashColors.muted,
              ),
              const SizedBox(width: 4),
              Text(
                invoice.methodLabel,
                style: const TextStyle(fontSize: 11, color: Color(0xFF44514F)),
              ),
              const SizedBox(width: 10),
              Text(
                AppFormatters.time(invoice.at),
                style: const TextStyle(fontSize: 11, color: DashColors.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InvoiceHeaderRow extends StatelessWidget {
  const _InvoiceHeaderRow();

  @override
  Widget build(BuildContext context) {
    const TextStyle style = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      color: DashColors.muted,
    );
    return Row(
      children: const <Widget>[
        SizedBox(width: 92, child: Text('رقم الفاتورة', style: style)),
        Expanded(flex: 3, child: Text('العميل', style: style)),
        Expanded(flex: 2, child: Text('الوقت', style: style)),
        Expanded(flex: 2, child: Text('طريقة الدفع', style: style)),
        SizedBox(width: 74, child: Text('الحالة', style: style)),
        SizedBox(
          width: 88,
          child: Text('الإجمالي', style: style, textAlign: TextAlign.end),
        ),
      ],
    );
  }
}

class _InvoiceRow extends StatelessWidget {
  const _InvoiceRow({required this.invoice});

  final RecentInvoiceRow invoice;

  static (Color, Color) _statusColors(String status) => switch (status) {
        'confirmed' => (const Color(0xFFE6F4EA), AppColors.success),
        'cancelled' => (const Color(0xFFFDECEA), AppColors.danger),
        _ => (const Color(0xFFFDF2E6), AppColors.warning),
      };

  @override
  Widget build(BuildContext context) {
    final (Color background, Color foreground) = _statusColors(invoice.status);
    const TextStyle cell = TextStyle(fontSize: 11.5, color: Color(0xFF1D2A28));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Text(
              invoice.number,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: DashColors.purple,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              invoice.customerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: cell,
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              AppFormatters.time(invoice.at),
              style: const TextStyle(fontSize: 11.5, color: DashColors.muted),
            ),
          ),
          Expanded(
            flex: 2,
            child: Row(
              children: <Widget>[
                Icon(
                  switch (invoice.method) {
                    'cash' => Icons.payments_outlined,
                    'card' => Icons.credit_card,
                    'instapay' => Icons.phone_iphone,
                    _ => Icons.schedule,
                  },
                  size: 13,
                  color: DashColors.muted,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    invoice.methodLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF44514F)),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 74,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  invoice.statusLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: foreground,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 88,
            child: Text(
              AppFormatters.moneyPlain(invoice.total),
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF12201E),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// كارت ملخص الوردية: الدرج من فتحه لحد المتوقع فيه دلوقتي.
class DashShiftCard extends StatelessWidget {
  const DashShiftCard({super.key, required this.drawer});

  final DrawerSummary? drawer;

  @override
  Widget build(BuildContext context) {
    final DrawerSummary? data = drawer;
    if (data == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const DashCardTitle(title: 'ملخص الوردية', icon: Icons.point_of_sale_outlined),
          const SizedBox(height: 16),
          const Text(
            'مفيش وردية مفتوحة دلوقتي',
            style: TextStyle(fontSize: 12, color: DashColors.muted),
          ),
          const SizedBox(height: 6),
          Text(
            'افتح وردية من الخزنة عشان الدرج يتحسب هنا',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: DashColors.muted.withValues(alpha: 0.8)),
          ),
        ],
      );
    }

    final double? difference = data.difference;
    final bool matches = difference != null && difference.abs() < 0.01;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(
              child: DashCardTitle(title: 'ملخص الوردية', icon: Icons.point_of_sale_outlined),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: data.isOpen ? const Color(0xFFE6F4EA) : const Color(0xFFEDF1F0),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                data.isOpen ? 'مفتوحة' : 'مقفولة',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: data.isOpen ? AppColors.success : DashColors.muted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _ShiftRow(label: 'الكاشير', value: data.cashierName, bold: true),
        _ShiftRow(label: 'بداية الوردية', value: AppFormatters.time(data.openedAt)),
        _ShiftRow(label: 'فتح الخزنة', value: AppFormatters.money(data.openingBalance)),
        _ShiftRow(label: 'داخل الوردية', value: AppFormatters.money(data.cashIn), positive: true),
        _ShiftRow(label: 'خارج الوردية', value: AppFormatters.money(data.cashOut), negative: true),
        const Divider(height: 16, color: DashColors.border),
        _ShiftRow(
          label: 'المتوقع في الدرج',
          value: AppFormatters.money(data.expected),
          bold: true,
          valueColor: AppColors.brandPrimary,
        ),
        if (data.counted != null)
          _ShiftRow(label: 'المالي المعدود', value: AppFormatters.money(data.counted!)),
        if (difference != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: matches ? const Color(0xFFE6F4EA) : const Color(0xFFFDECEA),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    matches ? Icons.check_circle_outline : Icons.error_outline,
                    size: 14,
                    color: matches ? AppColors.success : AppColors.danger,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      matches
                          ? 'الدرج مطابق للمتوقع'
                          : 'فرق ${AppFormatters.money(difference.abs())}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: matches ? AppColors.success : AppColors.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ShiftRow extends StatelessWidget {
  const _ShiftRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.positive = false,
    this.negative = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool bold;
  final bool positive;
  final bool negative;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    Color color = const Color(0xFF1D2A28);
    if (positive) color = AppColors.success;
    if (negative) color = AppColors.danger;
    if (valueColor != null) color = valueColor!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: DashColors.muted),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 12.5 : 11.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
