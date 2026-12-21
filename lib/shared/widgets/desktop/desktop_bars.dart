// lib/shared/widgets/desktop/desktop_bars.dart

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';

/// How a KPI number reads at a glance.
enum DesktopKpiTone { neutral, primary, success, warning, danger, info }

/// One cell of a [DesktopKpiStrip].
@immutable
class DesktopKpi {
  const DesktopKpi(
    this.label,
    this.value, {
    this.tone = DesktopKpiTone.neutral,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final DesktopKpiTone tone;

  /// Draws the value a step larger — the one number the report is about.
  final bool emphasized;
}

/// The single-row summary a desktop window shows instead of a grid of cards.
///
/// Every report answers "how much, how many" before it answers anything else,
/// and a row of six numbers fits in 42px where six cards take 300.
class DesktopKpiStrip extends StatelessWidget {
  const DesktopKpiStrip({super.key, required this.items});

  final List<DesktopKpi> items;

  static Color _toneColor(BuildContext context, DesktopKpiTone tone) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return switch (tone) {
      DesktopKpiTone.neutral => scheme.onSurface,
      DesktopKpiTone.primary => scheme.primary,
      DesktopKpiTone.success => AppColors.success,
      DesktopKpiTone.warning => AppColors.warning,
      DesktopKpiTone.danger => AppColors.danger,
      DesktopKpiTone.info => AppColors.infoSky,
    };
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0)
              Container(
                width: 1,
                height: 22,
                color: scheme.outlineVariant,
              ),
            Expanded(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: <Widget>[
                    // الرقم بيتصغّر عشان يبان كامل، واللي بيتقصّ هو النص:
                    // «47,189.95» مش ممكن يظهر «47,189.00» ولا «…168,» —
                    // رقم مالي ناقص أسوأ من رقم صغير.
                    Flexible(
                      flex: 3,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          items[i].value,
                          maxLines: 1,
                          softWrap: false,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: _toneColor(context, items[i].tone),
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                            fontSize: items[i].emphasized ? 15 : 13.5,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s6),
                    Flexible(
                      flex: 2,
                      child: Text(
                        items[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The thin bar at the top of a desktop screen: the page title, the filters
/// and the actions, all on one line, so the table gets the rest of the height.
class DesktopPageBar extends StatelessWidget {
  const DesktopPageBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading = const <Widget>[],
    this.actions = const <Widget>[],
    this.search,
  });

  final String title;
  final String? subtitle;

  /// Filter controls (period chips, cashier / branch selectors) placed after
  /// the title.
  final List<Widget> leading;

  /// Buttons on the far side of the bar.
  final List<Widget> actions;

  /// Usually a [DesktopSearchField].
  final Widget? search;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Row(
        children: <Widget>[
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          if (subtitle != null) ...<Widget>[
            const SizedBox(width: AppSpacing.s8),
            Flexible(
              child: Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
          const SizedBox(width: AppSpacing.s12),
          // الفلاتر بتتحرك أفقيًا لو الشاشة ضيقة، بدل ما الشريط يفيض.
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: leading),
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          if (search != null) ...<Widget>[
            search!,
            const SizedBox(width: AppSpacing.s8),
          ],
          ...actions,
        ],
      ),
    );
  }
}

/// A compact labelled button for a desktop bar: 30px tall, icon + word.
class DesktopBarButton extends StatelessWidget {
  const DesktopBarButton({
    super.key,
    required this.icon,
    required this.label,
    this.onPressed,
    this.shortcut,
    this.tooltip,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// The keyboard key that does the same thing, shown after the label.
  final String? shortcut;
  final String? tooltip;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool enabled = onPressed != null;
    final Color fg = primary
        ? scheme.onPrimary
        : (enabled ? scheme.onSurface : scheme.onSurfaceVariant);

    final Widget content = Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: primary ? scheme.primary : scheme.surface,
        borderRadius: BorderRadius.circular(6),
        border: primary ? null : Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: AppSpacing.s6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (shortcut != null) ...<Widget>[
            const SizedBox(width: AppSpacing.s6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                shortcut!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return Tooltip(
      message: tooltip ?? label,
      waitDuration: const Duration(milliseconds: 600),
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onPressed,
          child: Opacity(opacity: enabled ? 1 : 0.5, child: content),
        ),
      ),
    );
  }
}

/// The narrow search box used in a desktop bar.
class DesktopSearchField extends StatelessWidget {
  const DesktopSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.focusNode,
    this.width = 220,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final FocusNode? focusNode;
  final double width;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return SizedBox(
      width: width,
      height: 30,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: theme.textTheme.bodySmall,
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: theme.textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
          prefixIcon: Icon(
            Icons.search,
            size: 15,
            color: scheme.onSurfaceVariant,
          ),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 30, minHeight: 30),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close, size: 14),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                  onPressed: () {
                    controller.clear();
                    onChanged?.call('');
                  },
                ),
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: scheme.outlineVariant),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: scheme.outlineVariant),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: scheme.primary),
          ),
        ),
      ),
    );
  }
}

/// A row of preset choices (today / yesterday / week / month ...) drawn as one
/// segmented control.
class DesktopSegmented<T> extends StatelessWidget {
  const DesktopSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<(T value, String label)> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      height: 30,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final (T value, String label) option in options)
            InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: () => onSelected(option.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: option.$1 == selected
                      ? scheme.surface
                      : AppColors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: option.$1 == selected
                      ? <BoxShadow>[
                          BoxShadow(
                            color: scheme.shadow.withValues(alpha: 0.10),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  option.$2,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: option.$1 == selected
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                    fontWeight: option.$1 == selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A small read-only label used beside the title (branch, cashier, period).
class DesktopTag extends StatelessWidget {
  const DesktopTag({super.key, required this.label, this.icon, this.onTap});

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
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
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (onTap != null) ...<Widget>[
                const SizedBox(width: AppSpacing.s3),
                Icon(
                  Icons.expand_more,
                  size: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The keyboard legend along the bottom of a desktop screen.
class DesktopShortcutBar extends StatelessWidget {
  const DesktopShortcutBar({super.key, required this.hints, this.trailing});

  /// (key, what it does)
  final List<(String key, String label)> hints;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Row(
        children: <Widget>[
          for (final (String key, String label) hint in hints) ...<Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Text(
                hint.$1,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: AppFontSize.f9_5,
                  height: 1.1,
                  color: scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s3),
            Text(
              hint.$2,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: AppFontSize.f10,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
          ],
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
