// lib/shared/widgets/invoice_items_table.dart

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../l10n/app_localizations.dart';

/// صف واحد في جدول بنود الفاتورة.
///
/// الجدول مشترك بين شاشة تفاصيل الفاتورة وديالوج «بنود الفاتورة الحالية» في
/// نقطة البيع، فالصف بيوصف البيانات المطبوعة بس — كل شاشة بتحوّل بياناتها
/// (SaleItem أو PosCartLine) للشكل ده.
class InvoiceItemRow {
  const InvoiceItemRow({
    required this.name,
    required this.quantityLabel,
    required this.unitPrice,
    required this.lineTotal,
    this.contentsLabel,
  });

  /// اسم الصنف زي ما بيتعرض.
  final String name;

  /// الكمية مع الوحدة جاهزة للعرض («5 كجم»).
  final String quantityLabel;

  /// سعر الوحدة — بيتعرض رقم بس؛ رمز العملة بيظهر مرة واحدة في الملخص.
  final double unitPrice;

  /// إجمالي البند.
  final double lineTotal;

  /// محتويات «الكرتونة المشكّلة» — بتظهر تحت اسم الصنف بخط أصغر.
  final String? contentsLabel;
}

/// جدول بنود الفاتورة: م · الصنف · الكمية · السعر · الإجمالي.
///
/// نفس الأعمدة والمحاذاة والستايل في كل مكان بيتعرض فيه جدول بنود، عشان
/// الأرقام تتحرك بنفس الشكل على الموبايل والديسكتوب.
class InvoiceItemsTable extends StatelessWidget {
  const InvoiceItemsTable({super.key, required this.rows});

  final List<InvoiceItemRow> rows;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Table(
        border: TableBorder.all(color: scheme.outline, width: 1),
        columnWidths: const <int, TableColumnWidth>{
          0: FixedColumnWidth(30), // م
          1: FlexColumnWidth(3), // الصنف
          2: FlexColumnWidth(1.5), // الكمية
          3: FlexColumnWidth(1.5), // السعر
          4: FlexColumnWidth(1.8), // الإجمالي
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: <TableRow>[
          // Header Row
          TableRow(
            decoration: BoxDecoration(color: scheme.surfaceContainerHighest),
            children: <Widget>[
              _cell(L10n.current.text, bold: true, align: TextAlign.center),
              _cell(L10n.current.item, bold: true, align: TextAlign.right),
              _cell(L10n.current.quantity, bold: true, align: TextAlign.center),
              _cell(L10n.current.price, bold: true, align: TextAlign.right),
              _cell(L10n.current.total, bold: true, align: TextAlign.right),
            ],
          ),
          // Data Rows
          for (int i = 0; i < rows.length; i++)
            TableRow(
              children: <Widget>[
                _cell('${i + 1}', align: TextAlign.center),
                _nameCell(rows[i]),
                _cell(rows[i].quantityLabel, align: TextAlign.center),
                _cell(AppFormatters.moneyPlain(rows[i].unitPrice),
                    align: TextAlign.right),
                _cell(AppFormatters.moneyPlain(rows[i].lineTotal),
                    bold: true, align: TextAlign.right),
              ],
            ),
        ],
      ),
    );
  }

  Widget _nameCell(InvoiceItemRow row) {
    final String? contents = row.contentsLabel;
    if (contents == null || contents.trim().isEmpty) {
      return _cell(row.name, align: TextAlign.right);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s4, vertical: AppSpacing.s10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            row.name,
            style: const TextStyle(fontSize: AppFontSize.f12),
            textAlign: TextAlign.right,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.s2),
          Text(
            'داخل الكرتونة: $contents',
            style: const TextStyle(
              fontSize: AppFontSize.f10,
              color: AppColors.mutedSlate,
            ),
            textAlign: TextAlign.right,
          ),
        ],
      ),
    );
  }

  Widget _cell(String text,
      {bool bold = false, TextAlign align = TextAlign.right}) {
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s4, vertical: AppSpacing.s10),
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppFontSize.f12,
          fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
        ),
        textAlign: align,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// صف إجمالي: المجموع الفرعي / الخصم / الإجمالي.
///
/// نفس ستايل صفوف كارت الإجماليات في تفاصيل الفاتورة، مستخدم في الديالوجات
/// اللي بتعرض ملخص قصير.
class InvoiceTotalsRow extends StatelessWidget {
  const InvoiceTotalsRow({
    super.key,
    required this.label,
    required this.value,
    this.emphasized = false,
    this.color,
  });

  final String label;
  final String value;
  final bool emphasized;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: emphasized ? FontWeight.bold : FontWeight.normal,
                color: color,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: emphasized ? FontWeight.bold : FontWeight.normal,
              fontSize: emphasized ? 16 : 14,
              color: color ?? (emphasized ? scheme.primary : null),
            ),
          ),
        ],
      ),
    );
  }
}
