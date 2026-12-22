// lib/shared/widgets/report_row_list.dart

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../theme/report_palette.dart';

/// شكل صفوف التقارير المعتمد: الاسم على اليمين بمحاذاة يمين، والرقم الأساسي
/// على الشمال، وتحته سطر رمادي صغير بالأرقام الثانوية (الكمية، الفواتير،
/// متوسط التكلفة…). مفيش جدول ولا رأس أعمدة ولا حدود خلايا — بس خط رفيع
/// بين الصفوف.
///
/// الألوان بالمعنى: أحمر للسالب، أخضر للإيراد، تركواز للقيمة/الرصيد، وحبر
/// عادي للباقي.
class ReportRowList extends StatelessWidget {
  const ReportRowList({
    super.key,
    required this.headers,
    required this.rows,
    this.primaryColumn,
    this.onRowTap,
    this.inlineMeta = false,
    this.showHeaders = false,
    this.emptyMessage = 'لا توجد بيانات في هذه الفترة.',
  });

  /// نفس أعمدة الجدول القديم: العمود الأول اسم، وعمود واحد منهم هو الرقم
  /// الأساسي اللي بيتعرض على الشمال.
  final List<String> headers;
  final List<List<String>> rows;

  /// عمود الرقم الأساسي. لو مش محدد، آخر عمود.
  final int? primaryColumn;

  final void Function(int rowIndex)? onRowTap;

  /// على الشاشات العريضة السطر الثانوي بيقعد جنب الاسم بدل ما ياخد سطر لوحده.
  final bool inlineMeta;

  /// صف رؤوس فوق الصفوف: عنوان عمود الاسم وعنوان عمود الرقم.
  ///
  /// افتراضيًا مقفول: فيه تقارير الشكل القديم فيها مظبوط. التقارير اللي
  /// بيعرض فيها رقم لوحده من غير لافتة (المدينون، الأكثر شراءً، تقييم
  /// المخزون) بتفتحه.
  final bool showHeaders;

  final String emptyMessage;

  int get _primary =>
      primaryColumn ?? (headers.isEmpty ? 0 : headers.length - 1);

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(
            'لا توجد بيانات في هذه الفترة.',
            style: TextStyle(fontSize: AppFontSize.f12_5, color: ReportPalette.gray),
          ),
        ),
      );
    }

    final int primary = _primary;

    return Container(
      decoration: BoxDecoration(
        color: ReportPalette.surface,
        borderRadius: BorderRadius.circular(ReportPalette.radius),
        border: Border.all(color: ReportPalette.divider, width: 0.5),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (showHeaders)
            _ReportHeaderRow(
              nameLabel: headers[_nameColumn(primary)],
              amountLabel: headers[primary],
            ),
          for (int i = 0; i < rows.length; i++)
            _ReportRow(
              name: _name(rows[i], primary),
              amount: primary < rows[i].length ? _plain(rows[i][primary]) : '',
              meta: _meta(rows[i], primary),
              amountColor: _amountColor(rows[i], primary),
              inlineMeta: inlineMeta,
              showDivider: i != rows.length - 1,
              onTap: onRowTap == null ? null : () => onRowTap!(i),
            ),
        ],
      ),
    );
  }

  /// عمود الاسم: أول عمود مش ترقيم ومش عمود الفلوس — هو عنوان الصف.
  int _nameColumn(int primary) {
    for (int i = 0; i < headers.length; i++) {
      if (i == primary) continue;
      final String header = headers[i].trim();
      if (header.isEmpty || header == '#' || header == 'م' || header == '—') {
        continue;
      }
      return i;
    }
    return 0;
  }

  String _name(List<String> row, int primary) {
    final int index = _nameColumn(primary);
    return index < row.length ? _plain(row[index]) : '';
  }

  String _meta(List<String> row, int primary) {
    final List<String> parts = <String>[];
    final int nameColumn = _nameColumn(primary);
    for (int i = 0; i < row.length && i < headers.length; i++) {
      if (i == primary || i == nameColumn) continue;
      final String header = headers[i].trim();
      if (header == '#' || header == 'م' || header.isEmpty) continue;
      final String value = _plain(row[i]);
      if (value.trim().isEmpty || value.trim() == '—') continue;
      parts.add('$header $value');
    }
    return parts.join(' · ');
  }

  Color _amountColor(List<String> row, int primary) {
    final String value = primary < row.length ? row[primary] : '';
    if (value.startsWith('−') || value.startsWith('-')) {
      return ReportPalette.red;
    }
    final String header = primary < headers.length ? headers[primary] : '';
    if (header.contains('إيراد') || header.contains('مبيعات')) {
      return ReportPalette.green;
    }
    if (header.contains('قيمة') ||
        header.contains('الرصيد') ||
        header.contains('المستحق') ||
        header.contains('إجمالي')) {
      return ReportPalette.teal;
    }
    return ReportPalette.ink;
  }

  /// شاشة التقارير بتشيل رمز العملة — المبالغ بس زي جدول الفواتير.
  static String _plain(String text) {
    final String symbol = AppFormatters.currencySymbol;
    if (symbol.isEmpty || !text.contains(symbol)) return text;
    return text.replaceAll(symbol, '').trim();
  }
}

/// صف رؤوس بسيط بنفس شكل رؤوس جداول الديسكتوب: نفس الحجم (11.5) ونفس
/// اللون (onSurfaceVariant) ونفس الوزن (w600)، ومن غير أي حدود خلايا.
class _ReportHeaderRow extends StatelessWidget {
  const _ReportHeaderRow({
    required this.nameLabel,
    required this.amountLabel,
  });

  final String nameLabel;
  final String amountLabel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextStyle? style = theme.textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w600,
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s8, bottom: AppSpacing.s4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Flexible(
            child: Text(
              nameLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          const SizedBox(width: AppSpacing.s10),
          Text(amountLabel, style: style),
        ],
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({
    required this.name,
    required this.amount,
    required this.meta,
    required this.amountColor,
    required this.showDivider,
    required this.inlineMeta,
    this.onTap,
  });

  final String name;
  final String amount;
  final String meta;
  final Color amountColor;
  final bool showDivider;
  final bool inlineMeta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            width: double.infinity,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
              Flexible(
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                  style: const TextStyle(
                    fontSize: ReportPalette.valueSize,
                    fontWeight: FontWeight.w700,
                    color: ReportPalette.ink,
                    height: 1.25,
                  ),
                ),
              ),
              if (inlineMeta && meta.isNotEmpty) ...<Widget>[
                const SizedBox(width: AppSpacing.s10),
                Flexible(
                  child: Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.start,
                    style: const TextStyle(
                      fontSize: ReportPalette.codeSize,
                      color: ReportPalette.gray,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: AppSpacing.s10),
              // الرقم والوحدة سطر واحد ومستحيل يتفصلوا: المسافة بينهم مسافة
              // غير قابلة للكسر (U+00A0) بدل المسافة العادية، فمفيش لفّ عندها
              // لو الصف ضاق. الرقم هنا مالوش ellipsis عن قصد: الفلوس بتاخد
              // أولويتها في الصف (بتتقاس قبل الاسم)، والاسم هو اللي بيتقص.
              Text(
                _unbreakable(amount),
                textDirection: TextDirection.ltr,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: ReportPalette.valueSize,
                  fontWeight: FontWeight.w800,
                  color: amountColor,
                ),
              ),
              ],
            ),
          ),
          if (!inlineMeta && meta.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                meta,
                maxLines: 2,
                softWrap: true,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.start,
                style: const TextStyle(
                  fontSize: ReportPalette.codeSize,
                  color: ReportPalette.gray,
                ),
              ),
            ),
        ],
      ),
    );

    return Column(
      children: <Widget>[
        if (onTap == null)
          content
        else
          InkWell(onTap: onTap, child: content),
        if (showDivider)
          const Divider(
            height: 0.5,
            thickness: 0.5,
            color: ReportPalette.divider,
          ),
      ],
    );
  }
}

/// مسافة غير قابلة للكسر بين الرقم والوحدة: «11,125.00 ج.م» بتفضل سطر واحد
/// مهما ضاق العمود. أي مسافة تانية في النص بتتحول لنفس الحرف.
String _unbreakable(String value) => value.replaceAll(RegExp(r'\s+'), '\u00A0');
