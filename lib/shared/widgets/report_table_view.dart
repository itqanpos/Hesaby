// lib/shared/widgets/report_table_view.dart

import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';

/// جدول التقارير على الشاشة — نفس ستايل جدول بنود الفاتورة.
///
/// التقارير كانت بتعرض صفوفها كروت؛ بقى لها جدول واحد مشترك: نفس الحدود،
/// نفس رأس الجدول بلون `surfaceContainerHighest`، نفس مقاس الخط والحشو،
/// والأرقام من غير رمز العملة ومحاذاة موحّدة (العملة بتظهر في الملخص اللي
/// فوق الجدول وفي الملف المطبوع).
///
/// نموذج الطباعة ([ReportTable]) بيفضل زي ما هو بالعملة — اللي بيتغيّر هنا
/// هو العرض على الشاشة بس.
class ReportTableView extends StatelessWidget {
  const ReportTableView({
    super.key,
    required this.headers,
    required this.rows,
    this.flex,
    this.centeredColumns = const <int>[0],
  });

  final List<String> headers;
  final List<List<String>> rows;

  /// أوزان الأعمدة. لو مش موجودة، كل الأعمدة بتتوزّع بالتساوي.
  final List<double>? flex;

  /// أعمدة بتتوسّط (زي عمود الترقيم «#»). الباقي محاذاة يمين.
  final List<int> centeredColumns;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    final Map<int, TableColumnWidth> widths = <int, TableColumnWidth>{
      for (int i = 0; i < headers.length; i++)
        i: FlexColumnWidth(
          (flex != null && i < flex!.length) ? flex![i] : 1,
        ),
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Table(
        border: TableBorder.all(color: scheme.outline, width: 1),
        columnWidths: widths,
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: <TableRow>[
          TableRow(
            decoration: BoxDecoration(color: scheme.surfaceContainerHighest),
            children: <Widget>[
              for (int i = 0; i < headers.length; i++)
                _cell(
                  headers[i],
                  bold: true,
                  align: centeredColumns.contains(i)
                      ? TextAlign.center
                      : TextAlign.right,
                ),
            ],
          ),
          for (final List<String> row in rows)
            TableRow(
              children: <Widget>[
                for (int i = 0; i < headers.length; i++)
                  _cell(
                    i < row.length ? _plain(row[i]) : '',
                    align: centeredColumns.contains(i)
                        ? TextAlign.center
                        : TextAlign.right,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// خلية التقارير بتيجي بالنص جاهز من الـdocument، ومنها المبالغ برمز
  /// العملة. على الشاشة بنشيل الرمز — الأرقام بس زي جدول الفواتير.
  static String _plain(String text) {
    final String symbol = AppFormatters.currencySymbol;
    if (symbol.isEmpty || !text.contains(symbol)) return text;
    return text.replaceAll(symbol, '').trim();
  }

  Widget _cell(String text,
      {bool bold = false, TextAlign align = TextAlign.right}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
        ),
        textAlign: align,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
