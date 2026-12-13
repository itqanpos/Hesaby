// lib/shared/desktop/desktop_catalog_layout.dart

import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';
import 'desktop_chrome.dart';
import 'desktop_controls.dart';
import 'desktop_table.dart';
import 'desktop_tokens.dart';

/// صف في شاشة كتالوج بسيطة (وحدة، فئة، ...).
@immutable
class DeskCatalogRow {
  const DeskCatalogRow({
    required this.id,
    required this.title,
    this.subtitle,
    this.description,
    this.order,
    this.isActive = true,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? description;
  final int? order;
  final bool isActive;
}

/// شاشة كتالوج على الديسكتوب: جدول كثيف + لوحة تفاصيل فيها الإجراءات.
///
/// بتتستخدم للوحدات والفئات — نفس الشكل ونفس السلوك، والفرق في الداتا
/// والإجراءات اللي بتتمرر من الشاشة الأم.
class DeskCatalogLayout extends StatefulWidget {
  const DeskCatalogLayout({
    super.key,
    required this.title,
    required this.rows,
    required this.addLabel,
    required this.onAdd,
    required this.onRefresh,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
    this.nameLabel = 'الاسم',
    this.descriptionLabel = 'الوصف',
    this.canWrite = true,
  });

  final String title;
  final List<DeskCatalogRow> rows;
  final String addLabel;
  final VoidCallback onAdd;
  final Future<void> Function() onRefresh;
  final ValueChanged<DeskCatalogRow> onEdit;
  final ValueChanged<DeskCatalogRow> onToggle;
  final ValueChanged<DeskCatalogRow> onDelete;
  final String nameLabel;
  final String descriptionLabel;
  final bool canWrite;

  @override
  State<DeskCatalogLayout> createState() => _DeskCatalogLayoutState();
}

class _DeskCatalogLayoutState extends State<DeskCatalogLayout> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  String _status = 'all';
  String? _selectedId;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  List<DeskCatalogRow> get _filtered {
    final String query = _query.trim().toLowerCase();
    final List<DeskCatalogRow> rows = widget.rows.where((DeskCatalogRow row) {
      if (_status == 'active' && !row.isActive) return false;
      if (_status == 'inactive' && row.isActive) return false;
      if (query.isEmpty) return true;
      return row.title.toLowerCase().contains(query) ||
          (row.subtitle ?? '').toLowerCase().contains(query) ||
          (row.description ?? '').toLowerCase().contains(query);
    }).toList(growable: true);
    rows.sort((DeskCatalogRow a, DeskCatalogRow b) {
      final int left = a.order ?? 0;
      final int right = b.order ?? 0;
      if (left != right) return left.compareTo(right);
      return a.title.compareTo(b.title);
    });
    return rows;
  }

  DeskCatalogRow? get _selected {
    final List<DeskCatalogRow> rows = _filtered;
    if (rows.isEmpty) return null;
    for (final DeskCatalogRow row in rows) {
      if (row.id == _selectedId) return row;
    }
    return rows.first;
  }

  DeskBadge _badge(bool isActive) => isActive
      ? const DeskBadge(
          label: 'مفعّل',
          color: DeskTokens.green,
          background: DeskTokens.greenSoft,
        )
      : const DeskBadge(
          label: 'موقوف',
          color: DeskTokens.muted,
          background: Color(0xFFF3F6F5),
        );

  List<DeskColumn<DeskCatalogRow>> get _columns =>
      <DeskColumn<DeskCatalogRow>>[
        DeskColumn<DeskCatalogRow>(
          label: widget.nameLabel,
          flex: 5,
          sortValue: (DeskCatalogRow r) => r.title,
          cell: (BuildContext context, DeskCatalogRow r) => Row(
            children: <Widget>[
              Flexible(
                child: Text(
                  r.title,
                  style: DeskTokens.cellStrong,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (r.subtitle != null && r.subtitle!.isNotEmpty) ...<Widget>[
                const SizedBox(width: 6),
                Text(r.subtitle!, style: DeskTokens.small),
              ],
            ],
          ),
        ),
        DeskColumn<DeskCatalogRow>(
          label: widget.descriptionLabel,
          flex: 5,
          sortable: false,
          cell: (BuildContext context, DeskCatalogRow r) => Text(
            (r.description ?? '').trim().isEmpty ? '—' : r.description!.trim(),
            style: DeskTokens.cellMuted,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DeskColumn<DeskCatalogRow>(
          label: 'الترتيب',
          width: 70,
          align: AlignmentDirectional.centerEnd,
          sortValue: (DeskCatalogRow r) => r.order ?? 0,
          cell: (BuildContext context, DeskCatalogRow r) => Text(
            r.order == null ? '—' : AppFormatters.integer(r.order!),
            style: DeskTokens.cell,
          ),
        ),
        DeskColumn<DeskCatalogRow>(
          label: 'الحالة',
          width: 74,
          sortable: false,
          cell: (BuildContext context, DeskCatalogRow r) => _badge(r.isActive),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final List<DeskCatalogRow> rows = _filtered;
    final int active =
        widget.rows.where((DeskCatalogRow r) => r.isActive).length;

    return DeskShortcuts(
      onSearch: _searchFocus.requestFocus,
      onFilter: () => setState(() {
        _status = switch (_status) {
          'all' => 'active',
          'active' => 'inactive',
          _ => 'all',
        };
      }),
      onRefresh: widget.onRefresh,
      onOpen: () {
        final DeskCatalogRow? row = _selected;
        if (row != null && widget.canWrite) widget.onEdit(row);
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
              title: widget.title,
              subtitle: '${rows.length} من ${widget.rows.length}',
              actions: <Widget>[
                if (widget.canWrite)
                  DeskPrimaryButton(
                    label: widget.addLabel,
                    icon: Icons.add,
                    onPressed: widget.onAdd,
                  ),
              ],
            ),
            const SizedBox(height: DeskTokens.gap),
            DeskFilterBar(
              children: <Widget>[
                DeskSearchField(
                  controller: _search,
                  focusNode: _searchFocus,
                  hint: 'ابحث بالاسم',
                  width: 240,
                  onChanged: (String value) => setState(() => _query = value),
                ),
                DeskSegmented<String>(
                  value: _status,
                  onSelected: (String value) => setState(() => _status = value),
                  options: const <DeskOption<String>>[
                    DeskOption<String>(value: 'all', label: 'الكل'),
                    DeskOption<String>(value: 'active', label: 'مفعّل'),
                    DeskOption<String>(value: 'inactive', label: 'موقوف'),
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
                  label: 'الإجمالي',
                  value: AppFormatters.integer(widget.rows.length),
                  icon: Icons.list_alt,
                ),
                DeskKpi(
                  label: 'مفعّل',
                  value: AppFormatters.integer(active),
                  color: DeskTokens.green,
                  icon: Icons.check_circle_outline,
                ),
                DeskKpi(
                  label: 'موقوف',
                  value: AppFormatters.integer(widget.rows.length - active),
                  color: DeskTokens.muted,
                  icon: Icons.pause_circle_outline,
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
                      child: DeskTable<DeskCatalogRow>(
                        rows: rows,
                        columns: _columns,
                        rowKey: (DeskCatalogRow r) => r.id,
                        selectedKey: _selected?.id,
                        onSelect: (String key) =>
                            setState(() => _selectedId = key),
                        onOpen: (String key) {
                          for (final DeskCatalogRow row in rows) {
                            if (row.id == key && widget.canWrite) {
                              widget.onEdit(row);
                              break;
                            }
                          }
                        },
                        onEscape: () => setState(() => _selectedId = null),
                        initialSortColumn: 0,
                        empty: const DeskMessage(
                          icon: Icons.search_off_outlined,
                          title: 'لا نتائج',
                          message: 'مفيش عنصر مطابق للبحث أو الفلتر.',
                        ),
                      ),
                    ),
                    _detail(),
                  ],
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
                if (widget.canWrite) const DeskKeyHint('Enter', 'تعديل'),
                const DeskKeyHint('Esc', 'رجوع'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail() {
    final DeskCatalogRow? row = _selected;
    if (row == null) {
      return const DeskDetailPanel(
        title: 'التفاصيل',
        empty: DeskMessage(
          icon: Icons.touch_app_outlined,
          title: 'اختر عنصر',
          message: 'اختار صف من الجدول تشوف تفاصيله.',
        ),
      );
    }

    return DeskDetailPanel(
      title: row.title,
      subtitle: row.subtitle,
      badges: <Widget>[_badge(row.isActive)],
      actions: <Widget>[
        if (widget.canWrite)
          DeskIconAction(
            icon: Icons.edit_outlined,
            tooltip: 'تعديل',
            onPressed: () => widget.onEdit(row),
          ),
        if (widget.canWrite)
          DeskIconAction(
            icon: row.isActive
                ? Icons.pause_circle_outline
                : Icons.play_circle_outline,
            tooltip: row.isActive ? 'إيقاف' : 'تفعيل',
            onPressed: () => widget.onToggle(row),
          ),
        if (widget.canWrite)
          DeskIconAction(
            icon: Icons.delete_outline,
            tooltip: 'حذف',
            onPressed: () => widget.onDelete(row),
          ),
      ],
      children: <Widget>[
        DeskDetailRow(
          label: 'الاسم',
          value: row.title,
          strong: true,
          divider: true,
        ),
        if (row.subtitle != null)
          DeskDetailRow(label: 'الرمز', value: row.subtitle!, divider: true),
        if (row.description != null)
          DeskDetailRow(
            label: widget.descriptionLabel,
            value:
                row.description!.trim().isEmpty ? '—' : row.description!.trim(),
            divider: true,
          ),
        if (row.order != null)
          DeskDetailRow(
            label: 'الترتيب',
            value: AppFormatters.integer(row.order!),
            divider: true,
          ),
        DeskDetailRow(label: 'الحالة', value: row.isActive ? 'مفعّل' : 'موقوف'),
      ],
    );
  }
}
