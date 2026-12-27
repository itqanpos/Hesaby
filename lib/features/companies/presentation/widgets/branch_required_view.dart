// lib/features/companies/presentation/widgets/branch_required_view.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import 'branch_picker.dart';

/// The state of an operational screen that cannot show anything until a branch
/// is chosen (inventory, purchases, sales, stock movements, stock counts).
///
/// A company with a single branch never sees this: the context selects that
/// branch automatically. A company with more than one branch and no saved
/// choice gets this view instead of a dead end — the button opens the branch
/// picker and the choice is persisted, so the screen fills in immediately and
/// stays on that branch across navigation and reloads.
class BranchRequiredView extends ConsumerWidget {
  const BranchRequiredView({
    super.key,
    required this.message,
    this.title = 'لم يتم اختيار فرع',
    this.desktop = false,
  });

  /// Why a branch is needed, in the screen's own words.
  final String message;

  final String title;

  /// Desktop screens use the compact desk kit empty state.
  final bool desktop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (desktop) {
      return DeskErrorState(
        icon: Icons.store_mall_directory_outlined,
        title: title,
        message: message,
        action: DeskIconAction(
          icon: Icons.swap_horiz,
          tooltip: 'اختيار الفرع',
          label: 'اختيار الفرع',
          onPressed: () => showBranchPicker(context, ref),
        ),
      );
    }

    return AppEmptyView(
      icon: Icons.store_mall_directory_outlined,
      title: title,
      message: message,
      action: AppButton(
        label: 'اختيار الفرع',
        icon: Icons.swap_horiz,
        variant: AppButtonVariant.secondary,
        onPressed: () => showBranchPicker(context, ref),
      ),
    );
  }
}
