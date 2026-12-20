// lib/shared/widgets/row_actions.dart

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../layouts/page_action.dart';

/// زرار إجراءات الصف: ⋮ واحد بيفتح قايمة فيها كل إجراءات الصف.
///
/// كان كل صف في قايمة الفواتير شايل زرارين (طباعة + مشاركة) جنب بعض، فالصف
/// كان زحمة. هنا الإجراءات بتتحول لقايمة واحدة، والزرار بيفضل أيقونة صغيرة.
class RowActionsButton extends StatelessWidget {
  const RowActionsButton({
    super.key,
    required this.actions,
    this.tooltip = 'إجراءات',
    this.size = 30,
    this.iconSize = 16,
  });

  final List<PageAction> actions;
  final String tooltip;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      width: size,
      height: size,
      child: Material(
        color: AppColors.softBtn,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: () => _showMenu(context),
          borderRadius: BorderRadius.circular(9),
          child: Tooltip(
            message: tooltip,
            child: Center(
              child: Icon(
                Icons.more_horiz,
                size: iconSize,
                color: AppColors.navy,
              ),
            ),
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
        borderRadius: BorderRadius.circular(AppColors.radiusSummary),
      ),
      // القايمة بتفتح من حافة الزرار، و`showMenu` بيلزقها جوه الشاشة لو
      // الصف آخر واحد تحت فمش بتطلع برّه.
      position: RelativeRect.fromLTRB(
        topLeft.dx - PageActionsMenu.menuWidth + box.size.width,
        topLeft.dy + box.size.height + 4,
        topLeft.dx,
        0,
      ),
      items: <PopupMenuEntry<int>>[
        for (int i = 0; i < actions.length; i++) ...<PopupMenuEntry<int>>[
          // الإجراء الخطير (إلغاء/حذف) بيتفصل بخط وبلونه الأحمر، زي قايمة
          // إجراءات الصفحة.
          if (actions[i].isDestructive &&
              !actions.take(i).any((PageAction a) => a.isDestructive))
            const PopupMenuDivider(height: 8),
          PopupMenuItem<int>(
            value: i,
            enabled: actions[i].isEnabled,
            height: PageActionsMenu.menuRowHeight,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: <Widget>[
                Container(
                  width: PageActionsMenu.menuIconBox,
                  height: PageActionsMenu.menuIconBox,
                  decoration: BoxDecoration(
                    color: PageActionsMenu.menuIconBoxBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    actions[i].icon,
                    size: 15,
                    color: actions[i].isDestructive
                        ? AppColors.dangerStrong
                        : AppColors.navy,
                  ),
                ),
                const SizedBox(width: AppSpacing.s10),
                Text(
                  actions[i].label,
                  style: TextStyle(
                    fontSize: AppColors.typeMenuRow,
                    fontWeight: FontWeight.w700,
                    color: actions[i].isDestructive
                        ? AppColors.dangerStrong
                        : AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
    if (index != null) actions[index].onSelected();
  }
}
