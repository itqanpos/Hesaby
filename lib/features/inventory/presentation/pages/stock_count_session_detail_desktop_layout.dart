// lib/features/inventory/presentation/pages/stock_count_session_detail_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_chrome.dart';
import '../../../../shared/desktop/desktop_controls.dart';
import '../../../../shared/desktop/desktop_table.dart';
import '../../../../shared/desktop/desktop_tokens.dart';
import '../../domain/entities/stock_count.dart';

/// تفاصيل جلسة جرد على الديسكتوب: جدول بنود كثيف + عدّ وتعديل من الكيبورد.
///
/// مفيش طباعة هنا — الطباعة هتتضاف بعد ما الشكل يخلص.
class StockCountSessionDetailDesktopLayout extends StatefulWidget {
  const StockCountSessionDetailDesktopLayout({
    super.key,
    required this.session,
    required this.items,
    required this.onRefresh,
    required this.onEdit,
    required this.onConfirm,
    required this.onCancel,
  });

  final StockCountSession session;
  final List<StockCountItem> items;
  final Future<void> Function() onRefresh;
  final ValueChanged<StockCountItem> onEdit;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  State<StockCountSessionDetailDesktopLayout> createState() =>
      _StockCountSessionDetailDesktopLayoutState();
}

class _StockCountSessionDetailDesktopLayoutState
    extends State<StockCountSessionDetailDesktopLayout> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  String _mode = 'all';
  String? _selectedId;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  static DeskBadge _statusBadge(String status) => switch (status) {
        StockCountStatus.draft => const DeskBadge(
            label: 'مسودة',
            color: DeskTokens.amber,
            background: DeskTokens.amberSoft,
          ),
        StockCountStatus.confirmed => const DeskBadge(
            label: 'معتمدة',
            color: DeskTokens.green,
            background: DeskTokens.greenSoft,
          ),
        StockCountStatus.cancelled => const DeskBadge(
            label: 'ملغاة',
            color: DeskTokens.red,
            background: DeskTokens.redSoft,
          ),
        _ => const DeskBadge(
            label: 'غير معروفة',
            color: DeskTokens.muted,
            background: Color(0xFFF3F6F5),
          ),
      };

  List<StockCountItem> get _filtered {
    final String query = _query.trim().toLowerCase();
    final List<StockCountItem> rows = widget.items
        .where((StockCountItem item) {
      if (_mode == 'uncounted' && item.isCounted) return false;
      if (_mode == 'variance' && !item.hasVariance) return false;
      if (query.isEmpty) return true;
      return (item.productName ?? '').toLowerCase().contains(query);
    }).toList(growable: true);
    rows.sort((StockCountItem a, StockCountItem b) =>
        (a.productName ?? '').compareTo(b.productName ?? ''));
    return rows;
  }

  StockCountItem? get _selected {
    final List<StockCountItem> rows = _filtered;
    if (rows.isEmpty) return null;
    for (final StockCountItem row in rows) {
      if (row.id == _selectedId) return row;
    }
    return rows.first;
  }

  List<DeskColumn<StockCountItem>> get _columns =>
      <DeskColumn<StockCountItem>>[
        DeskColumn<StockCountItem>(
          label: 'الصنف',
          flex: 5,
          sortValue: (StockCountItem i) => i.productName ?? '',
          cell: (BuildContext context, StockCountItem i) => Text(
            i.productName ?? 'منتج محذوف',
            style: DeskTokens.cellStrong,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DeskColumn<StockCountItem>(
          label: 'المتوقع',
          width: 84,
          align: AlignmentDirectional.centerEnd,
          sortValue: (StockCountItem i) => i.expectedQuantity,
          cell: (BuildContext context, StockCountItem i) => Text(
            AppFormatters.quantity(i.expectedQuantity),
            style: DeskTokens.cell,
          ),
        ),
        DeskColumn<StockCountItem>(
          label: 'المعدود',
          width: 84,
          align: AlignmentDirectional.centerEnd,
          sortValue: (StockCountItem i) => i.actualQuantity ?? -1,
          cell: (BuildContext context, StockCountItem i) => Text(
            i.isCounted ? AppFormatters.quantity(i.actualQuantity!) : '—',
            style: DeskTokens.cellStrong.copyWith(
              color: i.isCounted ? DeskTokens.text : DeskTokens.mutedSoft,
            ),
          ),
        ),
        DeskColumn<StockCountItem>(
          label: 'الفرق',
          width: 78,
          align: AlignmentDirectional.centerEnd,
          sortValue: (StockCountItem i) => i.isCounted ? i.variance : 0,
          cell: (BuildContext context, StockCountItem i) {
            if (!i.isCounted) {
              return Text('—', style: DeskTokens.cellMuted);
            }
            if (!i.hasVariance) {
              return Text('0', style: DeskTokens.cellMuted);
            }
            return Text(
              '${i.variance > 0 ? '+' : '−'}${AppFormatters.quantity(i.variance.abs())}',
              style: DeskTokens.cellStrong.copyWith(
                color: i.variance > 0 ? DeskTokens.green : DeskTokens.red,
              ),
            );
          },
        ),
        DeskColumn<StockCountItem>(
          label: 'الوحدة',
          width: 84,
          sortable: false,
          cell: (BuildContext context, StockCountItem i) => Text(
            i.unitName ?? '—',
            style: DeskTokens.cellMuted,
          ),
        ),
        DeskColumn<StockCountItem>(
          label: 'الحالة',
          width: 84,
          sortable: false,
          cell: (BuildContext context, StockCountItem i) => i.isCounted
              ? (i.hasVariance
                  ? const DeskBadge(
                      label: 'فرق',
                      color: DeskTokens.amber,
                      background: DeskTokens.amberSoft,
                    )
                  : const DeskBadge(
                      label: 'مطابق',
                      color: DeskTokens.green,
                      background: DeskTokens.greenSoft,
                    ))
              : const DeskBadge(
                  label: 'لم يُعد',
                  color: DeskTokens.muted,
                  background: Color(0xFFF3F6F5),
                ),
        ),
        DeskColumn<StockCountItem>(
          label: 'ملاحظات',
          flex: 3,
          sortable: false,
          cell: (BuildContext context, StockCountItem i) => Text(
            (i.notes ?? '').trim().isEmpty ? '—' : i.notes!.trim(),
            style: DeskTokens.cellMuted,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ];

  void _openSelected() {
    final StockCountItem? item = _selected;
    if (item != null && widget.session.isDraft) {
      widget.onEdit(item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<StockCountItem> rows = _filtered;
    final int counted =
        widget.items.where((StockCountItem i) => i.isCounted).length;
    final int variances =
        widget.items.where((StockCountItem i) => i.hasVariance).length;
    // نسبة التقدم بتتحسب من البنود المحمّلة نفسها: عدّادات الجلسة بترجع
    // صفر في نداء التفاصيل، فلو اعتمدنا عليها الشاشة بتقول 0% وفيه بنود
    // معدودة فعلًا.
    final double progress =
        widget.items.isEmpty ? 0 : counted / widget.items.length;

    return DeskShortcuts(
      onSearch: _searchFocus.requestFocus,
      onFilter: () => setState(() {
        _mode = switch (_mode) {
          'all' => 'uncounted',
          'uncounted' => 'variance',
          _ => 'all',
        };
      }),
      onRefresh: widget.onRefresh,
      onOpen: _openSelected,
      onEscape: () => setState(() => _selectedId = null),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          DeskTokens.pagePadding,
          DeskTokens.gap,
          DeskTokens.pagePadding,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DeskTopBar(
              title: 'تفاصيل الجرد',
              subtitle: AppFormatters.dateTime(widget.session.startedAt.toLocal()),
              chips: <Widget>[_statusBadge(widget.session.status)],
              actions: <Widget>[
                if (widget.session.isDraft)
                  DeskIconAction(
                    icon: Icons.cancel_outlined,
                    tooltip: 'إلغاء الجلسة',
                    label: 'إلغاء',
                    onPressed: widget.onCancel,
                  ),
                if (widget.session.isDraft)
                  DeskPrimaryButton(
                    label: 'اعتماد الجرد',
                    icon: Icons.check_circle_outline,
                    onPressed: widget.onConfirm,
                  ),
              ],
            ),
            const SizedBox(height: DeskTokens.gap),
            DeskFilterBar(
              children: <Widget>[
                DeskSearchField(
                  controller: _search,
                  focusNode: _searchFocus,
                  hint: 'ابحث باسم الصنف',
                  width: 260,
                  onChanged: (String value) => setState(() => _query = value),
                ),
                DeskSegmented<String>(
                  value: _mode,
                  onSelected: (String value) => setState(() => _mode = value),
                  options: const <DeskOption<String>>[
                    DeskOption<String>(value: 'all', label: 'الكل'),
                    DeskOption<String>(
                      value: 'uncounted',
                      label: 'لم يُعد',
                    ),
                    DeskOption<String>(
                      value: 'variance',
                      label: 'فيه فرق',
                    ),
                  ],
                ),
                const Spacer(),
                DeskIconAction(
                  icon: Icons.refresh,
                  tooltip: 'تحديث (F5)',
                  label: 'تحديث',
                  onPressed: widget.onRefresh,
                ),
              ],
            ),
            const SizedBox(height: DeskTokens.gap),
            DeskKpiStrip(
              items: <DeskKpi>[
                DeskKpi(
                  label: 'أصناف',
                  value: AppFormatters.integer(widget.items.length),
                  icon: Icons.inventory_2_outlined,
                ),
                DeskKpi(
                  label: 'معدود',
                  value: AppFormatters.integer(counted),
                  color: DeskTokens.green,
                  icon: Icons.check,
                ),
                DeskKpi(
                  label: 'لم يُعد',
                  value: AppFormatters.integer(widget.items.length - counted),
                  color: DeskTokens.amber,
                  icon: Icons.pending_outlined,
                ),
                DeskKpi(
                  label: 'فروق',
                  value: AppFormatters.integer(variances),
                  color: DeskTokens.red,
                  icon: Icons.warning_amber_outlined,
                ),
                DeskKpi(
                  label: 'التقدم',
                  value: '${(progress.clamp(0, 1) * 100).round()}%',
                  icon: Icons.trending_up,
                ),
              ],
            ),
            const SizedBox(height: DeskTokens.gap),
            Expanded(
              child: Container(
                decoration: DeskTokens.card(),
                clipBehavior: Clip.antiAlias,
                child: DeskTable<StockCountItem>(
                  rows: rows,
                  columns: _columns,
                  rowKey: (StockCountItem i) => i.id,
                  selectedKey: _selected?.id,
                  onSelect: (String key) => setState(() => _selectedId = key),
                  onOpen: (String key) {
                    setState(() => _selectedId = key);
                    for (final StockCountItem item in rows) {
                      if (item.id == key && widget.session.isDraft) {
                        widget.onEdit(item);
                        break;
                      }
                    }
                  },
                  onEscape: () => setState(() => _selectedId = null),
                  initialSortColumn: 0,
                  empty: const DeskMessage(
                    icon: Icons.search_off_outlined,
                    title: 'لا نتائج',
                    message: 'مفيش بند مطابق للبحث أو الفلتر.',
                  ),
                ),
              ),
            ),
            const SizedBox(height: DeskTokens.gap),
            DeskKeyBar(
              hints: <DeskKeyHint>[
                const DeskKeyHint('F2', 'بحث'),
                const DeskKeyHint('F3', 'فلتر'),
                const DeskKeyHint('F5', 'تحديث'),
                const DeskKeyHint('↑↓', 'تنقّل'),
                if (widget.session.isDraft)
                  const DeskKeyHint('Enter', 'عدّ الصنف'),
                const DeskKeyHint('Esc', 'رجوع'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
