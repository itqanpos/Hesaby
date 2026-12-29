// lib/shared/desktop/desktop_kit.dart
//
// Small building blocks shared by the Windows/desktop layouts: dense tables,
// compact chips, KPI strips, panel frames and the shortcut bar under the
// content. Everything here is presentation only — the screens keep their own
// providers and actions, so the phone layout is untouched.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../app/config/app_constants.dart';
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
  static const double pagePadding = 10;

  /// أيقونات هيدر الشاشة وأزرارها.
  static const double iconSize = 18;
  static const double iconSizeSmall = 16;

  /// مسافة رفيعة بين أيقونة ونص، وسُمك إطار الجدول الخارجي.
  static const double hairGap = 2;
  static const double tableEdge = 2;

  /// عروض أعمدة الجداول الديسكتوب اللي بتتكرر في أكتر من شاشة.
  static const double colQty = 90;
  static const double colValue = 100;
  static const double colDate = 130;
}

/// هل نعرض شكل الديسكتوب؟ بعرض النافذة نفسه: 1280 وأكبر = ديسكتوب، وأقل من
/// كده (1024 و900 مثلاً) = شكل الموبايل. قبل كده كان 1024، فكان بيقلب على
/// 1024–1279 وكان بيغيب على 1280 في المتصفح.
bool isDeskLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= AppConstants.deskMinWindowWidth;

/// زخرفة اللوحة البيضاء بحد رفيع — للاستخدام مع الحاويات المخصّصة.
BoxDecoration deskPanelDecoration(BuildContext context) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  return BoxDecoration(
    color: scheme.surface,
    borderRadius: BorderRadius.circular(Desk.radius),
    border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
  );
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
  static NumberFormat get _money => NumberFormat.currency(
        locale: 'en_US',
        symbol: AppFormatters.amountPrefix,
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
                    const SizedBox(width: AppSpacing.s8),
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
        // نفس توكن رأس جدول الموبايل (MobileSplitTable) بالظبط.
        color: scheme.surfaceContainerHighest,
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
          const SizedBox(width: AppSpacing.s2),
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

    final Widget tappable = column.sortKey == null || onSort == null
        ? cell
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSort!(column.sortKey!),
            child: cell,
          );

    // الـ Expanded لازم يكون ابن مباشر للـ Row، فالتغليف بيحصل جوه الخانة.
    return column.width != null
        ? SizedBox(width: column.width, child: tappable)
        : Expanded(flex: column.flex, child: tappable);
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
    this.striped = false,
  });

  final List<Widget> cells;
  final bool selected;
  final VoidCallback? onTap;
  final double height;
  final double leadingWidth;
  final Widget? leading;
  final Color? background;

  /// الصفوف المخططة (فردي/زوجي) زي جدول الموبايل.
  final bool striped;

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
                : widget.striped
                    ? scheme.surfaceContainerLow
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

/// مبلغ جوه جدول ديسكتوب: أخضر، وأحمر لو سالب — نفس عمود المبالغ في
/// جدول الموبايل (`MobileSplitTable.moneyColumn`).
class DeskMoneyText extends StatelessWidget {
  const DeskMoneyText(
    this.text, {
    super.key,
    this.size = Desk.fontSize,
    this.weight = FontWeight.w700,
  });

  final String text;
  final double size;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    // أول رقم في النص (العملة زي «ج.م» فيها نقطة، فمش بنجرد كل حاجة غير الأرقام).
    final RegExpMatch? match =
        RegExp(r'[-\u2212]?\d[\d,]*(?:\.\d+)?').firstMatch(text);
    final double? value = match == null
        ? null
        : double.tryParse(
            match.group(0)!.replaceAll(',', '').replaceAll('\u2212', '-'));
    // الصفر مش مبلغ: حبر عادي. السالب أحمر، والموجب أخضر.
    final Color? color = value == null || value == 0
        ? null
        : (value < 0 ? DeskColors.danger : DeskColors.success);
    return Text(
      text,
      style: deskText(size: size, weight: weight, tabular: true, color: color),
    );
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
    this.height,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color? color;
  final bool dense;

  /// ارتفاع صريح للشيب — بيستخدمه الكاشير التاتش عشان هدف اللمس يبقى ٤٤.
  final double? height;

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
          height: height ?? (dense ? 26 : 30),
          padding: EdgeInsets.symmetric(horizontal: height != null ? 12 : (dense ? 9 : 12)),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: height != null ? 18 : 14, color: fg),
                const SizedBox(width: 5),
              ],
              // الشيب بيقعد في صفوف ضيقة (زي سطر الخصم في نقطة البيع)، والنص
              // العربي أطول من المساحة أحيانًا فيطفح الـRow بخطوط حمرا.
              // Flexible + ellipsis بيخلّي الشيب يقصر بدل ما يطفح.
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: deskText(
                    size: Desk.smallFontSize,
                    weight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: fg,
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
            const SizedBox(width: AppSpacing.s4),
          ],
          // الشارة بتقعد جوه خانة ضيقة في الجداول: من غير maxLines/ellipsis
          // أي بادئة نصية أطول من الخانة بترسم شريط overflow بدل ما تتقص.
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  deskText(size: 11, weight: FontWeight.w700, color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

/// Inline KPI used in the thin strip above a table: muted label, bold value.
class DeskKpi {
  const DeskKpi(this.label, this.value,
      {this.color, this.icon, this.note, this.valueFirst = false});

  final String label;
  final String value;
  final Color? color;
  final IconData? icon;

  /// الرقم قبل الاسم — «24 زيارة» مش «زيارات 24».
  ///
  /// العربي بيقرا الرقم الأول وبعده الاسم، فالافتراضي (label الأول) بيطلع
  /// «زيارات 24». الافتراضي متسيب زي ما هو عشان الشاشات المنشورة ماتتغيّرش.
  final bool valueFirst;

  /// جملة قصيرة ورا الرقم بتقول الرقم ده بيعدّ إيه («3 فواتير هذا الشهر»).
  /// اختيارية: العناصر اللي مش محتاجة شرح مابتغيّرش شكلها.
  final String? note;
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
            // الاسم والرقم بيتبنوا مرة واحدة، والترتيب بس هو اللي بيتقلب:
            // العربي بيقرا الرقم الأول («24 زيارة»)، والافتراضي بيسيب الاسم
            // الأول عشان الشاشات المنشورة ماتتغيّرش.
            Row(
              mainAxisSize: MainAxisSize.min,
              // intl بيصدّر TextDirection بتاعه، فبناخد بتاع dart:ui بالاسم.
              textDirection: items[i].valueFirst
                  ? ui.TextDirection.ltr
                  : ui.TextDirection.rtl,
              children: <Widget>[
                Text(
                  items[i].label,
                  style: deskText(
                      size: Desk.smallFontSize, color: scheme.onSurfaceVariant),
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
            ),
            if ((items[i].note ?? '').isNotEmpty) ...<Widget>[
              const SizedBox(width: AppSpacing.s4),
              Text(
                items[i].note!,
                style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant),
              ),
            ],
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
            const SizedBox(width: AppSpacing.s4),
            Text(label, style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant)),
            const SizedBox(width: AppSpacing.s12),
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
      // الاسم للقارئ الصوتي: أيقونة لوحدها من غير `semanticLabel` بتظهر في شجرة
      // الوصول كزرار من غير اسم، والـtooltip لوحده مش كفاية لكل قارئ.
      child: Semantics(
        label: tooltip,
        button: true,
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
          const SizedBox(width: AppSpacing.s6),
        ],
        for (int i = 0; i < chips.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: AppSpacing.s4),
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
          const SizedBox(height: AppSpacing.s8),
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

// ============================================================================
// Generic dense table
// ============================================================================

/// A full desktop table: header with sorting, dense rows, selection and
/// keyboard navigation (↑ ↓ move, Enter opens, Esc clears).
///
/// The screen supplies the cells; sorting is local unless [onSort] is given, in
/// which case the screen sorts (server-side paging, for example) and the arrow
/// just reflects [sortKey]/[sortAscending].
class DesktopTableView<T> extends StatefulWidget {
  const DesktopTableView({
    super.key,
    required this.rows,
    required this.columns,
    required this.rowKey,
    required this.cells,
    this.selectedKey,
    this.onSelect,
    this.onOpen,
    this.onEscape,
    this.openOnTap = false,
    this.sortKey,
    this.sortAscending = true,
    this.onSort,
    this.sortValue,
    this.empty,
    this.autofocus = false,
  });

  final List<T> rows;
  final List<DesktopColumn> columns;
  final String Function(T row) rowKey;
  final List<Widget> Function(BuildContext context, T row, bool selected) cells;
  final String? selectedKey;
  final ValueChanged<String>? onSelect;
  final ValueChanged<String>? onOpen;
  final VoidCallback? onEscape;

  /// ضغطة الماوس على الصف تفتحه على طول (زي Enter)، بدل ما تحدد بس.
  final bool openOnTap;
  final String? sortKey;
  final bool sortAscending;
  final void Function(String sortKey, bool ascending)? onSort;
  final Comparable<Object?> Function(T row, String sortKey)? sortValue;
  final Widget? empty;
  final bool autofocus;

  @override
  State<DesktopTableView<T>> createState() => _DesktopTableViewState<T>();
}

class _DesktopTableViewState<T> extends State<DesktopTableView<T>> {
  late String? _sortKey = widget.sortKey;
  late bool _ascending = widget.sortAscending;
  final FocusNode _node = FocusNode(debugLabel: 'desktop-table');

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  List<T> get _rows {
    final List<T> rows = List<T>.of(widget.rows);
    final String? key = _sortKey;
    final Comparable<Object?> Function(T, String)? resolver = widget.sortValue;
    if (key == null || resolver == null || widget.onSort != null) {
      return rows;
    }
    rows.sort((T a, T b) {
      final int result = resolver(a, key).compareTo(resolver(b, key));
      return _ascending ? result : -result;
    });
    return rows;
  }

  void _handleSort(String key) {
    final bool nextAscending = _sortKey == key ? !_ascending : true;
    setState(() {
      _sortKey = key;
      _ascending = nextAscending;
    });
    widget.onSort?.call(key, nextAscending);
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final List<T> rows = _rows;
    final LogicalKeyboardKey key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (widget.onEscape == null) return KeyEventResult.ignored;
      widget.onEscape!();
      return KeyEventResult.handled;
    }
    if (rows.isEmpty) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final int step = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      int index = rows.indexWhere(
        (T row) => widget.rowKey(row) == widget.selectedKey,
      );
      index = index < 0 ? 0 : (index + step).clamp(0, rows.length - 1);
      widget.onSelect?.call(widget.rowKey(rows[index]));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final T row = rows.firstWhere(
        (T r) => widget.rowKey(r) == widget.selectedKey,
        orElse: () => rows.first,
      );
      widget.onOpen?.call(widget.rowKey(row));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final List<T> rows = _rows;
    return Focus(
      focusNode: _node,
      autofocus: widget.autofocus,
      onKeyEvent: _handleKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesktopTableHeader(
            columns: widget.columns,
            sortKey: _sortKey,
            ascending: _ascending,
            onSort: _handleSort,
          ),
          Expanded(
            child: rows.isEmpty
                ? (widget.empty ??
                    const DeskEmpty(
                      icon: Icons.inbox_outlined,
                      message: 'لا توجد بيانات',
                    ))
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemExtent: Desk.rowHeight,
                    itemCount: rows.length,
                    itemBuilder: (BuildContext context, int index) {
                      final T row = rows[index];
                      final String key = widget.rowKey(row);
                      return DesktopTableRow(
                        cells: widget.cells(
                          context,
                          row,
                          key == widget.selectedKey,
                        ),
                        selected: key == widget.selectedKey,
                        striped: index.isOdd,
                        onTap: () {
                          _node.requestFocus();
                          widget.onSelect?.call(key);
                          if (widget.openOnTap) {
                            widget.onOpen?.call(key);
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Filter-bar select
// ============================================================================

/// Compact popup select for the filter bar: «الحالة: الكل».
class DeskSelect<T> extends StatelessWidget {
  const DeskSelect({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.options,
    required this.onSelected,
    this.icon,
  });

  final String label;
  final String valueLabel;
  final List<(T, String)> options;
  final ValueChanged<T> onSelected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return PopupMenuButton<T>(
      tooltip: label,
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      onSelected: onSelected,
      itemBuilder: (BuildContext context) => <PopupMenuEntry<T>>[
        for (final (T value, String text) in options)
          PopupMenuItem<T>(
            value: value,
            height: 32,
            child: Text(text, style: deskText(size: Desk.fontSize)),
          ),
      ],
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 14, color: scheme.onSurfaceVariant),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: deskText(
                size: Desk.smallFontSize,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              valueLabel,
              style: deskText(
                size: Desk.smallFontSize,
                weight: FontWeight.w700,
              ),
            ),
            Icon(Icons.expand_more, size: 14, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Labelled compact action
// ============================================================================

/// Compact labelled action for a filter bar («صنف جديد», «فاتورة شراء»).
class DeskActionButton extends StatelessWidget {
  const DeskActionButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.primary = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool enabled = onPressed != null;
    final Color fg = primary ? Colors.white : scheme.onSurfaceVariant;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onPressed,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: primary
              ? (enabled
                  ? scheme.primary
                  : scheme.primary.withValues(alpha: 0.4))
              : scheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: primary ? Colors.transparent : scheme.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: deskText(
                size: Desk.smallFontSize,
                weight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Side detail panel
// ============================================================================

/// Side panel for the selected row's details — same frame as the invoices
/// screen, with an optional header and [DeskDetailRow] children.
class DeskSidePanel extends StatelessWidget {
  const DeskSidePanel({
    super.key,
    this.title,
    this.subtitle,
    this.badges = const <Widget>[],
    this.actions = const <Widget>[],
    this.children = const <Widget>[],
    this.empty,
    this.width = 340,
  });

  final String? title;
  final String? subtitle;
  final List<Widget> badges;
  final List<Widget> actions;
  final List<Widget> children;
  final Widget? empty;
  final double width;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isEmpty = children.isEmpty && empty != null;
    return SizedBox(
      width: width,
      child: Container(
        decoration: deskPanelDecoration(context),
        clipBehavior: Clip.antiAlias,
        child: isEmpty
            ? empty!
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 7),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                title ?? '',
                                style: deskText(
                                  size: Desk.titleFontSize,
                                  weight: FontWeight.w700,
                                  color: scheme.onSurface,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            for (final Widget action in actions) ...<Widget>[
                              const SizedBox(width: AppSpacing.s4),
                              action,
                            ],
                          ],
                        ),
                        if (subtitle != null) ...<Widget>[
                          const SizedBox(height: AppSpacing.s2),
                          Text(
                            subtitle!,
                            style: deskText(
                              size: Desk.smallFontSize,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (badges.isNotEmpty) ...<Widget>[
                          const SizedBox(height: AppSpacing.s6),
                          Wrap(spacing: 4, runSpacing: 4, children: badges),
                        ],
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.7),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// «label / value» row inside [DeskSidePanel].
class DeskDetailRow extends StatelessWidget {
  const DeskDetailRow({
    super.key,
    required this.label,
    required this.value,
    this.strong = false,
    this.color,
    this.divider = false,
  });

  final String label;
  final String value;
  final bool strong;
  final Color? color;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: divider
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
            )
          : null,
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: deskText(
              size: Desk.smallFontSize,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: AppSpacing.s12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: deskText(
                size: Desk.fontSize,
                weight: strong ? FontWeight.w700 : FontWeight.w500,
                color: color ?? scheme.onSurface,
                tabular: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small loading state for a desktop panel.
class DeskLoading extends StatelessWidget {
  const DeskLoading({super.key, this.label = 'جارٍ التحميل...'});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: AppSpacing.s8),
          Text(
            label,
            style: deskText(
              size: Desk.smallFontSize,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Page bar, sugar and states used by the inventory / catalogue / purchases
// screens. They sit on the primitives above so there is still one kit.
// ============================================================================

/// The titled bar at the top of a desktop screen: page title, context chips
/// and the screen actions.
class DeskPageBar extends StatelessWidget {
  const DeskPageBar({
    super.key,
    required this.title,
    this.subtitle,
    this.chips = const <Widget>[],
    this.actions = const <Widget>[],
  });

  final String title;
  final String? subtitle;
  final List<Widget> chips;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: deskPanelDecoration(context),
      child: Row(
        children: <Widget>[
          Text(
            title,
            style: deskText(
              size: Desk.titleFontSize,
              weight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          if (subtitle != null) ...<Widget>[
            const SizedBox(width: AppSpacing.s8),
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
          if (chips.isNotEmpty) ...<Widget>[
            const SizedBox(width: AppSpacing.s10),
            Container(
              width: 1,
              height: 20,
              color: scheme.outlineVariant.withValues(alpha: 0.7),
            ),
            const SizedBox(width: AppSpacing.s8),
            for (final Widget chip in chips) ...<Widget>[
              chip,
              const SizedBox(width: AppSpacing.s6),
            ],
          ],
          const Spacer(),
          for (final Widget action in actions) ...<Widget>[
            action,
            const SizedBox(width: AppSpacing.s6),
          ],
        ],
      ),
    );
  }
}

/// Context chip for [DeskPageBar] (branch, cashier, product filter).
class DeskTopChip extends StatelessWidget {
  const DeskTopChip({
    super.key,
    required this.icon,
    required this.label,
    this.value,
    this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(
          color: DeskColors.headerBg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 13, color: color ?? scheme.onSurfaceVariant),
            const SizedBox(width: AppSpacing.s4),
            Text(
              label,
              style: deskText(
                size: Desk.smallFontSize,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (value != null) ...<Widget>[
              const SizedBox(width: AppSpacing.s4),
              Text(
                value!,
                style: deskText(
                  size: Desk.smallFontSize,
                  weight: FontWeight.w700,
                  color: color ?? scheme.onSurface,
                ),
              ),
            ],
            if (onTap != null)
              Icon(
                Icons.expand_more,
                size: 13,
                color: scheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

/// One row of filter controls above a table.
class DeskFilterBar extends StatelessWidget {
  const DeskFilterBar({super.key, required this.children, this.height = 46});

  final List<Widget> children;
  final double height;

  @override
  Widget build(BuildContext context) {
    final List<Widget> row = <Widget>[
      for (int i = 0; i < children.length; i++) ...<Widget>[
        if (i > 0) const SizedBox(width: AppSpacing.s6),
        children[i],
      ],
    ];

    // `Spacer` محتاج عرض محدود، فمينفعش جوّه صف بيتزحلق. الشاشة اللي
    // بتحتاجه مسؤولة إنها تضغط اللي بعده بنفسها.
    final bool hasSpacer = children.any((Widget w) => w is Spacer);

    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: deskPanelDecoration(context),
      child: hasSpacer
          ? Row(children: row)
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(mainAxisSize: MainAxisSize.min, children: row),
            ),
    );
  }
}

/// Compact segmented filter built from [DeskChip]s.
class DeskSegmented<T> extends StatelessWidget {
  const DeskSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onSelected,
  });

  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return DeskChipGroup(
      chips: <Widget>[
        for (final (T optionValue, String label) in options)
          DeskChip(
            label: label,
            selected: optionValue == value,
            onTap: () => onSelected(optionValue),
          ),
      ],
    );
  }
}

/// Compact icon action; shows a label when one is given.
class DeskIconAction extends StatelessWidget {
  const DeskIconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.label,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final String? label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    if (label == null) {
      return DeskIconButton(
        icon: icon,
        tooltip: tooltip,
        onPressed: onPressed,
        color: active ? Theme.of(context).colorScheme.primary : null,
      );
    }
    return DeskActionButton(
      label: label!,
      icon: icon,
      onPressed: onPressed,
      primary: active,
    );
  }
}

/// Primary action in a page bar («صنف جديد», «فاتورة شراء»).
class DeskPrimaryButton extends StatelessWidget {
  const DeskPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return DeskActionButton(
      label: label,
      icon: icon,
      onPressed: onPressed,
      primary: true,
    );
  }
}

/// Shortcut bar: «F2 بحث · F3 فلتر · …».
class DeskKeyBar extends StatelessWidget {
  const DeskKeyBar({super.key, required this.hints});

  final List<(String, String)> hints;

  @override
  Widget build(BuildContext context) {
    return DesktopShortcutBar(items: hints);
  }
}

/// Error / empty state inside a desktop panel, with an optional action.
class DeskErrorState extends StatelessWidget {
  const DeskErrorState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: 26,
              color: danger ? DeskColors.danger : scheme.outline,
            ),
            const SizedBox(height: AppSpacing.s6),
            Text(
              title,
              textAlign: TextAlign.center,
              style: deskText(
                size: Desk.titleFontSize,
                weight: FontWeight.w700,
                color: danger ? DeskColors.danger : scheme.onSurface,
              ),
            ),
            if (message != null) ...<Widget>[
              const SizedBox(height: AppSpacing.s3),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: deskText(
                  size: Desk.smallFontSize,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (action != null) ...<Widget>[
              const SizedBox(height: AppSpacing.s8),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Binds the desktop function keys (F2 search, F3 filter, F5 refresh) for a
/// screen and keeps the keyboard focus in the page.
class DeskShortcuts extends StatelessWidget {
  const DeskShortcuts({
    super.key,
    required this.child,
    required this.onSearch,
    required this.onFilter,
    required this.onRefresh,
    this.onOpen,
    this.onEscape,
  });

  final Widget child;
  final VoidCallback onSearch;
  final VoidCallback onFilter;
  final VoidCallback onRefresh;
  final VoidCallback? onOpen;
  final VoidCallback? onEscape;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.f2): onSearch,
        const SingleActivator(LogicalKeyboardKey.f3): onFilter,
        const SingleActivator(LogicalKeyboardKey.f5): onRefresh,
        if (onOpen != null)
          const SingleActivator(LogicalKeyboardKey.f4): onOpen!,
        if (onEscape != null)
          const SingleActivator(LogicalKeyboardKey.escape): onEscape!,
      },
      child: Focus(autofocus: true, child: child),
    );
  }
}

/// A column of a typed desktop table: label, sizing, sort key and the cell
/// builder for one row.
class DesktopDataColumn<T> {
  const DesktopDataColumn({
    required this.label,
    required this.cell,
    this.width,
    this.flex = 1,
    this.align = TextAlign.start,
    this.sortKey,
    this.sortValue,
  });

  final String label;
  final Widget Function(BuildContext context, T row) cell;
  final double? width;
  final int flex;
  final TextAlign align;

  /// When set the header is sortable and reports this key.
  final String? sortKey;

  /// Value used for local sorting; ignored when the screen sorts itself.
  final Comparable<Object?> Function(T row)? sortValue;

  DesktopColumn toColumn() => DesktopColumn(
        label,
        width: width,
        flex: flex,
        align: align,
        // عمود عنده sortValue يبقى قابل للترتيب من غير ما الشاشة تكرر المفتاح.
        sortKey: sortKey ?? (sortValue != null ? label : null),
      );
}

/// Typed dense table on top of [DesktopTableView]: columns carry their own cell
/// builder, so a screen only describes its data once.
class DesktopDataTable<T> extends StatelessWidget {
  const DesktopDataTable({
    super.key,
    required this.rows,
    required this.columns,
    required this.rowKey,
    this.selectedKey,
    this.onSelect,
    this.onOpen,
    this.onEscape,
    this.openOnTap = false,
    this.sortKey,
    this.sortAscending = true,
    this.onSort,
    this.empty,
  });

  final List<T> rows;
  final List<DesktopDataColumn<T>> columns;
  final String Function(T row) rowKey;
  final String? selectedKey;
  final ValueChanged<String>? onSelect;
  final ValueChanged<String>? onOpen;
  final VoidCallback? onEscape;

  /// ضغطة الماوس على الصف تفتحه على طول (زي Enter)، بدل ما تحدد بس.
  final bool openOnTap;
  final String? sortKey;
  final bool sortAscending;
  final void Function(String sortKey, bool ascending)? onSort;
  final Widget? empty;

  @override
  Widget build(BuildContext context) {
    final String? firstSortKey = sortKey ??
        columns
            .map((DesktopDataColumn<T> c) => c.sortKey)
            .firstWhere((String? key) => key != null, orElse: () => null);

    return DesktopTableView<T>(
      rows: rows,
      columns: <DesktopColumn>[
        for (final DesktopDataColumn<T> column in columns) column.toColumn(),
      ],
      rowKey: rowKey,
      selectedKey: selectedKey,
      onSelect: onSelect,
      onOpen: onOpen,
      onEscape: onEscape,
      openOnTap: openOnTap,
      sortKey: firstSortKey,
      sortAscending: sortAscending,
      onSort: onSort,
      sortValue: (T row, String key) {
        for (final DesktopDataColumn<T> column in columns) {
          if (column.sortKey == key && column.sortValue != null) {
            return column.sortValue!(row);
          }
        }
        return 0;
      },
      empty: empty,
      cells: (BuildContext context, T row, bool selected) => <Widget>[
        for (final DesktopDataColumn<T> column in columns)
          DeskCell(
            column.cell(context, row),
            width: column.width,
            flex: column.flex,
            align: column.align,
          ),
      ],
    );
  }
}
