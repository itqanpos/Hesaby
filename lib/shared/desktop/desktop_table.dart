// lib/shared/desktop/desktop_table.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'desktop_tokens.dart';

/// عمود في جدول الديسكتوب.
@immutable
class DeskColumn<T> {
  const DeskColumn({
    required this.label,
    required this.cell,
    this.width,
    this.flex = 1,
    this.align = AlignmentDirectional.centerStart,
    this.sortable = true,
    this.sortValue,
  });

  final String label;

  /// بناء محتوى الخانة — بيتنادى لكل صف.
  final Widget Function(BuildContext context, T row) cell;

  /// عرض ثابت؛ لو `null` العمود بياخد [flex] من المساحة الباقية.
  final double? width;
  final int flex;
  final AlignmentGeometry align;
  final bool sortable;

  /// القيمة اللي بيترتب عليها العمود؛ لو `null` العمود مش بيترتب.
  final Comparable<Object?> Function(T row)? sortValue;
}

/// جدول كثيف: صف 30px، رأس بترتيب، اختيار بصف كامل، وتنقّل بالكيبورد
/// (↑ ↓ للتنقل، Enter لفتح الصف، Esc للإلغاء).
class DeskTable<T> extends StatefulWidget {
  const DeskTable({
    super.key,
    required this.rows,
    required this.columns,
    required this.rowKey,
    this.selectedKey,
    this.onSelect,
    this.onOpen,
    this.onEscape,
    this.initialSortColumn,
    this.initialSortAscending = true,
    this.onSort,
    this.empty,
    this.autofocus = false,
  });

  final List<T> rows;
  final List<DeskColumn<T>> columns;
  final String Function(T row) rowKey;
  final String? selectedKey;
  final ValueChanged<String>? onSelect;
  final ValueChanged<String>? onOpen;
  final VoidCallback? onEscape;
  final int? initialSortColumn;
  final bool initialSortAscending;

  /// لما يكون موجود، الترتيب بيتعمل بره الجدول (على السيرفر مثلًا):
  /// الضغط على رأس العمود بينادي `onSort(index)` والجدول بيعرض الصفوف
  /// زي ما جت وبيوضّح السهم من `initialSortColumn` / `initialSortAscending`.
  final void Function(int index, bool ascending)? onSort;
  final Widget? empty;
  final bool autofocus;

  @override
  State<DeskTable<T>> createState() => _DeskTableState<T>();
}

class _DeskTableState<T> extends State<DeskTable<T>> {
  late int? _sortColumn = widget.initialSortColumn;
  late bool _ascending = widget.initialSortAscending;
  final FocusNode _node = FocusNode(debugLabel: 'desk-table');

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DeskTable<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSortColumn != oldWidget.initialSortColumn &&
        widget.initialSortColumn != null) {
      _sortColumn = widget.initialSortColumn;
      _ascending = widget.initialSortAscending;
    }
  }

  List<T> get _sortedRows {
    final List<T> rows = List<T>.of(widget.rows);
    if (widget.onSort != null) {
      return rows;
    }
    final int? index = _sortColumn;
    if (index == null || index < 0 || index >= widget.columns.length) {
      return rows;
    }
    final Comparable<Object?> Function(T row)? key =
        widget.columns[index].sortValue;
    if (key == null) {
      return rows;
    }
    rows.sort((T a, T b) {
      final Comparable<Object?> left = key(a);
      final Comparable<Object?> right = key(b);
      final int result = left.compareTo(right);
      return _ascending ? result : -result;
    });
    return rows;
  }

  void _toggleSort(int index) {
    if (!widget.columns[index].sortable ||
        widget.columns[index].sortValue == null) {
      return;
    }
    final bool nextAscending =
        _sortColumn == index ? !_ascending : true;
    if (widget.onSort != null) {
      setState(() {
        _sortColumn = index;
        _ascending = nextAscending;
      });
      widget.onSort!(index, nextAscending);
      return;
    }
    setState(() {
      _sortColumn = index;
      _ascending = nextAscending;
    });
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final List<T> rows = _sortedRows;
    final LogicalKeyboardKey key = event.logicalKey;

    if (key == LogicalKeyboardKey.escape) {
      if (widget.onEscape != null) {
        widget.onEscape!();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (rows.isEmpty) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final int step = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      int index = -1;
      for (int i = 0; i < rows.length; i++) {
        if (widget.rowKey(rows[i]) == widget.selectedKey) {
          index = i;
          break;
        }
      }
      index = index < 0 ? 0 : (index + step).clamp(0, rows.length - 1);
      widget.onSelect?.call(widget.rowKey(rows[index]));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final T? selected = _selectedRow(rows);
      if (selected != null) {
        widget.onOpen?.call(widget.rowKey(selected));
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  T? _selectedRow(List<T> rows) {
    for (final T row in rows) {
      if (widget.rowKey(row) == widget.selectedKey) {
        return row;
      }
    }
    return rows.isEmpty ? null : rows.first;
  }

  @override
  Widget build(BuildContext context) {
    final List<T> rows = _sortedRows;
    return Focus(
      focusNode: _node,
      autofocus: widget.autofocus,
      onKeyEvent: _handleKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _DeskHeader<T>(
            columns: widget.columns,
            sortColumn: _sortColumn,
            ascending: _ascending,
            onSort: _toggleSort,
          ),
          Expanded(
            child: rows.isEmpty
                ? (widget.empty ?? const SizedBox.shrink())
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemExtent: DeskTokens.rowHeight,
                    itemCount: rows.length,
                    itemBuilder: (BuildContext context, int index) {
                      final T row = rows[index];
                      final String key = widget.rowKey(row);
                      return _DeskRow<T>(
                        row: row,
                        columns: widget.columns,
                        selected: key == widget.selectedKey,
                        zebra: index.isOdd,
                        onTap: () {
                          _node.requestFocus();
                          widget.onSelect?.call(key);
                        },
                        onDoubleTap: () => widget.onOpen?.call(key),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _DeskHeader<T> extends StatelessWidget {
  const _DeskHeader({
    required this.columns,
    required this.sortColumn,
    required this.ascending,
    required this.onSort,
  });

  final List<DeskColumn<T>> columns;
  final int? sortColumn;
  final bool ascending;
  final ValueChanged<int> onSort;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: DeskTokens.headerHeight,
      decoration: const BoxDecoration(
        color: Color(0xFFF7F9F9),
        border: Border(
          bottom: BorderSide(color: DeskTokens.border),
          top: BorderSide(color: DeskTokens.border),
        ),
      ),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < columns.length; i++)
            _cell(
              column: columns[i],
              index: i,
            ),
        ],
      ),
    );
  }

  Widget _cell({required DeskColumn<T> column, required int index}) {
    final bool active = sortColumn == index;
    final Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(
          child: Text(
            column.label,
            style: DeskTokens.head,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (active)
          Icon(
            ascending ? Icons.arrow_upward : Icons.arrow_downward,
            size: 11,
            color: DeskTokens.brand,
          ),
      ],
    );

    final Widget inner = Align(alignment: column.align, child: content);
    final Widget tappable = column.sortable && column.sortValue != null
        ? InkWell(
            onTap: () => onSort(index),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: inner,
            ),
          )
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: inner,
          );

    return _slot(column: column, child: tappable);
  }
}

class _DeskRow<T> extends StatelessWidget {
  const _DeskRow({
    required this.row,
    required this.columns,
    required this.selected,
    required this.zebra,
    required this.onTap,
    required this.onDoubleTap,
  });

  final T row;
  final List<DeskColumn<T>> columns;
  final bool selected;
  final bool zebra;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? DeskTokens.selectedRow
          : (zebra ? DeskTokens.rowAlt : DeskTokens.surface),
      child: InkWell(
        onTap: onTap,
        onDoubleTap: onDoubleTap,
        hoverColor: DeskTokens.brandSoft.withValues(alpha: 0.45),
        child: Container(
          decoration: BoxDecoration(
            border: BorderDirectional(
              bottom: const BorderSide(color: DeskTokens.lineSoft),
              start: BorderSide(
                color: selected ? DeskTokens.brand : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            children: <Widget>[
              for (final DeskColumn<T> column in columns)
                _slot(
                  column: column,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Align(
                      alignment: column.align,
                      child: DefaultTextStyle.merge(
                        style: DeskTokens.cell,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        child: column.cell(context, row),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _slot<T>({required DeskColumn<T> column, required Widget child}) {
  if (column.width != null) {
    return SizedBox(width: column.width, child: child);
  }
  return Expanded(flex: column.flex, child: child);
}
