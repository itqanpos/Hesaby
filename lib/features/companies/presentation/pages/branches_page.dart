// lib/features/companies/presentation/pages/branches_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../../../shared/widgets/role_gate.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';
import '../../../warehouse_transfer/presentation/providers/warehouse_transfer_providers.dart';
import '../../../warehouses/presentation/dialogs/add_warehouse_dialog.dart';
import '../../../warehouses/presentation/providers/warehouse_providers.dart';
import '../../domain/entities/branch.dart';
import '../../domain/entities/company_member.dart';
import '../../domain/repositories/company_repository.dart';
import '../providers/company_context_provider.dart';
import '../providers/company_context_state.dart';
import '../providers/members_providers.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/row_actions.dart';
import '../../../../shared/utils/server_error_message.dart';
import '../../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/navigation/app_back.dart';

/// Branches management page.
///
/// Shows every branch of the currently selected company — active and
/// inactive — so deactivated branches remain reachable and can be
/// reactivated. Creating, editing and toggling is restricted server-side by
/// RLS to `owner` and `admin` roles; other roles receive a translated
/// "unauthorized" message.
class BranchesPage extends ConsumerWidget {
  const BranchesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanyContextState contextState =
        ref.watch(companyContextProvider);
    final AsyncValue<List<Branch>> branchesAsync =
        ref.watch(companyAllBranchesProvider);

    // المخازن بنقراها مرة واحدة للصفحة كلها: بتظهر تحت كل فرع، وبتغذّي
    // ديالوج الإضافة بقايمة الموجود عشان نمنع تكرار الاسم قبل ما ننادي السيرفر.
    final String? companyId = contextState.currentCompany?.id;
    final AsyncValue<List<WarehouseOption>> warehousesAsync = companyId == null
        ? const AsyncValue<List<WarehouseOption>>.data(<WarehouseOption>[])
        : ref.watch(companyWarehousesProvider(companyId));
    final List<WarehouseOption> warehouses =
        warehousesAsync.valueOrNull ?? const <WarehouseOption>[];
    final bool canAddWarehouse = RoleGate.allows(
      ref.watch(currentMemberProvider).valueOrNull,
      const <String>[MemberRole.owner, MemberRole.admin],
    );

    if (contextState.currentCompany == null) {
      return AppShell(
        appBar: AppBar(
        leading: AppBackButton(
          parent: AppRouter.settingsPath,
        ),
        title: const Text('الفروع')),
        body: contextState.isLoadingCompanies
            ? const AppLoader()
            : const AppEmptyView(
                icon: Icons.business_outlined,
                title: 'لا توجد شركة محددة',
                message: 'اختر شركة من الصفحة الرئيسية ثم عد إلى هنا.',
              ),
      );
    }

    final bool desk = isDeskLayout(context);
    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      applyHorizontalPadding: !desk,
      appBar: desk ? null : AppBar(
        leading: AppBackButton(
          parent: AppRouter.settingsPath,
        ),
        title: const Text('الفروع')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // على الديسكتوب مفيش AppBar، فالسهم بيلزمه مكان في أعلى الصفحة —
          // نفس اللي في تفاصيل المندوب. مفيش أي تغيير تاني في التخطيط.
          if (desk)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: AppSpacing.s8,
                top: AppSpacing.s4,
              ),
              child: Row(
                children: <Widget>[
                  IconButton(
                    onPressed: () =>
                        appBack(context, parent: AppRouter.settingsPath),
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    tooltip: 'رجوع',
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
          Expanded(
            child: PullToRefresh(
        onRefresh: () async {
          ref.invalidate(companyAllBranchesProvider);
          await ref.read(companyAllBranchesProvider.future);
        },
        child: branchesAsync.when(
        loading: () => const AppLoader(),
        error: (Object error, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل الفروع',
          message: _errorMessage(error),
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.invalidate(companyAllBranchesProvider),
        ),
        data: (List<Branch> branches) {
          if (branches.isEmpty) {
            return AppEmptyView(
              icon: Icons.store_mall_directory_outlined,
              title: 'لا توجد فروع بعد',
              message:
                  'ابدأ بإضافة أول فرع للشركة ليتمكن المستخدمون من العمل عليه.',
              action: AppButton(
                label: 'إضافة فرع',
                icon: Icons.add,
                onPressed: () =>
                    context.pushNamed(AppRouter.branchNewName),
              ),
            );
          }

          // الويندوز: شريط فيه العنوان و«إضافة فرع»، وكروت الفروع في شبكة
          // عمودين بدل قايمة.
          if (desk) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      'الفروع',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: () =>
                          context.pushNamed(AppRouter.branchNewName),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('إضافة فرع'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s10),
                LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints c) {
                    final int columns = c.maxWidth >= 900 ? 2 : 1;
                    const double gap = 10;
                    final double width =
                        (c.maxWidth - gap * (columns - 1)) / columns;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: <Widget>[
                        for (final Branch branch in branches)
                          SizedBox(
                            width: width,
                            child: BranchCard(
                              branch: branch,
                              warehouses: AddWarehouseDialog.inBranch(
                                warehouses,
                                branch.id,
                              ),
                              canAddWarehouse: canAddWarehouse,
                              onAddWarehouse: companyId == null
                                  ? null
                                  : () => _addWarehouse(
                                        context,
                                        ref,
                                        companyId,
                                        branch,
                                        AddWarehouseDialog.inBranch(
                                          warehouses,
                                          branch.id,
                                        ),
                                      ),
                              onEdit: () => context.pushNamed(
                                AppRouter.branchEditName,
                                pathParameters: <String, String>{
                                  'id': branch.id,
                                },
                              ),
                              onToggleActive: () => _toggleActive(
                                context,
                                ref,
                                branches,
                                branch,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // صف الفلتر: الإجراء الأساسي فوق القايمة، مفيش زرار في الهيدر.
              Row(
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: () =>
                        context.pushNamed(AppRouter.branchNewName),
                    icon: const Icon(Icons.add, size: AppSpacing.s18),
                    label: const Text('إضافة فرع'),
                  ),
                ],
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.only(
                    top: AppSpacing.s8,
                    bottom: AppSpacing.s20,
                  ),
                  itemCount: branches.length,
                  separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.s8),
                  itemBuilder: (BuildContext itemContext, int index) {
                    final Branch branch = branches[index];
                    final List<WarehouseOption> branchWarehouses =
                        AddWarehouseDialog.inBranch(warehouses, branch.id);
                    return BranchCard(
                      branch: branch,
                      warehouses: branchWarehouses,
                      canAddWarehouse: canAddWarehouse,
                      onAddWarehouse: companyId == null
                          ? null
                          : () => _addWarehouse(
                                context,
                                ref,
                                companyId,
                                branch,
                                branchWarehouses,
                              ),
                      onEdit: () => context.pushNamed(
                        AppRouter.branchEditName,
                        pathParameters: <String, String>{'id': branch.id},
                      ),
                      onToggleActive: () => _toggleActive(
                        context,
                        ref,
                        branches,
                        branch,
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Add a main warehouse under a branch
  // ---------------------------------------------------------------------------

  Future<void> _addWarehouse(
    BuildContext context,
    WidgetRef ref,
    String companyId,
    Branch branch,
    List<WarehouseOption> existing,
  ) async {
    final WarehouseOption? created = await AddWarehouseDialog.show(
      context,
      companyId: companyId,
      branch: branch,
      existing: existing,
    );
    if (created == null) {
      return;
    }

    ref.invalidate(companyWarehousesProvider(companyId));
    // شاشة التحويل بتقرا المخازن من بروفايدر تاني، فبنصفّيه كمان عشان المخزن
    // الجديد يبان في القايمة على طول.
    ref.invalidate(mainWarehousesProvider(companyId));

    if (!context.mounted) {
      return;
    }
    _showSnack(context, 'تمت إضافة المخزن "${created.name}".');
  }

  // ---------------------------------------------------------------------------
  // Toggle active
  // ---------------------------------------------------------------------------

  Future<void> _toggleActive(
    BuildContext context,
    WidgetRef ref,
    List<Branch> allBranches,
    Branch branch,
  ) async {
    final bool targetActive = !branch.isActive;

    // Guard: never allow deactivating the last active branch. The DB has no
    // equivalent constraint, so the rule lives here.
    if (!targetActive) {
      final int activeCount =
          allBranches.where((Branch b) => b.isActive).length;
      if (activeCount <= 1) {
        _showSnack(
          context,
          'لا يمكن تعطيل آخر فرع نشط. أضف فرعًا آخر أو فعّل فرعًا قبل ذلك.',
        );
        return;
      }

      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: const Text('تعطيل الفرع'),
          content: Text(
            'سيتم تعطيل "${branch.name}". '
            'لن يظهر في شاشات البيع والتقارير بعد ذلك.',
          ),
          actions: <Widget>[
            AppButton(
              label: 'إلغاء',
              variant: AppButtonVariant.text,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            AppButton(
              label: 'تعطيل',
              variant: AppButtonVariant.danger,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        ),
      );

      if (confirmed != true) {
        return;
      }
    }

    try {
      await ref
          .read(companyContextProvider.notifier)
          .setBranchActive(
            branchId: branch.id,
            isActive: targetActive,
          );
      if (!context.mounted) {
        return;
      }
      _showSnack(
        context,
        targetActive ? 'تم تفعيل الفرع.' : 'تم تعطيل الفرع.',
      );
    } on CompanyException catch (error) {
      if (!context.mounted) {
        return;
      }
      _showSnack(context, _failureMessage(error.type));
    } on Object {
      if (!context.mounted) {
        return;
      }
      _showSnack(context, 'تعذّر تحديث حالة الفرع. حاول مرة أخرى.');
    }
  }

  static void _showSnack(BuildContext context, String message) {
    showAppMessage(context, message);
  }
}

// ============================================================================
// Branch card
// ============================================================================

/// كارت الفرع: اسمه وتفاصيله، عدد المخازن الرئيسية اللي فيه، وزر إضافة مخزن.
class BranchCard extends StatelessWidget {
  const BranchCard({
    super.key,
    required this.branch,
    required this.warehouses,
    required this.canAddWarehouse,
    required this.onAddWarehouse,
    required this.onEdit,
    required this.onToggleActive,
  });

  final Branch branch;
  final List<WarehouseOption> warehouses;
  final bool canAddWarehouse;
  final VoidCallback? onAddWarehouse;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isActive = branch.isActive;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: (isActive ? scheme.primary : scheme.onSurfaceVariant)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.store_mall_directory_outlined,
                  size: 20,
                  color: isActive
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            branch.name,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isActive
                                  ? scheme.onSurface
                                  : scheme.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!isActive)
                          _InactiveBadge(scheme: scheme),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      _subtitle(branch),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.s4),
                    Text(
                      warehouses.isEmpty
                          ? 'مفيش مخزن رئيسي'
                          : 'المخازن الرئيسية: ${warehouses.length}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: warehouses.isEmpty
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s4),
              RowActionsButton(
                actions: <PageAction>[
                  PageAction(
                    icon: Icons.edit_outlined,
                    label: 'تعديل',
                    onSelected: onEdit,
                  ),
                  if (canAddWarehouse && onAddWarehouse != null)
                    PageAction(
                      icon: Icons.add_business_outlined,
                      label: 'إضافة مخزن',
                      onSelected: onAddWarehouse!,
                    ),
                  PageAction(
                    icon: isActive
                        ? Icons.block_outlined
                        : Icons.check_circle_outline,
                    label: isActive ? 'تعطيل الفرع' : 'تفعيل الفرع',
                    isDestructive: isActive,
                    onSelected: onToggleActive,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _subtitle(Branch branch) {
    final List<String> parts = <String>[];
    if (branch.code != null) {
      parts.add(branch.code!);
    }
    if (branch.phone != null) {
      parts.add(branch.phone!);
    }
    if (branch.address != null) {
      parts.add(branch.address!);
    }
    if (parts.isEmpty) {
      return 'لا توجد تفاصيل إضافية';
    }
    return parts.join(' • ');
  }
}


class _InactiveBadge extends StatelessWidget {
  const _InactiveBadge({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          'معطّل',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
        ),
      ),
    );
  }
}

// ============================================================================
// Localization
// ============================================================================

String _errorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is CompanyException) {
    return _failureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String _failureMessage(CompanyFailureType type) {
  switch (type) {
    case CompanyFailureType.network:
      return 'تعذّر الاتصال بالخادم. تحقق من اتصالك بالإنترنت.';
    case CompanyFailureType.unauthorized:
      return 'ليس لديك صلاحية لإدارة الفروع. '
          'تواصل مع المالك أو المدير.';
    case CompanyFailureType.noCompanies:
      return 'لم يتم العثور على شركات مرتبطة بحسابك.';
    case CompanyFailureType.companyNotAccessible:
      return 'لا يمكن الوصول إلى فروع هذه الشركة.';
    case CompanyFailureType.noBranches:
      return 'لا توجد فروع متاحة.';
    case CompanyFailureType.invalidResponse:
      return 'تعذّر قراءة بيانات الفروع. يرجى المحاولة لاحقًا.';
    case CompanyFailureType.unknown:
      return 'تعذّر إتمام العملية. حاول مرة أخرى.';
  }
}
