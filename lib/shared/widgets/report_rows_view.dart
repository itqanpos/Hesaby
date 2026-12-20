// lib/shared/widgets/report_rows_view.dart
//
// صفوف التقارير: نفس بيانات [ReportTableView] بالظبط، بس معروضة كصفوف
// (الاسم يمين والرقم شمال) بدل جدول بأعمدة ورأس.
//
// ده للتقارير بس. دفتر اليومية المحاسبي وغيره من الشاشات اللي مش تقارير
// بيفضلوا على [ReportTableView] زي ما هما.
import 'package:flutter/material.dart';

import 'report_row_list.dart';

class ReportRowsView extends StatelessWidget {
  const ReportRowsView({
    super.key,
    required this.headers,
    required this.rows,
    this.flex,
    this.centeredColumns = const <int>[0],
    this.onRowTap,
    this.priorities,
    this.inlineMeta = false,
    this.showHeaders = false,
    this.emptyMessage = 'لا توجد بيانات في هذه الفترة.',
  });

  final List<String> headers;
  final List<List<String>> rows;

  /// محفوظة من [ReportTableView] عشان الصفحات متتغيرش أكتر من اللازم؛
  /// الصفوف مش أعمدة، فمش بنستخدمها.
  final List<double>? flex;

  /// محفوظة زي [flex] — مفيش أعمدة في الصفوف.
  final List<int> centeredColumns;

  final void Function(int rowIndex)? onRowTap;

  /// أولوية كل عمود — الأعلى هو عمود الفلوس.
  final List<int>? priorities;

  /// لو true، الأرقام الثانوية تفضل على نفس سطر الاسم (شاشة عريضة).
  final bool inlineMeta;

  /// صف رؤوس فوق الصفوف (اسم العمود + لافتة الرقم). مقفول افتراضيًا.
  final bool showHeaders;

  final String emptyMessage;

  /// الأولوية الافتراضية لعمود مش مذكورة في [priorities].
  static const int _defaultPriority = 5;

  /// عمود الفلوس: آخر عمود بأعلى أولوية، وإلا آخر عمود.
  int _moneyColumn() {
    final List<int>? p = priorities;
    if (p == null || p.isEmpty) {
      return headers.length - 1;
    }
    int best = -1;
    int bestPriority = -1;
    for (int i = 0; i < headers.length && i < p.length; i++) {
      final int priority = p[i] == 0 ? _defaultPriority : p[i];
      if (priority >= bestPriority) {
        bestPriority = priority;
        best = i;
      }
    }
    return best < 0 ? headers.length - 1 : best;
  }

  @override
  Widget build(BuildContext context) {
    return ReportRowList(
      headers: headers,
      rows: rows,
      primaryColumn: _moneyColumn(),
      onRowTap: onRowTap,
      inlineMeta: inlineMeta,
      showHeaders: showHeaders,
      emptyMessage: emptyMessage,
    );
  }
}
