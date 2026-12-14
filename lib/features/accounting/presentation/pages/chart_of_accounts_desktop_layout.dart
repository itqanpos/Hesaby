// lib/features/accounting/presentation/pages/chart_of_accounts_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../shared/desktop/desktop_kit.dart';
import '../../domain/entities/gl_account.dart';

/// دليل الحسابات على الديسكتوب: جدول كثيف + لوحة تفاصيل.
///
/// نفس بيانات الشاشة، بس بالشكل المعتمد للويندوز: بحث وفلتر نوع في شريط،
/// أعمدة قابلة للترتيب، ولوحة على الجنب بتفاصيل الحساب المختار.
class ChartOfAccountsDesktopLayout extends StatefulWidget {
  const ChartOfAccountsDesktopLayout({
    super.key,
    required this.accounts,
    required this.canManage,
    required this.onAdd,
    required this.onEdit,
    required this.onRefresh,
  });

  final List<GlAccount> accounts;
  final bool canManage;
  final VoidCallback onAdd;
  final ValueChanged<GlAccount> onEdit;
  final Future<void> Function() onRefresh;

  @override
  State<ChartOfAccountsDesktopLayout> createState() =>
      _ChartOfAccountsDesktopLayoutState();
}

class _ChartOfAccountsDesktopLayoutState
    extends State<ChartOfAccountsDesktopLayout> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  String _kind = 'all';
  String? _selectedId;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  List<GlAccount> get _filtered {
    final String query = _query.trim().toLowerCase();
    final List<GlAccount> rows = widget.accounts
        .where((GlAccount account) {
          if (_kind != 'all' && account.kind.name != _kind) return false;
          if (query.isEmpty) return true;
          return account.code.toLowerCase().contains(query) ||
              account.name.toLowerCase().contains(query);
        })
        .toList(growable: false);
    rows.sort((GlAccount a, GlAccount b) => a.code.compareTo(b.code));
    return rows;
  }

  GlAccount? get _selected {
    final List<GlAccount> rows = _filtered;
    if (rows.isEmpty) return null;
    for (final GlAccount account in rows) {
      if (account.id == _selectedId) return account;
    }
    return rows.first;
  }

  static DeskBadge _activeBadge(bool active) => active
      ? const DeskBadge(
          label: 'نشط',
          foreground: DeskColors.success,
          background: DeskColors.successBg,
        )
      : const DeskBadge(
          label: 'معطّل',
          foreground: DeskColors.neutral,
          background: DeskColors.neutralBg,
        );

  List<DesktopDataColumn<GlAccount>> get _columns =>
      <DesktopDataColumn<GlAccount>>[
        DesktopDataColumn<GlAccount>(
          label: 'الكود',
          width: 78,
          align: TextAlign.end,
          sortValue: (GlAccount a) => a.code,
          cell: (BuildContext context, GlAccount a) => Text(
            a.code,
            style: deskText(tabular: true, weight: FontWeight.w700),
          ),
        ),
        DesktopDataColumn<GlAccount>(
          label: 'الحساب',
          flex: 3,
          sortValue: (GlAccount a) => a.name,
          cell: (BuildContext context, GlAccount a) => Text(
            a.name,
            overflow: TextOverflow.ellipsis,
            style: deskText(
              color: a.isActive ? null : DeskColors.neutral,
            ),
          ),
        ),
        DesktopDataColumn<GlAccount>(
          label: 'النوع',
          width: 110,
          sortValue: (GlAccount a) => glKindLabel(a.kind),
          cell: (BuildContext context, GlAccount a) =>
              Text(glKindLabel(a.kind), style: deskText()),
        ),
        DesktopDataColumn<GlAccount>(
          label: 'يقبل قيود',
          width: 90,
          align: TextAlign.center,
          sortValue: (GlAccount a) => a.isPostable ? '1' : '0',
          cell: (BuildContext context, GlAccount a) => a.isPostable
              ? const Icon(Icons.check, size: 14, color: DeskColors.success)
              : Text('تجميعي', style: deskText(color: DeskColors.neutral)),
        ),
        DesktopDataColumn<GlAccount>(
          label: 'الحالة',
          width: 86,
          align: TextAlign.center,
          sortValue: (GlAccount a) => a.isActive ? '1' : '0',
          cell: (BuildContext context, GlAccount a) => _activeBadge(a.isActive),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final List<GlAccount> rows = _filtered;
    int postable = 0;
    int inactive = 0;
    for (final GlAccount account in widget.accounts) {
      if (account.isPostable) postable++;
      if (!account.isActive) inactive++;
    }

    return DeskShortcuts(
      onSearch: _searchFocus.requestFocus,
      onFilter: () => setState(() {
        _kind = switch (_kind) {
          'all' => GlAccountKind.asset.name,
          _ => 'all',
        };
      }),
      onRefresh: widget.onRefresh,
      onOpen: () {
        final GlAccount? account = _selected;
        if (account != null && widget.canManage) widget.onEdit(account);
      },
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
              title: 'دليل الحسابات',
              subtitle: '${rows.length} من ${widget.accounts.length} حساب',
              actions: <Widget>[
                if (widget.canManage)
                  DeskPrimaryButton(
                    label: 'حساب جديد',
                    icon: Icons.add,
                    onPressed: widget.onAdd,
                  ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            DeskFilterBar(
              children: <Widget>[
                DesktopSearchBox(
                  controller: _search,
                  focusNode: _searchFocus,
                  hint: 'ابحث بالكود أو اسم الحساب',
                  width: 280,
                  onChanged: (String value) => setState(() => _query = value),
                ),
                DeskSegmented<String>(
                  value: _kind,
                  onSelected: (String value) => setState(() => _kind = value),
                  options: <(String, String)>[
                    ('all', 'الكل'),
                    for (final GlAccountKind kind in GlAccountKind.values)
                      (kind.name, glKindLabel(kind)),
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
                DeskKpi('الحسابات', '${widget.accounts.length}',
                    icon: Icons.account_tree_outlined),
                DeskKpi('تقبل قيود', '$postable',
                    color: DeskColors.success, icon: Icons.check_circle_outline),
                DeskKpi('تجميعية', '${widget.accounts.length - postable}',
                    color: DeskColors.info, icon: Icons.folder_outlined),
                DeskKpi('معطّلة', '$inactive',
                    color: DeskColors.neutral, icon: Icons.block_outlined),
              ],
            ),
            const SizedBox(height: Desk.gap),
            Expanded(
              child: Container(
                decoration: deskPanelDecoration(context),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: DesktopDataTable<GlAccount>(
                        rows: rows,
                        columns: _columns,
                        rowKey: (GlAccount a) => a.id ?? a.code,
                        selectedKey: _selected?.id,
                        onSelect: (String key) =>
                            setState(() => _selectedId = key),
                        onOpen: (String key) {
                          for (final GlAccount account in rows) {
                            if ((account.id ?? account.code) == key) {
                              if (widget.canManage) widget.onEdit(account);
                              break;
                            }
                          }
                        },
                        onEscape: () => setState(() => _selectedId = null),
                        empty: const DeskErrorState(
                          icon: Icons.account_tree_outlined,
                          title: 'لا توجد حسابات',
                          message: 'مفيش دليل حسابات للشركة دي لسه.',
                        ),
                      ),
                    ),
                    _detail(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Desk.gap),
            const DeskKeyBar(
              hints: <(String, String)>[
                ('F2', 'بحث'),
                ('F3', 'فلتر النوع'),
                ('F5', 'تحديث'),
                ('↑↓', 'تنقّل'),
                ('Enter', 'تعديل الحساب'),
                ('Esc', 'إلغاء الاختيار'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail() {
    final GlAccount? account = _selected;
    if (account == null) {
      return const DeskSidePanel(
        title: 'تفاصيل الحساب',
        empty: DeskErrorState(
          icon: Icons.touch_app_outlined,
          title: 'اختر حساب',
          message: 'اختار صف من الجدول تشوف تفاصيله.',
        ),
      );
    }

    return DeskSidePanel(
      title: account.name,
      subtitle: 'كود ${account.code}',
      badges: <Widget>[_activeBadge(account.isActive)],
      actions: <Widget>[
        if (widget.canManage)
          DeskIconAction(
            icon: Icons.edit_outlined,
            tooltip: 'تعديل الحساب',
            label: 'تعديل',
            onPressed: () => widget.onEdit(account),
          ),
      ],
      children: <Widget>[
        DeskDetailRow(label: 'النوع', value: glKindLabel(account.kind), divider: true),
        DeskDetailRow(
          label: 'طبيعة الرصيد',
          value: account.normalSide == GlNormalSide.debit ? 'مدين' : 'دائن',
          divider: true,
        ),
        DeskDetailRow(
          label: 'يقبل قيود',
          value: account.isPostable ? 'نعم' : 'تجميعي',
          divider: true,
        ),
        DeskDetailRow(
          label: 'الحساب الأب',
          value: account.parentCode ?? '—',
          divider: true,
        ),
        DeskDetailRow(
          label: 'الحالة',
          value: account.isActive ? 'نشط' : 'معطّل',
          color: account.isActive ? DeskColors.success : DeskColors.neutral,
        ),
      ],
    );
  }
}
