// lib/shared/layouts/page_action.dart

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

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
    this.isPrimary = false,
    this.tooltip,
  });

  /// أيقونة الإجراء في القايمة (وفي الزرار المباشر لو الإجراء واحد).
  final IconData icon;

  /// نص الإجراء — هو اللي بيظهر في القايمة، وهو نفسه الـtooltip.
  final String label;

  final VoidCallback onSelected;

  /// إجراء خطير (حذف/إلغاء): بلون مختلف وفاصل قبله في القايمة.
  final bool isDestructive;

  /// الإجراء الأساسي الواحد للصفحة (زي «إضافة منتج»): بيفضل زرار ظاهر في
  /// الهيدر ومش بيتدفن في منيو «إجراءات».
  final bool isPrimary;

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

  // ---- من ملف المواصفات v2 (قسم ٤ «الهيدر») ----
  static const double buttonHeight = AppColors.sizeActionButton; // 40
  static const double buttonRadius = AppColors.radiusActionButton; // 14
  static const double iconSize = 16;
  static const double buttonTextSize = 12.5;
  static const double menuIconSize = 16;
  static const double menuRadius = 18;
  static const double menuWidth = AppColors.sizeActionMenuWidth; // 210
  static const double menuRowHeight = AppColors.sizeActionMenuRow; // 38
  static const double menuIconBox = 26;
  static const double menuTopGap = 6;
  static const double menuTextSize = AppColors.typeMenuRow; // 13
  static const Color menuIconBoxBg = Color(0xFFF4F6FE);

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();

    // الإجراء الأساسي بيفضل زرار ظاهر — المنيو للباقي بس.
    final List<PageAction> menuActions =
        actions.where((PageAction a) => !a.isPrimary).toList(growable: false);
    final List<PageAction> primaryActions =
        actions.where((PageAction a) => a.isPrimary).toList(growable: false);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final PageAction primary in primaryActions) ...<Widget>[
          _PrimaryActionButton(action: primary),
          const SizedBox(width: 6),
        ],
        if (menuActions.isNotEmpty)
          menuActions.length == 1
              ? _HeaderIconButton(action: menuActions.first)
              : _ActionsMenuButton(actions: menuActions),
      ],
    );
  }
}

/// الإجراء الأساسي: زرار نصّي فاتح على الهيدر الكحلي.
class _PrimaryActionButton extends StatelessWidget {
  const _PrimaryActionButton({required this.action});

  final PageAction action;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: PageActionsMenu.buttonHeight,
      child: TextButton.icon(
        onPressed: action.isEnabled ? action.onSelected : null,
        icon: Icon(action.icon, size: PageActionsMenu.iconSize, color: Colors.white),
        label: Text(
          action.label,
          style: const TextStyle(
            fontSize: PageActionsMenu.buttonTextSize,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        style: TextButton.styleFrom(
          backgroundColor: Colors.white.withValues(alpha: 0.13),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(PageActionsMenu.buttonRadius),
          ),
        ),
      ),
    );
  }
}

/// زرار أيقونة واحد لما الصفحة عندها إجراء واحد بس غير أساسي.
class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({required this.action});

  final PageAction action;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: PageActionsMenu.buttonHeight,
      width: PageActionsMenu.buttonHeight,
      child: IconButton(
        icon: Icon(action.icon, size: PageActionsMenu.iconSize),
        tooltip: action._tooltip,
        color: Colors.white,
        style: IconButton.styleFrom(
          backgroundColor: Colors.white.withValues(alpha: 0.13),
          shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(PageActionsMenu.buttonRadius),
          ),
        ),
        onPressed: action.isEnabled ? action.onSelected : null,
      ),
    );
  }
}

/// زرار «إجراءات» — ⋮ + نص، بيفتح كارت المنيو العايم.
class _ActionsMenuButton extends StatelessWidget {
  const _ActionsMenuButton({required this.actions});

  final List<PageAction> actions;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: PageActionsMenu.buttonHeight,
      child: TextButton.icon(
        onPressed: () => _showMenu(context),
        icon: const Icon(Icons.more_horiz, size: PageActionsMenu.menuIconSize, color: Colors.white),
        label: const Text(
          'إجراءات',
          style: TextStyle(
            fontSize: PageActionsMenu.buttonTextSize,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        style: TextButton.styleFrom(
          backgroundColor: Colors.white.withValues(alpha: 0.13),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(PageActionsMenu.buttonRadius),
          ),
        ),
      ),
    );
  }

  Future<void> _showMenu(BuildContext context) async {
    final RenderBox box = context.findRenderObject()! as RenderBox;
    final Offset topLeft = box.localToGlobal(Offset.zero);
    final int? index = await showMenu<int>(
      context: context,
      color: AppColors.surface,
      elevation: 12,
      shadowColor: const Color(0x33172B66),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PageActionsMenu.menuRadius),
      ),
      position: RelativeRect.fromLTRB(
        topLeft.dx - PageActionsMenu.menuWidth + box.size.width,
        topLeft.dy + box.size.height + PageActionsMenu.menuTopGap,
        topLeft.dx,
        0,
      ),
      items: <PopupMenuEntry<int>>[
        for (int i = 0; i < actions.length; i++) ...<PopupMenuEntry<int>>[
          if (i == actions.indexWhere((PageAction a) => a.isDestructive) && i != 0)
            const PopupMenuDivider(height: 1),
          PopupMenuItem<int>(
            value: i,
            enabled: actions[i].isEnabled,
            height: PageActionsMenu.menuRowHeight,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: SizedBox(
              width: PageActionsMenu.menuWidth - 28,
              child: Row(
              children: <Widget>[
                Container(
                  width: PageActionsMenu.menuIconBox,
                  height: PageActionsMenu.menuIconBox,
                  decoration: BoxDecoration(
                    color: actions[i].isDestructive
                        ? AppColors.dangerBg
                        : PageActionsMenu.menuIconBoxBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    actions[i].icon,
                    size: PageActionsMenu.menuIconSize,
                    color: actions[i].isDestructive
                        ? AppColors.dangerStrong
                        : AppColors.navy,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  actions[i].label,
                  style: TextStyle(
                    fontSize: PageActionsMenu.menuTextSize,
                    fontWeight: FontWeight.w700,
                    color: actions[i].isDestructive
                        ? AppColors.dangerStrong
                        : AppColors.ink,
                  ),
                ),
              ],
            ),
            ),
          ),
        ],
      ],
    );
    if (index != null && actions[index].isEnabled) {
      actions[index].onSelected();
    }
  }
}
