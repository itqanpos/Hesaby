// lib/shared/desktop/desktop_chrome.dart

import 'package:flutter/material.dart';

import 'desktop_tokens.dart';

/// توب بار الشاشة: العنوان + شرائح السياق (فرع/مستخدم) + أزرار الشاشة.
class DeskTopBar extends StatelessWidget {
  const DeskTopBar({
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
    return Container(
      height: DeskTokens.topBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: DeskTokens.card(),
      child: Row(
        children: <Widget>[
          Text(title, style: DeskTokens.title),
          if (subtitle != null) ...<Widget>[
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                subtitle!,
                style: DeskTokens.small,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          if (chips.isNotEmpty) ...<Widget>[
            const SizedBox(width: 10),
            Container(width: 1, height: 20, color: DeskTokens.border),
            const SizedBox(width: 8),
            for (final Widget chip in chips) ...<Widget>[
              chip,
              const SizedBox(width: 6),
            ],
          ],
          const Spacer(),
          for (final Widget action in actions) ...<Widget>[
            action,
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

/// شريحة سياق في التوب بار (الفرع، المستخدم، الحالة).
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F9F9),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: DeskTokens.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 13, color: color ?? DeskTokens.muted),
            const SizedBox(width: 4),
            Text(label, style: DeskTokens.small),
            if (value != null) ...<Widget>[
              const SizedBox(width: 4),
              Text(
                value!,
                style: DeskTokens.smallStrong.copyWith(
                  color: color ?? DeskTokens.text,
                ),
              ),
            ],
            if (onTap != null)
              const Icon(
                Icons.expand_more,
                size: 13,
                color: DeskTokens.mutedSoft,
              ),
          ],
        ),
      ),
    );
  }
}

/// عنصر في شريط الأرقام المضغوط.
@immutable
class DeskKpi {
  const DeskKpi({
    required this.label,
    required this.value,
    this.color,
    this.icon,
  });

  final String label;
  final String value;
  final Color? color;
  final IconData? icon;
}

/// شريط أرقام مضغوط: «128 صنف · 24,850 قيمة · 6 نواقص».
class DeskKpiStrip extends StatelessWidget {
  const DeskKpiStrip({super.key, required this.items});

  final List<DeskKpi> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: DeskTokens.card(),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0) ...<Widget>[
              const SizedBox(width: 10),
              Container(width: 1, height: 18, color: DeskTokens.border),
              const SizedBox(width: 10),
            ],
            if (items[i].icon != null) ...<Widget>[
              Icon(
                items[i].icon,
                size: 13,
                color: items[i].color ?? DeskTokens.mutedSoft,
              ),
              const SizedBox(width: 4),
            ],
            Text(items[i].label, style: DeskTokens.kpiLabel),
            const SizedBox(width: 5),
            Text(
              items[i].value,
              style: DeskTokens.kpiValue.copyWith(
                color: items[i].color ?? DeskTokens.text,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// لوحة التفاصيل الجانبية — بتفضل جنب القايمة عشان تختار من غير ما تسيبها.
class DeskDetailPanel extends StatelessWidget {
  const DeskDetailPanel({
    super.key,
    required this.title,
    this.subtitle,
    this.badges = const <Widget>[],
    this.actions = const <Widget>[],
    this.children = const <Widget>[],
    this.empty,
    this.width = DeskTokens.detailWidth,
  });

  final String title;
  final String? subtitle;
  final List<Widget> badges;
  final List<Widget> actions;
  final List<Widget> children;
  final Widget? empty;
  final double width;

  @override
  Widget build(BuildContext context) {
    final bool isEmpty = children.isEmpty && empty != null;
    return Container(
      width: width,
      decoration: const BoxDecoration(
        color: DeskTokens.surface,
        border: BorderDirectional(
          start: BorderSide(color: DeskTokens.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        title,
                        style: DeskTokens.sectionTitle,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    for (final Widget action in actions) ...<Widget>[
                      const SizedBox(width: 4),
                      action,
                    ],
                  ],
                ),
                if (subtitle != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: DeskTokens.small),
                ],
                if (badges.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Wrap(spacing: 4, runSpacing: 4, children: badges),
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: DeskTokens.border),
          Expanded(
            child: isEmpty
                ? empty!
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// صف «اسم / قيمة» جوه لوحة التفاصيل.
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
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: divider
          ? const BoxDecoration(
              border: Border(bottom: BorderSide(color: DeskTokens.lineSoft)),
            )
          : null,
      child: Row(
        children: <Widget>[
          Text(label, style: DeskTokens.small),
          const Spacer(),
          Text(
            value,
            style: strong
                ? DeskTokens.cellStrong.copyWith(color: color ?? DeskTokens.text)
                : DeskTokens.cell.copyWith(color: color ?? DeskTokens.text),
          ),
        ],
      ),
    );
  }
}

/// عنوان قسم جوه لوحة التفاصيل.
class DeskDetailSection extends StatelessWidget {
  const DeskDetailSection({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Row(
        children: <Widget>[
          Text(title, style: DeskTokens.smallStrong),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// حالة تحميل داخل الشاشة.
class DeskLoading extends StatelessWidget {
  const DeskLoading({super.key, this.label = 'جارٍ التحميل...'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Text(label, style: DeskTokens.small),
        ],
      ),
    );
  }
}

/// حالة فاضية أو خطأ داخل الشاشة.
class DeskMessage extends StatelessWidget {
  const DeskMessage({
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: 26,
              color: danger ? DeskTokens.red : DeskTokens.mutedSoft,
            ),
            const SizedBox(height: 6),
            Text(
              title,
              textAlign: TextAlign.center,
              style: DeskTokens.sectionTitle.copyWith(
                color: danger ? DeskTokens.red : DeskTokens.text,
              ),
            ),
            if (message != null) ...<Widget>[
              const SizedBox(height: 3),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: DeskTokens.small,
              ),
            ],
            if (action != null) ...<Widget>[
              const SizedBox(height: 8),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
