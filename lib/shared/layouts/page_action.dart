// lib/shared/layouts/page_action.dart

import 'package:flutter/material.dart';

/// إجراء واحد في هيدر الصفحة.
///
/// الشاشة بتوصّف إجراءاتها كداتا، والشريط الموحّد [AppTopBar] هو اللي يقرر
/// يعرضها إزاي (زرار مباشر لو واحد، وقايمة «إجراءات» لو أكتر). قبل كده كل
/// شاشة كانت بتحط أيقوناتها في `actions` بنفسها، فالأزرار كانت بتزحم العنوان
/// على 360 وكل شاشة كانت بتعملها بطريقة.
@immutable
class PageAction {
  const PageAction({
    required this.icon,
    required this.label,
    required this.onSelected,
    this.isDestructive = false,
    this.isEnabled = true,
    this.tooltip,
  });

  /// أيقونة الإجراء في القايمة (وفي الزرار المباشر لو الإجراء واحد).
  final IconData icon;

  /// نص الإجراء — هو اللي بيظهر في القايمة، وهو نفسه الـtooltip.
  final String label;

  final VoidCallback onSelected;

  /// إجراء خطير (حذف/إلغاء): بلون مختلف وفاصل قبله في القايمة.
  final bool isDestructive;

  final bool isEnabled;

  /// بديل لنص الـtooltip لو الشاشة عايزة توضيح أطول.
  final String? tooltip;

  String get _tooltip => tooltip ?? label;
}

/// زرار «إجراءات» الموحّد.
///
/// * إجراء واحد → زرار أيقونة مباشر (قايمة بعنصر واحد بتضيف ضغطة بلا فايدة).
/// * إجراءين أو أكتر → قايمة منسدلة، بتقفل بالضغط بره، وفيها فاصل قبل أول
///   إجراء خطير.
///
/// **الألوان والمقاسات placeholders** لحد ما يوصل ملف المواصفات: الأيقونة
/// 20، نص العنصر 14، والحشو 8/12. مفيش أي hex جديد هنا — كله من الثيم.
class PageActionsMenu extends StatelessWidget {
  const PageActionsMenu({super.key, required this.actions});

  final List<PageAction> actions;

  // ---- placeholders لحد ما يوصل الـspec ----
  static const double iconSize = 20;
  static const double itemIconSize = 18;
  static const double itemTextSize = 14;
  static const EdgeInsets itemPadding =
      EdgeInsets.symmetric(horizontal: 12, vertical: 8);

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    final ColorScheme scheme = Theme.of(context).colorScheme;

    if (actions.length == 1) {
      final PageAction only = actions.first;
      return IconButton(
        icon: Icon(only.icon, size: iconSize),
        tooltip: only._tooltip,
        color: only.isDestructive ? scheme.error : scheme.onSurfaceVariant,
        onPressed: only.isEnabled ? only.onSelected : null,
      );
    }

    final int firstDestructive =
        actions.indexWhere((PageAction a) => a.isDestructive);
    return PopupMenuButton<int>(
      tooltip: 'إجراءات',
      icon: Icon(Icons.more_horiz, size: iconSize),
      iconColor: scheme.onSurfaceVariant,
      position: PopupMenuPosition.under,
      onSelected: (int index) {
        final PageAction action = actions[index];
        if (action.isEnabled) action.onSelected();
      },
      itemBuilder: (BuildContext context) => <PopupMenuEntry<int>>[
        for (int i = 0; i < actions.length; i++) ...<PopupMenuEntry<int>>[
          if (i == firstDestructive) const PopupMenuDivider(),
          PopupMenuItem<int>(
            value: i,
            enabled: actions[i].isEnabled,
            padding: itemPadding,
            child: Row(
              children: <Widget>[
                Icon(
                  actions[i].icon,
                  size: itemIconSize,
                  color: actions[i].isDestructive
                      ? scheme.error
                      : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Text(
                  actions[i].label,
                  style: TextStyle(
                    fontSize: itemTextSize,
                    color: actions[i].isDestructive
                        ? scheme.error
                        : (actions[i].isEnabled
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
