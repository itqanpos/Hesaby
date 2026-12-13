// lib/features/inventory/presentation/pages/stock_count_sessions_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_chrome.dart';
import '../../../../shared/desktop/desktop_controls.dart';
import '../../../../shared/desktop/desktop_table.dart';
import '../../../../shared/desktop/desktop_tokens.dart';
import '../../domain/entities/stock_count.dart';

/// جلسات الجرد على الديسكتوب: جدول كثيف + لوحة تفاصيل.
///
/// مفيش طباعة هنا — الطباعة هتتضاف بعد ما الشكل يخلص.
class StockCountSessionsDesktopLayout extends StatefulWidget {
  const StockCountSessionsDesktopLayout({
    super.key,
    required this.branchName,
    required this.sessions,
    required this.statusFilter,
    required this.onStatusChanged,
    required this.onRefresh,
    required this.onCreate,
    required this.onOpen,
  });

  final String branchName;
  final List<StockCountSession> sessions;
  final String? statusFilter;
  final ValueChanged<String?> onStatusChanged;
  final Future<void> Function() onRefresh;
  final VoidCallback onCreate;
  final ValueChanged<StockCountSession> onOpen;

  @override
  State<StockCountSessionsDesktopLayout> createState() =>
      _StockCountSessionsDesktopLayoutState();
}

class _StockCountSessionsDesktopLayoutState
    extends State<StockCountSessionsDesktopLayout> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  String? _selectedId;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  static String _statusLabel(String status) => switch (status) {
        StockCountStatus.draft => 'مسودة',
        StockCountStatus.confirmed => 'معتمدة',
        StockCountStatus.cancelled => 'ملغاة',
        _ => 'غير معروفة',
      };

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

  List<StockCountSession> get _filtered {
    final String query = _query.trim().toLowerCase();
    final List<StockCountSession> rows = widget.sessions
        .where((StockCountSession session) {
      if (query.isEmpty) return true;
      final String notes = (session.notes ?? '').toLowerCase();
      final String status = _statusLabel(session.status).toLowerCase();
      final String date = AppFormatters.dateTime(session.startedAt).toLowerCase();
      return notes.contains(query) ||
          status.contains(query) ||
          date.contains(query);
    }).toList(growable: true);
    rows.sort((StockCountSession a, StockCountSession b) =>
        b.startedAt.compareTo(a.startedAt));
    return rows;
  }

  StockCountSession? get _selected {
    final List<StockCountSession> rows = _filtered;
    if (rows.isEmpty) return null;
    for (final StockCountSession row in rows) {
      if (row.id == _selectedId) return row;
    }
    return rows.first;
  }

  List<DeskColumn<StockCountSession>> get _columns =>
      <DeskColumn<StockCountSession>>[
        DeskColumn<StockCountSession>(
          label: 'بدأت',
          width: 150,
          align: AlignmentDirectional.centerEnd,
          sortValue: (StockCountSession s) => s.startedAt,
          cell: (BuildContext context, StockCountSession s) => Text(
            AppFormatters.dateTime(s.startedAt.toLocal()),
            style: DeskTokens.cell,
          ),
        ),
        DeskColumn<StockCountSession>(
          label: 'الحالة',
          width: 84,
          sortValue: (StockCountSession s) => s.status,
          cell: (BuildContext context, StockCountSession s) =>
              _statusBadge(s.status),
        ),
        DeskColumn<StockCountSession>(
          label: 'الأصناف',
          width: 68,
          align: AlignmentDirectional.centerEnd,
          sortValue: (StockCountSession s) => s.itemCount,
          cell: (BuildContext context, StockCountSession s) => Text(
            AppFormatters.integer(s.itemCount),
            style: DeskTokens.cell,
          ),
        ),
        DeskColumn<StockCountSession>(
          label: 'المعدود',
          width: 68,
          align: AlignmentDirectional.centerEnd,
          sortValue: (StockCountSession s) => s.countedItemCount,
          cell: (BuildContext context, StockCountSession s) => Text(
            AppFormatters.integer(s.countedItemCount),
            style: DeskTokens.cell,
          ),
        ),
        DeskColumn<StockCountSession>(
          label: 'فروق',
          width: 60,
          align: AlignmentDirectional.centerEnd,
          sortValue: (StockCountSession s) => s.varianceItemCount,
          cell: (BuildContext context, StockCountSession s) => Text(
            AppFormatters.integer(s.varianceItemCount),
            style: DeskTokens.cellStrong.copyWith(
              color: s.varianceItemCount > 0
                  ? DeskTokens.amber
                  : DeskTokens.muted,
            ),
          ),
        ),
        DeskColumn<StockCountSession>(
          label: 'التقدم',
          width: 110,
          sortable: false,
          cell: (BuildContext context, StockCountSession s) => Row(
            children: <Widget>[
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: s.progress.clamp(0, 1).toDouble(),
                    minHeight: 5,
                    backgroundColor: DeskTokens.lineSoft,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      DeskTokens.brand,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '${(s.progress.clamp(0, 1) * 100).round()}%',
                style: DeskTokens.small,
              ),
            ],
          ),
        ),
        DeskColumn<StockCountSession>(
          label: 'ملاحظات',
          flex: 4,
          sortable: false,
          cell: (BuildContext context, StockCountSession s) => Text(
            s.hasNotes ? s.notes!.trim() : '—',
            style: DeskTokens.cellMuted,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final List<StockCountSession> rows = _filtered;
    int drafts = 0;
    int confirmed = 0;
    int variances = 0;
    for (final StockCountSession session in widget.sessions) {
      if (session.isDraft) drafts++;
      if (session.isConfirmed) confirmed++;
      if (session.varianceItemCount > 0) variances++;
    }

    return DeskShortcuts(
      onSearch: _searchFocus.requestFocus,
      onFilter: () => widget.onStatusChanged(switch (widget.statusFilter) {
        null => StockCountStatus.draft,
        StockCountStatus.draft => StockCountStatus.confirmed,
        StockCountStatus.confirmed => StockCountStatus.cancelled,
        _ => null,
      }),
      onRefresh: widget.onRefresh,
      onOpen: () {
        final StockCountSession? session = _selected;
        if (session != null) widget.onOpen(session);
      },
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
              title: 'جلسات الجرد',
              subtitle: '${rows.length} من ${widget.sessions.length} جلسة',
              chips: <Widget>[
                DeskTopChip(
                  icon: Icons.storefront_outlined,
                  label: 'الفرع',
                  value: widget.branchName,
                ),
              ],
              actions: <Widget>[
                DeskPrimaryButton(
                  label: 'جرد جديد',
                  icon: Icons.add,
                  onPressed: widget.onCreate,
                ),
              ],
            ),
            const SizedBox(height: DeskTokens.gap),
            DeskFilterBar(
              children: <Widget>[
                DeskSearchField(
                  controller: _search,
                  focusNode: _searchFocus,
                  hint: 'ابحث في الملاحظات أو التاريخ',
                  width: 260,
                  onChanged: (String value) => setState(() => _query = value),
                ),
                DeskSegmented<String>(
                  value: widget.statusFilter ?? 'all',
                  onSelected: (String value) => widget
                      .onStatusChanged(value == 'all' ? null : value),
                  options: const <DeskOption<String>>[
                    DeskOption<String>(value: 'all', label: 'الكل'),
                    DeskOption<String>(
                      value: StockCountStatus.draft,
                      label: 'مسودة',
                    ),
                    DeskOption<String>(
                      value: StockCountStatus.confirmed,
                      label: 'معتمدة',
                    ),
                    DeskOption<String>(
                      value: StockCountStatus.cancelled,
                      label: 'ملغاة',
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
                  label: 'جلسات',
                  value: AppFormatters.integer(widget.sessions.length),
                  icon: Icons.fact_check_outlined,
                ),
                DeskKpi(
                  label: 'مسودة',
                  value: AppFormatters.integer(drafts),
                  color: DeskTokens.amber,
                  icon: Icons.edit_note,
                ),
                DeskKpi(
                  label: 'معتمدة',
                  value: AppFormatters.integer(confirmed),
                  color: DeskTokens.green,
                  icon: Icons.check_circle_outline,
                ),
                DeskKpi(
                  label: 'فيها فروق',
                  value: AppFormatters.integer(variances),
                  color: DeskTokens.red,
                  icon: Icons.warning_amber_outlined,
                ),
              ],
            ),
            const SizedBox(height: DeskTokens.gap),
            Expanded(
              child: Container(
                decoration: DeskTokens.card(),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: DeskTable<StockCountSession>(
                        rows: rows,
                        columns: _columns,
                        rowKey: (StockCountSession s) => s.id,
                        selectedKey: _selected?.id,
                        onSelect: (String key) =>
                            setState(() => _selectedId = key),
                        onOpen: (String key) {
                          for (final StockCountSession session in rows) {
                            if (session.id == key) {
                              widget.onOpen(session);
                              break;
                            }
                          }
                        },
                        onEscape: () => setState(() => _selectedId = null),
                        initialSortColumn: 0,
                        initialSortAscending: false,
                        empty: const DeskMessage(
                          icon: Icons.fact_check_outlined,
                          title: 'لا توجد جلسات جرد',
                          message: 'ابدأ جلسة جرد جديدة من زر «جرد جديد».',
                        ),
                      ),
                    ),
                    _detail(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: DeskTokens.gap),
            const DeskKeyBar(
              hints: <DeskKeyHint>[
                DeskKeyHint('F2', 'بحث'),
                DeskKeyHint('F3', 'فلتر الحالة'),
                DeskKeyHint('F5', 'تحديث'),
                DeskKeyHint('↑↓', 'تنقّل'),
                DeskKeyHint('Enter', 'فتح الجلسة'),
                DeskKeyHint('Esc', 'رجوع'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail() {
    final StockCountSession? session = _selected;
    if (session == null) {
      return const DeskDetailPanel(
        title: 'تفاصيل الجلسة',
        empty: DeskMessage(
          icon: Icons.touch_app_outlined,
          title: 'اختر جلسة',
          message: 'اختار صف من الجدول تشوف تفاصيله.',
        ),
      );
    }

    return DeskDetailPanel(
      title: 'جلسة ${_statusLabel(session.status)}',
      subtitle: AppFormatters.dateTime(session.startedAt.toLocal()),
      badges: <Widget>[_statusBadge(session.status)],
      actions: <Widget>[
        DeskIconAction(
          icon: Icons.open_in_new,
          tooltip: 'فتح الجلسة',
          label: 'فتح',
          onPressed: () => widget.onOpen(session),
        ),
      ],
      children: <Widget>[
        DeskDetailRow(
          label: 'الأصناف',
          value: AppFormatters.integer(session.itemCount),
          divider: true,
        ),
        DeskDetailRow(
          label: 'المعدود',
          value: AppFormatters.integer(session.countedItemCount),
          divider: true,
        ),
        DeskDetailRow(
          label: 'فروق',
          value: AppFormatters.integer(session.varianceItemCount),
          color: session.varianceItemCount > 0 ? DeskTokens.amber : null,
          divider: true,
        ),
        DeskDetailRow(
          label: 'التقدم',
          value: '${(session.progress.clamp(0, 1) * 100).round()}%',
          strong: true,
          divider: true,
        ),
        if (session.confirmedAt != null)
          DeskDetailRow(
            label: 'اتعمدت في',
            value: AppFormatters.dateTime(session.confirmedAt!.toLocal()),
            divider: true,
          ),
        if (session.cancelledAt != null)
          DeskDetailRow(
            label: 'اتلغت في',
            value: AppFormatters.dateTime(session.cancelledAt!.toLocal()),
            divider: true,
          ),
        DeskDetailRow(
          label: 'ملاحظات',
          value: session.hasNotes ? session.notes!.trim() : '—',
        ),
      ],
    );
  }
}
