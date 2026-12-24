// lib/shared/widgets/report_table_view.dart

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../layouts/page_action.dart';
import 'row_actions.dart';

/// جدول التقارير على الشاشة — نفس ستايل جدول بنود الفاتورة.
///
/// التقارير كانت بتعرض صفوفها كروت؛ بقى لها جدول واحد مشترك: نفس الحدود،
/// نفس رأس الجدول بلون `surfaceContainerHighest`، نفس مقاس الخط والحشو،
/// والأرقام من غير رمز العملة ومحاذاة موحّدة (العملة بتظهر في الملخص اللي
/// فوق الجدول وفي الملف المطبوع).
///
/// نموذج الطباعة ([ReportTable]) بيفضل زي ما هو بالعملة — اللي بيتغيّر هنا
/// هو العرض على الشاشة بس.
///
/// **الأعمدة النقدية لازم تبان دايمًا.** عرض الموبايل مش بيسع كل الأعمدة،
/// فبدل ما الجدول يتزحلق أفقيًا وتختفي المبالغ، بنشيل الأعمدة الثانوية
/// (الأقل أولوية) لحد ما الجدول يدخل في العرض من غير تمرير. لو فضل مش داخل
/// بعد ما كل الأعمدة الثانوية اتشالت، ساعتها بس بيميل للتمرير الأفقي.
class ReportTableView extends StatelessWidget {
  const ReportTableView({
    super.key,
    required this.headers,
    required this.rows,
    this.flex,
    this.centeredColumns = const <int>[0],
    this.onRowTap,
    this.priorities,
    this.rowActions,
  });

  final List<String> headers;
  final List<List<String>> rows;

  /// أوزان الأعمدة عند توزيع المساحة الزايدة. لو مش موجودة، كل الأعمدة
  /// بتتوزّع بالتساوي.
  final List<double>? flex;

  /// أعمدة بتتوسّط (زي عمود الترقيم «#»). الباقي محاذاة يمين.
  final List<int> centeredColumns;

  /// لو موجود، الضغط على أي خلية في الصف بيفتح تفاصيله (زي دفتر اليومية).
  final void Function(int rowIndex)? onRowTap;

  /// أولوية كل عمود — الأعلى يفضل على الشاشة. الأعمدة النقدية بتاخد أعلى
  /// أولوية (٩)، والأعمدة الثانوية زي «#» و«المصدر» و«الحالة» بتاخد الأقل،
  /// فهي اللي بتتشال الأول لما العرض يضيق.
  final List<int>? priorities;

  /// إجراءات كل صف. لو موجودة، بيتضاف عمود أخير صغير فيه زرار «⋮ إجراءات»
  /// بنفس شكل زرار الإجراءات في باقي التطبيق — وبيظهر بس للصفوف اللي فعلاً
  /// لها إجراءات. الصفوف اللي ملهاش إجراءات بتسيب الخانة فاضية.
  final List<List<PageAction>?>? rowActions;

  /// عرض عمود الإجراءات.
  static const double _actionsColumnWidth = 38;

  /// الأولوية الافتراضية لعمود مش مذكورة في [priorities].
  static const int _defaultPriority = 5;

  /// أوسع/أضيق عرض لعمود، بالبكسل، قبل احتساب المساحة الزايدة.
  static const double _minCenteredWidth = 44;
  static const double _minColumnWidth = 60;
  static const double _maxColumnWidth = 180;

  /// العمود النصي (الاسم/البيان) بيسيب له سطرين بدل ما يتوسّع وياخد مساحة
  /// الأعمدة النقدية — النص بيلف والصف بيطول، والاسم بيبان كامل.
  static const double _maxTextColumnWidth = 150;

  /// حشو الخلية (٨) + هامش أمان بسيط، لأن حروف العربي بترسم أحيانًا أوسع من
  /// عرض تقدّمها بحرف أو حرفين، وبالتالي تتقصّ عند حدود العمود.
  static const double _cellSafety = 14;

  @override
  Widget build(BuildContext context) {
    final bool withActions = rowActions != null;
    final List<String> heads = withActions
        ? <String>[...headers, '']
        : headers;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    // القياس لازم بنفس الستايل اللي الخلية بتترسم بيه فعلًا (نفس الخط ونفس
    // تباعد الحروف)، وإلا العرض المحسوب يطلع أقل من الحقيقي والنص يتقصّ.
    final TextStyle baseStyle = DefaultTextStyle.of(context).style;

    final List<int> columnPriority = <int>[
      for (int i = 0; i < heads.length; i++)
        (withActions && i == heads.length - 1)
            ? 99
            : (priorities != null && i < priorities!.length)
                ? priorities![i]
                : _defaultPriority,
    ];
    final int topPriority = columnPriority.isEmpty
        ? _defaultPriority
        : columnPriority.reduce(math.max);
    final List<double> natural = <double>[
      for (int i = 0; i < heads.length; i++)
        (withActions && i == heads.length - 1)
            ? _actionsColumnWidth
            : _naturalWidth(i, scaler, baseStyle,
                isKeyColumn: columnPriority[i] >= topPriority),
    ];

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double available =
            constraints.maxWidth.isFinite ? constraints.maxWidth : 0;
        final List<int> visible =
            _visibleColumns(natural, columnPriority, available);
        final double naturalTotal =
            visible.fold(0.0, (double sum, int i) => sum + natural[i]);
        final bool fits = available <= 0 || naturalTotal <= available;

        final List<double> widths;
        if (fits && available > 0) {
          final double extra = available - naturalTotal;
          double flexSum = 0;
          for (final int i in visible) {
            flexSum += _flexOf(i);
          }
          widths = <double>[
            for (final int i in visible)
              natural[i] +
                  (flexSum <= 0
                      ? extra / visible.length
                      : extra * _flexOf(i) / flexSum),
          ];
        } else {
          widths = <double>[for (final int i in visible) natural[i]];
        }

        final Widget table = ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Table(
            border: TableBorder.all(color: scheme.outline, width: 1),
            columnWidths: <int, TableColumnWidth>{
              for (int k = 0; k < visible.length; k++)
                k: FixedColumnWidth(widths[k]),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: <TableRow>[
              TableRow(
                decoration:
                    BoxDecoration(color: scheme.surfaceContainerHighest),
                children: <Widget>[
                  for (final int i in visible)
                    _cell(
                      heads[i],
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
                    for (final int i in visible)
                      if (withActions && i == heads.length - 1)
                        Center(
                          child: RowActionsButton(
                            actions: (r < rowActions!.length
                                    ? rowActions![r]
                                    : null) ??
                                const <PageAction>[],
                            size: 26,
                            iconSize: 14,
                          ),
                        )
                      else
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
        );

        if (fits) return table;

        // مفيش أعمدة تانية تتشال ولسه مش داخل — تمرير أفقي بعرض المحتوى.
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: naturalTotal, child: table),
        );
      },
    );
  }

  /// الأعمدة اللي هتفضل على الشاشة. بنشيل الأقل أولوية (والأوسع بينهم) لحد
  /// ما الجدول يدخل في العرض، وبنتوقف عند أعلى أولوية موجودة عشان الأعمدة
  /// النقدية متتشالش أبدًا.
  List<int> _visibleColumns(
    List<double> natural,
    List<int> columnPriority,
    double available,
  ) {
    final List<int> visible = <int>[
      for (int i = 0; i < natural.length; i++) i,
    ];
    if (available <= 0) return visible;

    double total = visible.fold(0.0, (double sum, int i) => sum + natural[i]);
    while (total > available && visible.length > 1) {
      final int topPriority =
          visible.map((int i) => columnPriority[i]).reduce(math.max);
      final List<int> droppable =
          visible.where((int i) => columnPriority[i] < topPriority).toList();
      if (droppable.isEmpty) break;

      final int lowestPriority =
          droppable.map((int i) => columnPriority[i]).reduce(math.min);
      final List<int> candidates =
          droppable.where((int i) => columnPriority[i] == lowestPriority).toList()
            ..sort((int a, int b) => natural[b].compareTo(natural[a]));

      visible.remove(candidates.first);
      total = visible.fold(0.0, (double sum, int i) => sum + natural[i]);
    }
    return visible;
  }

  double _flexOf(int column) =>
      (flex != null && column < flex!.length) ? flex![column] : 1;

  /// أقل عرض يقدر يستوعب محتوى العمود في سطر واحد.
  double _naturalWidth(
    int column,
    TextScaler scaler,
    TextStyle baseStyle, {
    required bool isKeyColumn,
  }) {
    double widest =
        _measure(headers[column], bold: true, scaler: scaler, baseStyle: baseStyle);
    for (final List<String> row in rows) {
      if (column >= row.length) continue;
      final double width = _measure(_plain(row[column]),
          bold: false, scaler: scaler, baseStyle: baseStyle);
      if (width > widest) widest = width;
    }
    final double floor = centeredColumns.contains(column)
        ? _minCenteredWidth
        : _minColumnWidth;
    final double cap = isKeyColumn ? _maxColumnWidth : _maxTextColumnWidth;
    return (widest + _cellSafety).clamp(floor, cap).toDouble();
  }

  static double _measure(
    String text, {
    required bool bold,
    required TextScaler scaler,
    required TextStyle baseStyle,
  }) {
    if (text.isEmpty) return 0;
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: baseStyle.copyWith(
          fontSize: AppFontSize.f12,
          fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
        ),
      ),
      textDirection: TextDirection.rtl,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final double width = painter.size.width;
    painter.dispose();
    return width;
  }

  /// خلية التقارير بتيجي بالنص جاهز من الـdocument، ومنها المبالغ برمز
  /// العملة. على الشاشة بنشيل الرمز — الأرقام بس زي جدول الفواتير.
  static String _plain(String text) {
    final String symbol = AppFormatters.currencySymbol;
    if (symbol.isEmpty || !text.contains(symbol)) return text;
    return text.replaceAll(symbol, '').trim();
  }

  Widget _cell(
    String text, {
    bool bold = false,
    TextAlign align = TextAlign.right,
    VoidCallback? onTap,
  }) {
    final Widget content = Text(
      text,
      style: TextStyle(
        fontSize: AppFontSize.f12,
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
