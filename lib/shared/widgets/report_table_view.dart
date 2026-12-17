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
    this.onRowTap,
  });

  final List<String> headers;
  final List<List<String>> rows;

  /// أوزان الأعمدة. لو مش موجودة، كل الأعمدة بتتوزّع بالتساوي.
  final List<double>? flex;

  /// أعمدة بتتوسّط (زي عمود الترقيم «#»). الباقي محاذاة يمين.
  final List<int> centeredColumns;

  /// لو موجود، الضغط على أي خلية في الصف بيفتح تفاصيله (زي دفتر اليومية).
  final void Function(int rowIndex)? onRowTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    final Map<int, TableColumnWidth> widths = <int, TableColumnWidth>{
      for (int i = 0; i < headers.length; i++)
        i: FlexColumnWidth(
          (flex != null && i < flex!.length) ? flex![i] : 1,
        ),
    };

    // الجداول العريضة (دفتر اليومية ٧ أعمدة، ميزان المراجعة ٨) مش بتدخل في
    // عرض الموبايل، فبدل ما النص يتقصّ بنسيب الجدول يتزحلق أفقيًا بعرض أدنى
    // معقول لكل عمود.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double minWidth = headers.length * _minColumnWidth;
        final double width =
            constraints.maxWidth > minWidth ? constraints.maxWidth : minWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: ClipRRect(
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
          for (int r = 0; r < rows.length; r++)
            TableRow(
              children: <Widget>[
                for (int i = 0; i < headers.length; i++)
                  _cell(
                    i < rows[r].length ? _plain(rows[r][i]) : '',
                    align: centeredColumns.contains(i)
                        ? TextAlign.center
                        : TextAlign.right,
                    onTap: onRowTap == null ? null : () => onRowTap!(r),
                  ),
              ],
            ),
        ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// أقل عرض مقبول للعمود الواحد قبل ما الجدول يزحلق أفقيًا.
  static const double _minColumnWidth = 84;

  /// خلية التقارير بتيجي بالنص جاهز من الـdocument، ومنها المبالغ برمز
  /// العملة. على الشاشة بنشيل الرمز — الأرقام بس زي جدول الفواتير.
  static String _plain(String text) {
    final String symbol = AppFormatters.currencySymbol;
    if (symbol.isEmpty || !text.contains(symbol)) return text;
    return text.replaceAll(symbol, '').trim();
  }

  Widget _cell(String text,
      {bool bold = false,
      TextAlign align = TextAlign.right,
      VoidCallback? onTap}) {
    final Widget content = Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
      ),
      textAlign: align,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: content,
      ),
    );
  }
}
