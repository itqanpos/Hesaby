// lib/shared/widgets/mobile_split_table.dart
//
// جدول الشاشات على الموبايل — نفس شكل جدول «تقييم المخزون» بالحرف:
// خطوط أفقية رفيعة بس (مفيش خطوط رأسية)، صفوف مخططة، رأس رمادي فاتح
// بزوايا مدورة، وعمود المبالغ بالأخضر. الأرقام tabular ووسط الأعمدة.
import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../layouts/page_action.dart';
import 'row_actions.dart';

class MobileSplitTable extends StatelessWidget {
  const MobileSplitTable({
    super.key,
    required this.headers,
    required this.rows,
    this.flex,
    this.moneyColumn,
    this.rowActions,
    this.emptyMessage = 'لا توجد بيانات.',
  });

  final List<String> headers;
  final List<List<String>> rows;

  /// أوزان الأعمدة. لو مش موجودة بتتوزّع بالتساوي.
  final List<double>? flex;

  /// عمود المبالغ: بيتلوّن أخضر وبخط أتقل.
  final int? moneyColumn;

  /// إجراءات كل صف: بتظهر كزرار «⋮ إجراءات» في آخر السطر (زي زرار
  /// الإجراءات في باقي التطبيق)، وبس للصفوف اللي لها إجراءات فعلًا.
  final List<List<PageAction>?>? rowActions;

  final String emptyMessage;

  static const double _actionsWidth = 34;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s24),
        child: Center(
          child: Text(
            emptyMessage,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final bool withActions = rowActions != null;
    final TextStyle headStyle = theme.textTheme.labelSmall!.copyWith(
      fontSize: AppFontSize.f10_5,
      fontWeight: FontWeight.w700,
      color: scheme.onSurfaceVariant,
    );
    final TextStyle cellStyle = theme.textTheme.bodySmall!.copyWith(
      fontSize: AppFontSize.f11_5,
      color: scheme.onSurface,
    );
    final TextStyle numStyle = cellStyle.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

    final Map<int, TableColumnWidth> widths = <int, TableColumnWidth>{
      for (int i = 0; i < headers.length; i++)
        i: FlexColumnWidth(
          (flex != null && i < flex!.length) ? flex![i] : 1,
        ),
      if (withActions) headers.length: const FixedColumnWidth(_actionsWidth),
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppSpacing.s12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(AppSpacing.s12),
        ),
        child: Table(
          columnWidths: widths,
          border: TableBorder(
            horizontalInside: BorderSide(color: scheme.outlineVariant),
          ),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: <TableRow>[
            TableRow(
              decoration: BoxDecoration(color: scheme.surfaceContainerHighest),
              children: <Widget>[
                for (final String header in headers)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s4,
                      vertical: AppSpacing.s6,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        header,
                        textAlign: TextAlign.center,
                        style: headStyle,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                if (withActions) const SizedBox.shrink(),
              ],
            ),
            for (int r = 0; r < rows.length; r++)
              TableRow(
                decoration: BoxDecoration(
                  color: r.isOdd ? scheme.surfaceContainerLow : null,
                ),
                children: <Widget>[
                  for (int c = 0; c < headers.length; c++)
                    _cell(
                      context,
                      c == 0 ? _firstCellStyle(cellStyle) : numStyle,
                      c < rows[r].length ? rows[r][c] : '',
                      isName: c == 0,
                      isMoney: moneyColumn == c,
                    ),
                  if (withActions)
                    Center(
                      child: RowActionsButton(
                        actions: (r < rowActions!.length ? rowActions![r] : null) ??
                            const <PageAction>[],
                        size: 26,
                        iconSize: 14,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  TextStyle _firstCellStyle(TextStyle base) =>
      base.copyWith(fontWeight: FontWeight.w600);

  Widget _cell(
    BuildContext context,
    TextStyle style,
    String text, {
    required bool isName,
    required bool isMoney,
  }) {
    final bool negative = text.trimLeft().startsWith('-') ||
        text.trimLeft().startsWith('−');
    // الأرقام العادية بحبر عادي حتى لو سالبة (زي جدول تقييم المخزون)؛
    // اللون للفلوس بس: أخضر، وأحمر لو المبلغ سالب.
    final TextStyle cellStyle = isMoney
        ? style.copyWith(
            fontSize: AppFontSize.f11,
            fontWeight: FontWeight.w700,
            color: negative ? AppColors.danger : AppColors.success,
          )
        : style;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isName ? AppSpacing.s8 : AppSpacing.s4,
        vertical: AppSpacing.s8,
      ),
      child: isMoney
          ? FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: cellStyle,
                maxLines: 1,
                softWrap: false,
              ),
            )
          : Text(
              text,
              textAlign: isName ? TextAlign.right : TextAlign.center,
              style: cellStyle,
              maxLines: 2,
            ),
    );
  }
}
