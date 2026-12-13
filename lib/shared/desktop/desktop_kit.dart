// lib/shared/desktop/desktop_kit.dart
//
// Small building blocks shared by the Windows/desktop layouts: dense tables,
// compact chips, KPI strips, panel frames and the shortcut bar under the
// content. Everything here is presentation only — the screens keep their own
// providers and actions, so the phone layout is untouched.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/formatters.dart';

/// Numbers used by every dense desktop table. The approved design is built on
/// a 30px row, an 11.5–12.5px type scale and tabular figures so columns of
/// money line up.
abstract final class Desk {
  static const double rowHeight = 30;
  static const double headerHeight = 28;
  static const double stripHeight = 34;
  static const double cellPadding = 8;
  static const double radius = 10;
  static const double fontSize = 12;
  static const double smallFontSize = 11.5;
  static const double titleFontSize = 13;
  static const double gap = 8;
}

/// Semantic colours used by the desktop tables and badges. They match the
/// palette already adopted for the desktop redesign (teal actions, sky info,
/// orange dues, green paid, red cancelled, purple invoices).
abstract final class DeskColors {
  static const Color success = Color(0xFF2E7D32);
  static const Color successBg = Color(0xFFE8F5E9);
  static const Color warning = Color(0xFFE65100);
  static const Color warningBg = Color(0xFFFFF3E0);
  static const Color danger = Color(0xFFC62828);
  static const Color dangerBg = Color(0xFFFFEBEE);
  static const Color info = Color(0xFF0369A1);
  static const Color infoBg = Color(0xFFE0F2FE);
  static const Color invoice = Color(0xFF6A1B9A);
  static const Color invoiceBg = Color(0xFFF3E5F5);
  static const Color neutral = Color(0xFF5B6B68);
  static const Color neutralBg = Color(0xFFF1F5F4);
  static const Color headerBg = Color(0xFFF7FAF9);
  static const Color rowHover = Color(0xFFF1F7F6);
  static const Color rowSelected = Color(0xFFE3F2EF);
}

/// Money and quantity formatting with tabular figures.
abstract final class DeskFormat {
  static final NumberFormat _money = NumberFormat.currency(
    locale: 'en_US',
    symbol: '${AppFormatters.currencySymbol} ',
    decimalDigits: 2,
  );

  static final NumberFormat _plainMoney = NumberFormat('#,##0.00', 'en_US');

  static final NumberFormat _qty = NumberFormat('#,##0.##', 'en_US');

  static String money(num value) => _money.format(value);

  static String amount(num value) => _plainMoney.format(value);

  static String quantity(num value) => _qty.format(value);

  static String count(num value) => NumberFormat.decimalPattern('en_US').format(value);
}

/// Text style helper: always tabular when [tabular] is set, so digits keep the
/// same width in every row.
TextStyle deskText({
  double size = Desk.fontSize,
  FontWeight weight = FontWeight.w500,
  Color? color,
  bool tabular = false,
  double? height,
}) {
  return TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    fontFeatures: tabular ? const <FontFeature>[FontFeature.tabularFigures()] : null,
  );
}

/// A white panel with a hairline border — the container every desktop screen
/// is made of.
class DesktopPanel extends StatelessWidget {
  const DesktopPanel({
    super.key,
    this.title,
    this.subtitle,
    this.actions = const <Widget>[],
    required this.child,
    this.padding = const EdgeInsets.all(0),
    this.clip = true,
  });

  final String? title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;
  final EdgeInsets padding;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(Desk.radius),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (title != null)
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: DeskColors.headerBg,
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Text(
                    title!,
                    style: deskText(
                      size: Desk.titleFontSize,
                      weight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (subtitle != null) ...<Widget>[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        subtitle!,
                        style: deskText(
                          size: Desk.smallFontSize,
                          color: scheme.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  const Spacer(),
                  ...actions,
                ],
              ),
            ),
          Expanded(child: Padding(padding: padding, child: child)),
        ],
      ),
    );
  }
}

/// One column of a desktop table. Either give it a [width] or let it share the
/// remaining space through [flex].
class DesktopColumn {
  const DesktopColumn(
    this.label, {
    this.width,
    this.flex = 1,
    this.align = TextAlign.start,
    this.sortKey,
  });

  final String label;
  final double? width;
  final int flex;
  final TextAlign align;

  /// When set, the header becomes tappable and reports this key to [onSort].
  final String? sortKey;
}

/// The header row of a desktop table.
class DesktopTableHeader extends StatelessWidget {
  const DesktopTableHeader({
    super.key,
    required this.columns,
    this.sortKey,
    this.ascending = true,
    this.onSort,
    this.trailingWidth = 0,
  });

  final List<DesktopColumn> columns;
  final String? sortKey;
  final bool ascending;
  final ValueChanged<String>? onSort;

  /// Reserved space at the start of the row (an add button column, for
  /// example) so the header lines up with the rows under it.
  final double trailingWidth;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      height: Desk.headerHeight,
      decoration: BoxDecoration(
        color: DeskColors.headerBg,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.8)),
        ),
      ),
      child: Row(
        children: <Widget>[
          if (trailingWidth > 0) SizedBox(width: trailingWidth),
          for (final DesktopColumn column in columns) _headerCell(context, column, scheme),
        ],
      ),
    );
  }

  Widget _headerCell(BuildContext context, DesktopColumn column, ColorScheme scheme) {
    final bool sorted = column.sortKey != null && column.sortKey == sortKey;
    final Widget label = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(
          child: Text(
            column.label,
            style: deskText(
              size: Desk.smallFontSize,
              weight: FontWeight.w600,
              color: sorted ? scheme.primary : scheme.onSurfaceVariant,
            ),
            textAlign: column.align,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (sorted) ...<Widget>[
          const SizedBox(width: 2),
          Icon(
            ascending ? Icons.arrow_drop_up : Icons.arrow_drop_down,
            size: 14,
            color: scheme.primary,
          ),
        ],
      ],
    );

    final Widget cell = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Desk.cellPadding),
      child: Align(
        alignment: column.align == TextAlign.start
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.centerEnd,
        child: label,
      ),
    );

    final Widget sized = column.width != null
        ? SizedBox(width: column.width, child: cell)
        : Expanded(flex: column.flex, child: cell);

    if (column.sortKey == null || onSort == null) return sized;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onSort!(column.sortKey!),
      child: sized,
    );
  }
}

/// One dense row of a desktop table. Handles hover and selection so rows read
/// as clickable without adding a card per row.
class DesktopTableRow extends StatefulWidget {
  const DesktopTableRow({
    super.key,
    required this.cells,
    this.selected = false,
    this.onTap,
    this.height = Desk.rowHeight,
    this.leadingWidth = 0,
    this.leading,
    this.background,
  });

  final List<Widget> cells;
  final bool selected;
  final VoidCallback? onTap;
  final double height;
  final double leadingWidth;
  final Widget? leading;
  final Color? background;

  @override
  State<DesktopTableRow> createState() => _DesktopTableRowState();
}

class _DesktopTableRowState extends State<DesktopTableRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color color = widget.background ??
        (widget.selected
            ? DeskColors.rowSelected
            : _hovered && widget.onTap != null
                ? DeskColors.rowHover
                : Colors.transparent);

    return MouseRegion(
      cursor: widget.onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: widget.height,
          decoration: BoxDecoration(
            color: color,
            border: Border(
              bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.35)),
            ),
          ),
          child: Row(
            children: <Widget>[
              if (widget.leadingWidth > 0)
                SizedBox(width: widget.leadingWidth, child: Center(child: widget.leading)),
              ...widget.cells,
            ],
          ),
        ),
      ),
    );
  }
}

/// A cell of a desktop table row.
class DeskCell extends StatelessWidget {
  const DeskCell(
    this.child, {
    super.key,
    this.width,
    this.flex = 1,
    this.align = TextAlign.start,
  });

  final Widget child;
  final double? width;
  final int flex;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final Widget inner = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Desk.cellPadding),
      child: Align(
        alignment: align == TextAlign.start
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.centerEnd,
        child: child,
      ),
    );
    if (width != null) return SizedBox(width: width, child: inner);
    return Expanded(flex: flex, child: inner);
  }
}

/// Compact pill used for filters, payment methods and quick presets.
class DeskChip extends StatelessWidget {
  const DeskChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.icon,
    this.color,
    this.dense = true,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color? color;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color accent = color ?? scheme.primary;
    final Color bg = selected ? accent.withValues(alpha: 0.12) : scheme.surface;
    final Color border = selected ? accent.withValues(alpha: 0.55) : scheme.outlineVariant;
    final Color fg = selected ? accent : scheme.onSurfaceVariant;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          height: dense ? 26 : 30,
          padding: EdgeInsets.symmetric(horizontal: dense ? 9 : 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: deskText(
                  size: Desk.smallFontSize,
                  weight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Status pill with a leading dot, used in table status columns.
class DeskBadge extends StatelessWidget {
  const DeskBadge({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.dot = true,
  });

  final String label;
  final Color foreground;
  final Color background;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (dot) ...<Widget>[
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(color: foreground, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: deskText(size: 11, weight: FontWeight.w700, color: foreground),
          ),
        ],
      ),
    );
  }
}

/// Inline KPI used in the thin strip above a table: muted label, bold value.
class DeskKpi {
  const DeskKpi(this.label, this.value, {this.color, this.icon});

  final String label;
  final String value;
  final Color? color;
  final IconData? icon;
}

class DesktopKpiStrip extends StatelessWidget {
  const DesktopKpiStrip({super.key, required this.items, this.trailing = const <Widget>[]});

  final List<DeskKpi> items;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      height: Desk.stripHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0)
              Container(
                width: 1,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: scheme.outlineVariant.withValues(alpha: 0.7),
              ),
            if (items[i].icon != null) ...<Widget>[
              Icon(items[i].icon, size: 14, color: items[i].color ?? scheme.onSurfaceVariant),
              const SizedBox(width: 5),
            ],
            Text(
              items[i].label,
              style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(width: 5),
            Text(
              items[i].value,
              style: deskText(
                size: Desk.fontSize,
                weight: FontWeight.w700,
                color: items[i].color ?? scheme.onSurface,
                tabular: true,
              ),
            ),
          ],
          const Spacer(),
          ...trailing,
        ],
      ),
    );
  }
}

/// The shortcut bar pinned under the content on desktop screens.
class DesktopShortcutBar extends StatelessWidget {
  const DesktopShortcutBar({super.key, required this.items, this.trailing = const <Widget>[]});

  final List<(String, String)> items;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: DeskColors.headerBg,
        border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.8))),
      ),
      child: Row(
        children: <Widget>[
          for (final (String key, String label) in items) ...<Widget>[
            _KeyCap(label: key),
            const SizedBox(width: 4),
            Text(label, style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant)),
            const SizedBox(width: 12),
          ],
          const Spacer(),
          ...trailing,
        ],
      ),
    );
  }
}

class _KeyCap extends StatelessWidget {
  const _KeyCap({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Text(
        label,
        style: deskText(size: 10.5, weight: FontWeight.w700, color: scheme.onSurfaceVariant),
      ),
    );
  }
}

/// Compact search box for the filter bars.
class DesktopSearchBox extends StatelessWidget {
  const DesktopSearchBox({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.focusNode,
    this.width = 260,
    this.shortcut,
    this.onClear,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final FocusNode? focusNode;
  final double width;
  final String? shortcut;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: width,
      height: 30,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        onChanged: onChanged,
        textAlignVertical: TextAlignVertical.center,
        style: deskText(size: Desk.fontSize),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: scheme.surface,
          hintText: hint,
          hintStyle: deskText(size: Desk.fontSize, color: scheme.onSurfaceVariant),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          prefixIcon: Icon(Icons.search, size: 16, color: scheme.onSurfaceVariant),
          prefixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          suffixIcon: controller.text.isEmpty
              ? (shortcut == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Center(
                        widthFactor: 1,
                        child: _KeyCap(label: shortcut!),
                      ),
                    ))
              : IconButton(
                  padding: EdgeInsets.zero,
                  iconSize: 14,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  tooltip: 'مسح البحث',
                  icon: const Icon(Icons.close),
                  onPressed: onClear,
                ),
          suffixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: scheme.outlineVariant),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: scheme.outlineVariant),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: scheme.primary, width: 1.4),
          ),
        ),
      ),
    );
  }
}

/// Small square icon button used inside panels and filter bars.
class DeskIconButton extends StatelessWidget {
  const DeskIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.color,
    this.size = 28,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onPressed,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
          ),
          child: Icon(
            icon,
            size: 15,
            color: onPressed == null
                ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
                : (color ?? scheme.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

/// A row of [DeskChip]s with a leading label, used for the quick filters.
class DeskChipGroup extends StatelessWidget {
  const DeskChipGroup({
    super.key,
    required this.chips,
    this.label,
  });

  final List<Widget> chips;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (label != null) ...<Widget>[
          Text(label!, style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant)),
          const SizedBox(width: 6),
        ],
        for (int i = 0; i < chips.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 4),
          chips[i],
        ],
      ],
    );
  }
}

/// Empty state used inside desktop panels.
class DeskEmpty extends StatelessWidget {
  const DeskEmpty({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 34, color: scheme.outline),
          const SizedBox(height: 8),
          Text(
            message,
            style: deskText(size: Desk.fontSize, color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
