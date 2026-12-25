// lib/features/pos/presentation/widgets/pos_header.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/responsive/responsive_helper.dart';
import '../../../companies/domain/entities/branch.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../cash/presentation/widgets/shift_indicator.dart';
import 'pos_actions_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../app/theme/app_colors.dart';

/// POS header — compact AppBar with the current branch as a subtitle.
///
/// Layout:
/// * First line: L10n.current.pointOfSale.
/// * Second line: the active branch name.
/// * Trailing actions (visually on the left in RTL):
///   * on desktop/Windows, a labelled «الإجراءات» button that opens the
///     actions sheet — always in the header, not tucked behind a three-dot
///     menu; the phone header keeps its three-dot menu,
///   * a branch picker (only when the company has more than one branch).
class PosHeader extends ConsumerWidget implements PreferredSizeWidget {
  const PosHeader({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final CompanyContextState state = ref.watch(companyContextProvider);

    final String branchName = state.currentBranch?.name ?? L10n.current.noBranch;
    final bool canSwitch = state.branches.length > 1;

    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            L10n.current.pointOfSale,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            branchName,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      actions: <Widget>[
        // ---- مؤشر الوردية ----
        // الكاشير لازم يعرف قبل ما يبيع: في وردية ولا لأ، ومن امتى. الوردية
        // التلقائية بتفتح برصيد صفر من غير ما ياخد باله.
        const ShiftIndicatorChip(),
        // ---- Actions ----
        // The Windows build gets a named button; the phone keeps the menu
        // icon it has always had.
        if (context.isWindowsPlatform)
          Builder(
            builder: (BuildContext anchor) => TextButton.icon(
            onPressed: () => showPosActionsSheet(
              context: context,
              ref: ref,
              anchor: anchor,
            ),
            icon: const Icon(Icons.tune, size: 18),
            label: Text(L10n.current.actions),
            style: TextButton.styleFrom(
              foregroundColor: scheme.primary,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
              visualDensity: VisualDensity.compact,
            ),
          ),
          )
        else
          Builder(
            builder: (BuildContext anchor) => IconButton(
              tooltip: L10n.current.options,
              icon: const Icon(Icons.more_vert),
              onPressed: () => showPosActionsSheet(
                context: context,
                ref: ref,
                anchor: anchor,
              ),
            ),
          ),
        // ---- Branch picker ----
        if (canSwitch)
          IconButton(
            tooltip: L10n.current.changeBranch,
            icon: const Icon(Icons.store_outlined),
            onPressed: () => _openBranchPicker(context, ref),
          ),
        const SizedBox(width: AppSpacing.s4),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Branch picker
  // ---------------------------------------------------------------------------

  Future<void> _openBranchPicker(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final CompanyContextState state = ref.read(companyContextProvider);
    final List<Branch> branches = state.branches;
    final String? currentId = state.currentBranch?.id;

    if (branches.length < 2) {
      return;
    }

    final Branch? selected = await showModalBottomSheet<Branch>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s4, AppSpacing.s16, AppSpacing.s8),
                child: Text(
                  L10n.current.chooseTheBranch,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: branches.length,
                  itemBuilder: (BuildContext itemContext, int index) {
                    final Branch branch = branches[index];
                    final bool isCurrent = branch.id == currentId;
                    final String? code = branch.code;

                    return ListTile(
                      leading: const Icon(
                        Icons.store_mall_directory_outlined,
                      ),
                      title: Text(branch.name),
                      subtitle: code == null ? null : Text(code),
                      trailing: isCurrent
                          ? const Icon(Icons.check_circle_outline)
                          : null,
                      selected: isCurrent,
                      onTap: () => Navigator.of(sheetContext).pop(branch),
                    );
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
            ],
          ),
        );
      },
    );

    if (selected == null || selected.id == currentId) {
      return;
    }

    await ref.read(companyContextProvider.notifier).selectBranch(selected);
  }
}
