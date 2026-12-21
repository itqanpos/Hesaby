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
  const PageActionsMenu({
    super.key,
    required this.actions,
    this.onDark = true,
  });

  final List<PageAction> actions;

  /// الهيدر اللي القايمة قاعده عليه كحلي (`true`، الشكل المعتمد) ولا فاتح
  /// (`false`، نسخة المقارنة)؟ بيغيّر لون الزرار والأيقونة بس.
  final bool onDark;

  // ---- من ملف المواصفات v2 (قسم ٤ «الهيدر») ----
  static const double buttonHeight = AppColors.sizeActionButton; // 40
  static const double buttonRadius = AppColors.radiusActionButton; // 14
  static const double iconSize = 16;
  static const double buttonTextSize = 12.5;
  static const double menuIconSize = 20;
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
          _PrimaryActionButton(action: primary, onDark: onDark),
          const SizedBox(width: AppSpacing.s6),
        ],
        if (menuActions.isNotEmpty)
          // إجراء واحد برضه جوه القائمة: مفيش زرار إجراء ظاهر في الهيدر
          // غير زر ⋮.
          _ActionsMenuButton(actions: menuActions, onDark: onDark),
      ],
    );
  }
}

/// الإجراء الأساسي: زرار نصّي فاتح على الهيدر الكحلي.
class _PrimaryActionButton extends StatelessWidget {
  const _PrimaryActionButton({required this.action, this.onDark = true});

  final PageAction action;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color foreground = onDark ? AppColors.onBrand : scheme.onSurface;

    return SizedBox(
      height: PageActionsMenu.buttonHeight,
      child: TextButton.icon(
        onPressed: action.isEnabled ? action.onSelected : null,
        icon: Icon(action.icon, size: PageActionsMenu.iconSize, color: foreground),
        label: Text(
          action.label,
          style: TextStyle(
            fontSize: PageActionsMenu.buttonTextSize,
            fontWeight: FontWeight.w800,
            color: foreground,
          ),
        ),
        style: TextButton.styleFrom(
          backgroundColor: onDark
              ? AppColors.onBrand.withValues(alpha: 0.13)
              : scheme.primary.withValues(alpha: 0.08),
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

/// يفتح قائمة الإجراءات (نفس المنيو المستخدمة في الهيدر) مربوطة بأي زرار.
///
/// مستخرجة عشان أي شاشة تحتاج نفس المنيو بنفس المقاسات والستايل (زي شاشة
/// «خيارات» نقطة البيع) تستخدمها بدل ما تعمل نسخة تانية.
Future<int?> showPageActionsMenu({
  required BuildContext context,
  required List<PageAction> actions,
  required BuildContext anchorContext,
}) async {
    final RenderBox box = anchorContext.findRenderObject()! as RenderBox;
    final Offset topLeft = box.localToGlobal(Offset.zero);
    final int? index = await showMenu<int>(
      context: context,
      color: AppColors.surface,
      elevation: 12,
      shadowColor: AppColors.shadowOverlay,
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
                const SizedBox(width: AppSpacing.s10),
                // Flexible + ellipsis: بند طويل ما يفيضش على عرض القائمة.
                Flexible(
                  child: Text(
                    actions[i].label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: PageActionsMenu.menuTextSize,
                      fontWeight: FontWeight.w700,
                      color: actions[i].isDestructive
                          ? AppColors.dangerStrong
                          : AppColors.ink,
                    ),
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
    return index;
  }

class _ActionsMenuButton extends StatelessWidget {
  const _ActionsMenuButton({required this.actions, this.onDark = true});

  final List<PageAction> actions;
  final bool onDark;

  /// زرار أيقونة بس (⋮) من غير كلمة «إجراءات» — قرار محمد.
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color foreground = onDark ? AppColors.onBrand : scheme.onSurface;

    return Tooltip(
      message: 'إجراءات',
      child: SizedBox(
        width: PageActionsMenu.buttonHeight,
        height: PageActionsMenu.buttonHeight,
        child: Material(
          color: onDark
              ? AppColors.onBrand.withValues(alpha: 0.13)
              : scheme.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(PageActionsMenu.buttonRadius),
          child: InkWell(
            onTap: () => showPageActionsMenu(
              context: context,
              actions: actions,
              anchorContext: context,
            ),
            borderRadius: BorderRadius.circular(PageActionsMenu.buttonRadius),
            child: Center(
              child: Icon(
                Icons.more_horiz,
                size: PageActionsMenu.menuIconSize,
                color: foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }


}
