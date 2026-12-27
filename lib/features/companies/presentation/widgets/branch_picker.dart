// lib/features/companies/presentation/widgets/branch_picker.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../domain/entities/branch.dart';
import '../providers/company_context_provider.dart';
import '../providers/company_context_state.dart';

/// Opens the branch picker sheet and applies the choice to the **app-wide**
/// branch context (the one every operational screen reads).
///
/// Returns the branch the user picked, or `null` when the sheet was dismissed
/// or nothing was picked.
///
/// This is the one entry point for choosing a branch: the home card
/// (`BranchSelector`), the dashboard chip and the "no branch selected" screens
/// all go through it, so a choice made anywhere is the same choice everywhere
/// and is persisted by [CompanyContextNotifier.selectBranch].
Future<Branch?> showBranchPicker(BuildContext context, WidgetRef ref) async {
  final CompanyContextNotifier notifier = ref.read(
    companyContextProvider.notifier,
  );
  final CompanyContextState state = ref.read(companyContextProvider);
  final List<Branch> branches = state.branches;
  final String? currentId = state.currentBranch?.id;

  if (branches.isEmpty) {
    return null;
  }

  final Branch? selected = await showModalBottomSheet<Branch>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) {
      final DeviceType deviceType = sheetContext.deviceType;
      final double horizontalPadding = ResponsiveHelper.horizontalPadding(
        deviceType,
      );

      return SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            8,
            horizontalPadding,
            16 + MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'اختر الفرع',
                style: Theme.of(sheetContext).textTheme.titleLarge,
                textAlign: TextAlign.start,
              ),
              const SizedBox(height: AppSpacing.s12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: branches.length,
                  // `__` is used rather than a repeated `_`, because
                  // wildcard parameters (multiple `_`) require Dart 3.7+,
                  // while this project targets Dart 3.5.
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: AppSpacing.s4),
                  itemBuilder: (BuildContext itemContext, int index) {
                    final Branch branch = branches[index];
                    final bool isCurrent = branch.id == currentId;
                    final String? code = branch.code;
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      leading: const CircleAvatar(
                        child: Icon(Icons.store_mall_directory_outlined),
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
            ],
          ),
        ),
      );
    },
  );

  if (selected != null && selected.id != currentId) {
    await notifier.selectBranch(selected);
  }

  return selected;
}
