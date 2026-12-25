// lib/shared/widgets/desktop/desktop_table.dart

import 'package:flutter/material.dart';
import '../../../../app/theme/app_colors.dart';

/// One column of a [DesktopTable].
///
/// [flex] is the relative width of the column; [align] decides where the cell
/// text sits inside it. Numeric columns are usually `TextAlign.end` so the
/// digits line up under each other.
@immutable
class DesktopTableColumn {
  const DesktopTableColumn({
    required this.label,
    this.flex = 1,
    this.align = TextAlign.start,
    this.sortable = true,
  });

  final String label;
  final int flex;
  final TextAlign align;

  /// Numbers and text both sort; a column that holds an icon or an action is
  /// not worth sorting, so it can opt out.
  final bool sortable;
}

/// A dense, sortable table for the Windows/desktop layout.
///
/// The phone layout keeps its cards: this widget is only built at desktop
/// widths, where a 28px row shows three times as many rows as a card and the
/// eye can run down a column of numbers.
///
/// * the header is 30px and stays put at the top of the table,
/// * clicking a header sorts by that column, clicking it again flips the
///   order, and the arrow shows which way it runs,
/// * a cell that parses as a number sorts as a number, so `9.00` comes before
///   `10.00` and not after it,
/// * [searchQuery] narrows the rows to those containing it in any cell.
class DesktopTable extends StatefulWidget {
  const DesktopTable({
    super.key,
    required this.columns,
    required this.rows,
    this.rowHeight = 28,
    this.searchQuery = '',
    this.initialSortColumn,
    this.initialAscending = false,
    this.onRowTap,
    this.emptyMessage = 'لا توجد بيانات.',
    this.showRowNumbers = false,
    this.maxRowsBeforeScroll,
    this.footer,
    this.fillHeight = false,
    this.moneyColumn,
  });

  final List<DesktopTableColumn> columns;

  /// Cell text, one list per row, in the same order as [columns].
  final List<List<String>> rows;

  final double rowHeight;
  final String searchQuery;
  final int? initialSortColumn;
  final bool initialAscending;
  final void Function(int rowIndex)? onRowTap;
  final String emptyMessage;

  /// Adds a leading `#` column with the row number.
  final bool showRowNumbers;

  /// When set and the table is taller than this many rows, the body scrolls
  /// inside the table instead of growing the page.
  final int? maxRowsBeforeScroll;

  /// An optional totals row pinned under the body.
  final Widget? footer;

  /// `true` when the table sits inside an [Expanded] and should scroll its own
  /// rows. `false` when the page itself scrolls: then the table grows with its
  /// content instead of taking a fixed height.
  final bool fillHeight;

  /// عمود المبالغ: بيتلوّن أخضر (وأحمر لو سالب) وبخط أتقل، زي
  /// `MobileSplitTable.moneyColumn` في جدول الموبايل.
  final int? moneyColumn;

  @override
  State<DesktopTable> createState() => _DesktopTableState();
}

class _DesktopTableState extends State<DesktopTable> {
  int? _sortColumn;
  bool _ascending = false;

  @override
  void initState() {
    super.initState();
    _sortColumn = widget.initialSortColumn;
    _ascending = widget.initialAscending;
  }

  @override
  void didUpdateWidget(covariant DesktopTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A different set of columns means a different table: keep the sort only
    // while the column it points at still exists.
    if (oldWidget.columns.length != widget.columns.length) {
      _sortColumn = null;
    }
  }

  List<int> _visibleIndexes() {
    final String query = widget.searchQuery.trim().toLowerCase();
    final List<int> indexes = <int>[];
    for (int i = 0; i < widget.rows.length; i++) {
      if (query.isEmpty) {
        indexes.add(i);
        continue;
      }
      final bool match = widget.rows[i]
          .any((String cell) => cell.toLowerCase().contains(query));
      if (match) indexes.add(i);
    }

    final int? column = _sortColumn;
    if (column == null || column >= widget.columns.length) {
      return indexes;
    }
    indexes.sort((int a, int b) {
      final String left = _cell(widget.rows[a], column);
      final String right = _cell(widget.rows[b], column);
      final int result = _compareCells(left, right);
      return _ascending ? result : -result;
    });
    return indexes;
  }

  static String _cell(List<String> row, int index) =>
      index < row.length ? row[index] : '';

  /// Numbers first: a formatted amount (`1,240.00 ج.م`), a percentage
  /// (`12.5%`) or a plain count all compare by value. Anything else compares
  /// as text, so a product name still sorts alphabetically.
  static int _compareCells(String a, String b) {
    final double? left = _parseNumber(a);
    final double? right = _parseNumber(b);
    if (left != null && right != null) {
      return left.compareTo(right);
    }
    if (left != null) return -1;
    if (right != null) return 1;
    return a.toLowerCase().compareTo(b.toLowerCase());
  }

  static double? _parseNumber(String raw) {
    final String cleaned = raw
        .replaceAll('\u2212', '-')
        .replaceAll(RegExp(r'[^0-9\.\-]'), '');
    if (cleaned.isEmpty || cleaned == '-' || cleaned == '.' || cleaned == '-.') {
      return null;
    }
    return double.tryParse(cleaned);
  }

  void _onHeaderTap(int index) {
    if (!widget.columns[index].sortable) return;
    setState(() {
      if (_sortColumn == index) {
        _ascending = !_ascending;
      } else {
        _sortColumn = index;
        // A numeric column is most useful highest-first (biggest customer,
        // biggest balance); text reads better A→Z. Flipping is one click away.
        _ascending = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<int> visible = _visibleIndexes();

    final List<DesktopTableColumn> columns = <DesktopTableColumn>[
      if (widget.showRowNumbers)
        const DesktopTableColumn(label: '#', flex: 1, sortable: false),
      ...widget.columns,
    ];

    final Widget header = Container(
      height: 30,
      decoration: BoxDecoration(
        // نفس توكن رأس جدول الموبايل.
        color: scheme.surfaceContainerHighest,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < columns.length; i++)
            Expanded(
              flex: columns[i].flex,
              child: _HeaderCell(
                column: columns[i],
                active: _sortColumn == i,
                ascending: _ascending,
                onTap: columns[i].sortable ? () => _onHeaderTap(i) : null,
              ),
            ),
        ],
      ),
    );

    final Widget bodyRows = visible.isEmpty
        ? Container(
            padding: const EdgeInsets.symmetric(vertical: 28),
            alignment: Alignment.center,
            child: Text(
              widget.searchQuery.trim().isEmpty
                  ? widget.emptyMessage
                  : 'لا نتائج مطابقة للبحث.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          )
        : ListView.builder(
            shrinkWrap: !widget.fillHeight &&
                widget.maxRowsBeforeScroll == null,
            physics: (widget.fillHeight ||
                    widget.maxRowsBeforeScroll != null)
                ? null
                : const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: visible.length,
            itemBuilder: (BuildContext context, int position) {
              final int rowIndex = visible[position];
              final List<String> row = widget.rows[rowIndex];
              return _DesktopTableRow(
                columns: columns,
                cells: <String>[
                  if (widget.showRowNumbers) '${position + 1}',
                  for (int i = 0; i < widget.columns.length; i++)
                    _cell(row, i),
                ],
                height: widget.rowHeight,
                striped: position.isOdd,
                moneyColumn: widget.moneyColumn == null
                    ? null
                    : widget.moneyColumn! + (widget.showRowNumbers ? 1 : 0),
                onTap: widget.onRowTap == null
                    ? null
                    : () => widget.onRowTap!(rowIndex),
              );
            },
          );

    final Widget table = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        header,
        if (widget.fillHeight)
          Expanded(child: bodyRows)
        else if (widget.maxRowsBeforeScroll != null)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: widget.maxRowsBeforeScroll! * widget.rowHeight,
            ),
            child: bodyRows,
          )
        else
          bodyRows,
        if (widget.footer != null) widget.footer!,
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: table,
      ),
    );
  }
}

/// خلية الجدول: **الرقم مابيتقصّش أبدًا**.
///
/// عمود المبالغ بيبقى ضيق على 1280، و«…» مكان رقم معناه إن الكاشير مش شايف
/// الفلوس خالص (طارق، ٢٥ ديسمبر: «المتوقع دلوقتي» طلع «…» بس). الخلية اللي
/// محتواها رقم بتصغر شوية بدل ما تتقص؛ النص العادي بيفضل بترقيم نقطي.
bool _looksNumeric(String raw) {
  final String cleaned = raw
      .replaceAll('\u2212', '-')
      .replaceAll(RegExp(r'[^0-9\.\-]'), '');
  if (cleaned.isEmpty || cleaned == '-' || cleaned == '.' || cleaned == '-.') {
    return false;
  }
  return double.tryParse(cleaned) != null;
}

Widget _cellValue(String value, TextStyle? style) {
  if (!_looksNumeric(value)) {
    return Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
  return FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(value, maxLines: 1, softWrap: false, style: style),
  );
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({
    required this.column,
    required this.active,
    required this.ascending,
    this.onTap,
  });

  final DesktopTableColumn column;
  final bool active;
  final bool ascending;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color color =
        active ? scheme.primary : scheme.onSurfaceVariant;

    final Widget label = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(
          child: Text(
            column.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
        ),
        if (active) ...<Widget>[
          const SizedBox(width: AppSpacing.s2),
          Icon(
            ascending ? Icons.arrow_upward : Icons.arrow_downward,
            size: 11,
            color: color,
          ),
        ],
      ],
    );

    final AlignmentGeometry alignment = switch (column.align) {
      TextAlign.end => AlignmentDirectional.centerEnd,
      TextAlign.center => Alignment.center,
      _ => AlignmentDirectional.centerStart,
    };

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Align(alignment: alignment, child: label),
      ),
    );
  }
}

class _DesktopTableRow extends StatelessWidget {
  const _DesktopTableRow({
    required this.columns,
    required this.cells,
    required this.height,
    required this.striped,
    this.moneyColumn,
    this.onTap,
  });

  final List<DesktopTableColumn> columns;
  final List<String> cells;
  final double height;
  final bool striped;
  final int? moneyColumn;
  final VoidCallback? onTap;

  static Color _moneyColor(String text) {
    final String trimmed = text.trimLeft();
    final bool negative =
        trimmed.startsWith('-') || trimmed.startsWith('\u2212');
    return negative ? AppColors.danger : AppColors.success;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final Widget row = Container(
      height: height,
      decoration: BoxDecoration(
        color: striped ? scheme.surfaceContainerLow : null,
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < columns.length; i++)
            Expanded(
              flex: columns[i].flex,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Align(
                  alignment: switch (columns[i].align) {
                    TextAlign.end => AlignmentDirectional.centerEnd,
                    TextAlign.center => Alignment.center,
                    _ => AlignmentDirectional.centerStart,
                  },
                  child: _cellValue(
                    i < cells.length ? cells[i] : '',
                    theme.textTheme.bodySmall?.copyWith(
                      height: 1.15,
                      fontWeight: i == 0 && i != moneyColumn
                          ? FontWeight.w600
                          : null,
                      color: i == moneyColumn
                          ? _moneyColor(i < cells.length ? cells[i] : '')
                          : null,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (onTap == null) {
      return row;
    }

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onTap,
        hoverColor: scheme.primary.withValues(alpha: 0.07),
        child: row,
      ),
    );
  }
}
