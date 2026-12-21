// lib/features/inventory/presentation/pages/stock_count_session_detail_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/desktop/desktop_kit.dart';

import '../../../../core/utils/formatters.dart';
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
            foreground: DeskColors.warning,
            background: DeskColors.warningBg,
          ),
        StockCountStatus.confirmed => const DeskBadge(
            label: 'معتمدة',
            foreground: DeskColors.success,
            background: DeskColors.successBg,
          ),
        StockCountStatus.cancelled => const DeskBadge(
            label: 'ملغاة',
            foreground: DeskColors.danger,
            background: DeskColors.dangerBg,
          ),
        _ => const DeskBadge(
            label: 'غير معروفة',
            foreground: DeskColors.neutral,
            background: AppColors.surfaceMuted,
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

  List<DesktopDataColumn<StockCountItem>> get _columns =>
      <DesktopDataColumn<StockCountItem>>[
        DesktopDataColumn<StockCountItem>(
          label: 'الصنف',
          flex: 5,
          sortValue: (StockCountItem i) => i.productName ?? '',
          cell: (BuildContext context, StockCountItem i) => Text(
            i.productName ?? 'منتج محذوف',
            style: deskText(size: Desk.fontSize, weight: FontWeight.w700, tabular: true),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DesktopDataColumn<StockCountItem>(
          label: 'المتوقع',
          width: 84,
          align: TextAlign.end,
          sortValue: (StockCountItem i) => i.expectedQuantity,
          cell: (BuildContext context, StockCountItem i) => Text(
            AppFormatters.quantity(i.expectedQuantity),
            style: deskText(size: Desk.fontSize, tabular: true),
          ),
        ),
        DesktopDataColumn<StockCountItem>(
          label: 'المعدود',
          width: 84,
          align: TextAlign.end,
          sortValue: (StockCountItem i) => i.actualQuantity ?? -1,
          cell: (BuildContext context, StockCountItem i) => Text(
            i.isCounted ? AppFormatters.quantity(i.actualQuantity!) : '—',
            style: deskText(size: Desk.fontSize, weight: FontWeight.w700, tabular: true).copyWith(
              color: i.isCounted ? const Color(0xFF12211F) : DeskColors.neutral,
            ),
          ),
        ),
        DesktopDataColumn<StockCountItem>(
          label: 'الفرق',
          width: 78,
          align: TextAlign.end,
          sortValue: (StockCountItem i) => i.isCounted ? i.variance : 0,
          cell: (BuildContext context, StockCountItem i) {
            if (!i.isCounted) {
              return Text('—', style: deskText(size: Desk.fontSize, color: DeskColors.neutral));
            }
            if (!i.hasVariance) {
              return Text('0', style: deskText(size: Desk.fontSize, color: DeskColors.neutral));
            }
            return Text(
              '${i.variance > 0 ? '+' : '−'}${AppFormatters.quantity(i.variance.abs())}',
              style: deskText(size: Desk.fontSize, weight: FontWeight.w700, tabular: true).copyWith(
                color: i.variance > 0 ? DeskColors.success : DeskColors.danger,
              ),
            );
          },
        ),
        DesktopDataColumn<StockCountItem>(
          label: 'الوحدة',
          width: 84,
          cell: (BuildContext context, StockCountItem i) => Text(
            i.unitName ?? '—',
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
          ),
        ),
        DesktopDataColumn<StockCountItem>(
          label: 'الحالة',
          width: 84,
          cell: (BuildContext context, StockCountItem i) => i.isCounted
              ? (i.hasVariance
                  ? const DeskBadge(
                      label: 'فرق',
                      foreground: DeskColors.warning,
                      background: DeskColors.warningBg,
                    )
                  : const DeskBadge(
                      label: 'مطابق',
                      foreground: DeskColors.success,
                      background: DeskColors.successBg,
                    ))
              : const DeskBadge(
                  label: 'لم يُعد',
                  foreground: DeskColors.neutral,
                  background: AppColors.surfaceMuted,
                ),
        ),
        DesktopDataColumn<StockCountItem>(
          label: 'ملاحظات',
          flex: 3,
          cell: (BuildContext context, StockCountItem i) => Text(
            (i.notes ?? '').trim().isEmpty ? '—' : i.notes!.trim(),
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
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
          Desk.pagePadding,
          Desk.gap,
          Desk.pagePadding,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DeskPageBar(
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
            const SizedBox(height: Desk.gap),
            DeskFilterBar(
              children: <Widget>[
                DesktopSearchBox(
                  controller: _search,
                  focusNode: _searchFocus,
                  hint: 'ابحث باسم الصنف',
                  width: 260,
                  onChanged: (String value) => setState(() => _query = value),
                ),
                DeskSegmented<String>(
                  value: _mode,
                  onSelected: (String value) => setState(() => _mode = value),
                  options: const <(String, String)>[
                    ('all', 'الكل'),
                    ('uncounted', 'لم يُعد'),
                    ('variance', 'فيه فرق'),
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
            const SizedBox(height: Desk.gap),
            DesktopKpiStrip(
              items: <DeskKpi>[
                DeskKpi('أصناف', AppFormatters.integer(widget.items.length),
                  icon: Icons.inventory_2_outlined,
                ),
                DeskKpi('معدود', AppFormatters.integer(counted),
                  color: DeskColors.success,
                  icon: Icons.check,
                ),
                DeskKpi('لم يُعد', AppFormatters.integer(widget.items.length - counted),
                  color: DeskColors.warning,
                  icon: Icons.pending_outlined,
                ),
                DeskKpi('فروق', AppFormatters.integer(variances),
                  color: DeskColors.danger,
                  icon: Icons.warning_amber_outlined,
                ),
                DeskKpi('التقدم', '${(progress.clamp(0, 1) * 100).round()}%',
                  icon: Icons.trending_up,
                ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            Expanded(
              child: Container(
                decoration: deskPanelDecoration(context),
                clipBehavior: Clip.antiAlias,
                child: DesktopDataTable<StockCountItem>(
                  rows: rows,
                  columns: _columns,
                  rowKey: (StockCountItem i) => i.id,
                  selectedKey: _selected?.id,
                  // ضغطة الماوس بتفتح خانة «المعدود» على طول. قبل كده كانت
                  // بتحدد الصف بس، والفتح كان على Enter — وده مش سلوك ماوس.
                  openOnTap: widget.session.isDraft,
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
                  empty: const DeskErrorState(
                    icon: Icons.search_off_outlined,
                    title: 'لا نتائج',
                    message: 'مفيش بند مطابق للبحث أو الفلتر.',
                  ),
                ),
              ),
            ),
            const SizedBox(height: Desk.gap),
            DeskKeyBar(
              hints: <(String, String)>[
                const ('F2', 'بحث'),
                const ('F3', 'فلتر'),
                const ('F5', 'تحديث'),
                const ('↑↓', 'تنقّل'),
                if (widget.session.isDraft)
                  const ('Enter', 'عدّ الصنف'),
                const ('Esc', 'رجوع'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
