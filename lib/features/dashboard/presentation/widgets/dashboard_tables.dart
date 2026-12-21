// lib/features/dashboard/presentation/widgets/dashboard_tables.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/dashboard_models.dart';
import 'dashboard_widgets.dart';

/// جدول أحدث الفواتير بأعمدة بنِسب ثابتة (15/22/17/12/14/20).
class DashRecentInvoices extends StatelessWidget {
  const DashRecentInvoices({super.key, required this.invoices, required this.totalCount});

  final List<RecentInvoiceRow> invoices;
  final int totalCount;

  static const List<double> _flex = <double>[20, 22, 13, 10, 15, 20];

  @override
  Widget build(BuildContext context) {
    return DashCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DashCardHeader(
            title: 'أحدث الفواتير',
            trailing: InkWell(
              onTap: () => context.go(AppRouter.salesPath),
              child: const Text(
                'عرض الكل ←',
                style: TextStyle(fontSize: AppFontSize.f10_5, fontWeight: FontWeight.w700, color: AppColors.tealInk),
              ),
            ),
          ),
          Container(
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: DashColors.lineSoft)),
            ),
            child: Row(
              children: <Widget>[
                Text(
                  '$totalCount فاتورة',
                  style: const TextStyle(fontSize: AppFontSize.f10, color: DashColors.mutedSoft),
                ),
              ],
            ),
          ),
          _HeaderRow(flex: _flex),
          Expanded(
            child: invoices.isEmpty
                ? const Center(
                    child: Text(
                      'مفيش فواتير في الفترة المختارة',
                      style: TextStyle(fontSize: AppFontSize.f11_5, color: DashColors.muted),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: invoices.length,
                    itemBuilder: (BuildContext context, int i) =>
                        _InvoiceRowView(invoice: invoices[i], flex: _flex, index: i),
                  ),
          ),
        ],
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.flex});

  final List<double> flex;

  @override
  Widget build(BuildContext context) {
    const TextStyle style = TextStyle(fontSize: AppFontSize.f10, fontWeight: FontWeight.w600, color: DashColors.muted);
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: const BoxDecoration(
        color: Color(0xFFFCFDFD),
        border: Border(bottom: BorderSide(color: DashColors.border)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(flex: flex[0].round(), child: const Text('رقم الفاتورة', style: style)),
          Expanded(flex: flex[1].round(), child: const Text('العميل', style: style)),
          Expanded(flex: flex[2].round(), child: const Text('الوقت', style: style)),
          Expanded(flex: flex[3].round(), child: const Text('الدفع', style: style)),
          Expanded(flex: flex[4].round(), child: const Text('الحالة', style: style)),
          Expanded(
            flex: flex[5].round(),
            child: const Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text('الإجمالي', style: style),
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceRowView extends StatelessWidget {
  const _InvoiceRowView({required this.invoice, required this.flex, required this.index});

  final RecentInvoiceRow invoice;
  final List<double> flex;
  final int index;

  @override
  Widget build(BuildContext context) {
    const TextStyle cell = TextStyle(fontSize: AppFontSize.f11_5, color: DashColors.text);
    return Container(
      height: 29,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: index.isEven ? const Color(0xFFFCFDFD) : AppColors.onBrand,
        border: const Border(bottom: BorderSide(color: DashColors.lineSoft)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: flex[0].round(),
            child: Text(
              invoice.number,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: AppFontSize.f11,
                fontWeight: FontWeight.w700,
                color: AppColors.tealInk,
              ),
            ),
          ),
          Expanded(
            flex: flex[1].round(),
            child: Text(
              invoice.customerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: cell,
            ),
          ),
          Expanded(
            flex: flex[2].round(),
            child: Text(
              AppFormatters.time(invoice.at),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: AppFontSize.f11, color: DashColors.muted),
            ),
          ),
          Expanded(
            flex: flex[3].round(),
            child: Text(
              invoice.methodLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: cell,
            ),
          ),
          Expanded(
            flex: flex[4].round(),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: DashPill(text: invoice.statusLabel, tone: invoice.statusTone),
            ),
          ),
          Expanded(
            flex: flex[5].round(),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                AppFormatters.moneyPlain(invoice.total),
                maxLines: 1,
                style: const TextStyle(
                  fontSize: AppFontSize.f11_5,
                  fontWeight: FontWeight.w700,
                  color: DashColors.text,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
