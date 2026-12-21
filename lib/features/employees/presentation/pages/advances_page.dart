// lib/features/employees/presentation/pages/advances_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../domain/entities/employee_advance.dart';
import '../../domain/entities/payroll_totals.dart';
import '../../domain/repositories/employee_advance_repository.dart';
import '../providers/payroll_providers.dart';
import '../widgets/advance_form_sheet.dart';

/// Advances management page.
class AdvancesPage extends ConsumerWidget {
  const AdvancesPage({super.key, this.embedded = false});

  /// متضمّنة جوّه تابات «الفريق»: الهيدر وزر الإجراء بيتعملوا في صفحة
  /// الفريق، فالصفحة هنا مابترسمش شل ولا FAB تاني (كانوا بيظهروا مرتين).
  final bool embedded;

  Future<void> _openForm(BuildContext context) async {
    final bool? saved = await showAdvanceFormSheet(context: context);
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تم تسجيل السلفة.')),
        );
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    EmployeeAdvance advance,
  ) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('حذف السلفة'),
        content: Text(
          'هل تريد حذف سلفة ${advance.employeeName ?? 'الموظف'} '
          'بمبلغ ${AppFormatters.money(advance.amount)}؟\n'
          'ستُحذف الحركة المرتبطة في الخزنة أيضًا.',
        ),
        actions: <Widget>[
          AppButton(
            label: 'إلغاء',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          AppButton(
            label: 'حذف',
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    try {
      await ref.read(advancesProvider.notifier).delete(advance.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف السلفة.')),
      );
    } on AdvanceException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_failureMessage(e.type))),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<EmployeeAdvance>> async =
        ref.watch(advancesProvider);
    final bool onlyOpen = ref.watch(onlyOpenAdvancesProvider);

    final bool desk = !embedded && isDeskLayout(context);
    return AppShell(
      hideAppBar: desk || embedded,
      // جوه تاب في شاشة الموظفين: الهوست عنده الـshell بتاعه، فلو الصفحة
      // رسمت تنقّل كمان بيطلع rail مرتين جنب بعض (700-1000px).
      includeNavigation: !embedded,
      constrainContentWidth: !desk,
      applyHorizontalPadding: !desk,
      appBar: desk || embedded
          ? null
          : AppBar(
        leading: BackButton(
          onPressed: () => context.goNamed(AppRouter.settingsName),
        ),

              title: const Text('سلف الموظفين'),
            ),
      body: PullToRefresh(
        onRefresh: () async {
          await ref.read(advancesProvider.notifier).refresh();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (!desk)
              // صف الفلتر: الفلتر على الشمال وزر «سلفة جديدة» على اليمين.
              // ده بديل الزرار العائم، وبديل بند ⋮ في وضع التابات (الهيدر
              // بيتخفي فيه).
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s8, AppSpacing.s14, AppSpacing.s0),
                child: Row(
                  children: <Widget>[
                    TextButton.icon(
                      onPressed: () =>
                          ref.read(onlyOpenAdvancesProvider.notifier).toggle(),
                      icon: Icon(
                        onlyOpen
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                      label: Text(onlyOpen ? 'غير المخصوم فقط' : 'كل السلف'),
                    ),
                    const Spacer(),
                  ],
                ),
              ),
            Expanded(
              child: async.when(
        loading: () => const AppLoader(),
        error: (Object e, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل السلف',
          message: e is AdvanceException
              ? _failureMessage(e.type)
              : 'حدث خطأ غير متوقع.',
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.read(advancesProvider.notifier).refresh(),
        ),
        data: (List<EmployeeAdvance> all) {
          // الويندوز: شريط فيه العنوان والفلتر وزرار «سلفة جديدة» (الـFAB
          // بيتخفي مع الـAppBar)، والكروت في شبكة عمودين.
          if (desk) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: Row(
                    children: <Widget>[
                      Text(
                        'سلف الموظفين',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: AppSpacing.s12),
                      TextButton.icon(
                        onPressed: () => ref
                            .read(onlyOpenAdvancesProvider.notifier)
                            .toggle(),
                        icon: Icon(
                          onlyOpen
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                        ),
                        label: Text(onlyOpen ? 'غير المخصوم فقط' : 'كل السلف'),
                      ),
                      const Spacer(),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: _AdvancesTotalsKpi(
                    onRetry: () => ref.invalidate(advancesTotalsProvider),
                  ),
                ),
                // الإجراء الأساسي في صف لوحده فوق القايمة مباشرة — مش جوّه
                // صف الفلتر، والحالة الفاضية مابتعيدش نفس الزرار.
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s0, AppSpacing.s14, AppSpacing.s8),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.icon(
                      onPressed: async.isLoading
                          ? null
                          : () => _openForm(context),
                      icon: const Icon(Icons.add, size: AppSpacing.s18),
                      label: const Text('سلفة جديدة'),
                    ),
                  ),
                ),
                Expanded(
                  child: all.isEmpty
                      ? AppEmptyView(
                          icon: Icons.payments_outlined,
                          title: 'لا توجد سلف',
                          message: onlyOpen
                              ? 'لا توجد سلف غير مخصومة.'
                              : 'ابدأ بتسجيل أول سلفة لموظفيك.',
                          // الزرار فوق القايمة في كل الحالات.
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                          children: <Widget>[
                            LayoutBuilder(
                              builder:
                                  (BuildContext context, BoxConstraints c) {
                                final int columns = c.maxWidth >= 900 ? 2 : 1;
                                const double gap = 10;
                                final double width =
                                    (c.maxWidth - gap * (columns - 1)) /
                                        columns;
                                return Wrap(
                                  spacing: gap,
                                  runSpacing: gap,
                                  children: <Widget>[
                                    for (final EmployeeAdvance a in all)
                                      SizedBox(
                                        width: width,
                                        child: _AdvanceCard(
                                          advance: a,
                                          onDelete: () =>
                                              _confirmDelete(context, ref, a),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 12),
                child: _AdvancesTotalsKpi(
                  onRetry: () => ref.invalidate(advancesTotalsProvider),
                ),
              ),
              // الإجراء الأساسي في صف لوحده فوق القايمة مباشرة — مش جوّه
              // صف الفلتر، والحالة الفاضية مابتعيدش نفس الزرار.
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s0, AppSpacing.s14, AppSpacing.s8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    onPressed: async.isLoading ? null : () => _openForm(context),
                    icon: const Icon(Icons.add, size: AppSpacing.s18),
                    label: const Text('سلفة جديدة'),
                  ),
                ),
              ),
              Expanded(
                child: all.isEmpty
                    ? AppEmptyView(
                        icon: Icons.payments_outlined,
                        title: 'لا توجد سلف',
                        message: onlyOpen
                            ? 'لا توجد سلف غير مخصومة.'
                            : 'ابدأ بتسجيل أول سلفة لموظفيك.',
                        // الزرار فوق القايمة — إجراء واحد بس من نوعه.
                      )
                    : ListView.separated(physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 90),
                        itemCount: all.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: AppSpacing.s8),
                        itemBuilder: (BuildContext _, int i) {
                          final EmployeeAdvance a = all[i];
                          return _AdvanceCard(
                            advance: a,
                            onDelete: () =>
                                _confirmDelete(context, ref, a),
                          );
                        },
                      ),
              ),
            ],
          );
        },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// KPI
// ============================================================================

/// الكارت العلوي بيقرأ إجماليات السيرفر.
///
/// القايمة تحت بتحمّل 200 سلفة بس، فمجموعها مش الإجمالي. لما الإجماليات ما
/// توصلش بنقولها صريح بدل ما نعرض مجموع القايمة وكأنه إجمالي.
class _AdvancesTotalsKpi extends ConsumerWidget {
  const _AdvancesTotalsKpi({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<AdvancesTotals> totals =
        ref.watch(advancesTotalsProvider);
    return totals.when(
      // ارتفاع محدود: AppLoader جواه ListView، والقايمة جوه Column مش
      // هتلاقي ارتفاع محدود فبتقع وقت التحميل.
      loading: () => const SizedBox(
        height: 110,
        child: AppLoader(),
      ),
      error: (Object _, StackTrace __) => _TotalsUnavailable(
        message: 'تعذّر تحميل إجماليات السلف.',
        onRetry: onRetry,
      ),
      data: (AdvancesTotals t) => _KpiRow(
        totalCount: t.advancesCount,
        openCount: t.openCount,
        openRemaining: t.openRemaining,
        totalPaid: t.totalPaid,
      ),
    );
  }
}

class _TotalsUnavailable extends StatelessWidget {
  const _TotalsUnavailable({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline, size: 18, color: theme.colorScheme.error),
          const SizedBox(width: AppSpacing.s8),
          Expanded(child: Text(message, style: theme.textTheme.bodySmall)),
          TextButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
        ],
      ),
    );
  }
}

class _KpiRow extends StatelessWidget {
  const _KpiRow({
    required this.totalCount,
    required this.openCount,
    required this.openRemaining,
    required this.totalPaid,
  });

  final int totalCount;
  final int openCount;
  final double openRemaining;
  final double totalPaid;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiCard(
                icon: Icons.receipt_long_outlined,
                label: 'إجمالي السلف',
                value: AppFormatters.integer(totalCount),
                color: AppColors.info,
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: _KpiCard(
                icon: Icons.pending_outlined,
                label: 'غير مخصومة',
                value: AppFormatters.integer(openCount),
                color: const Color(0xFFE65100),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiCard(
                icon: Icons.money_off_outlined,
                label: 'متبقٍ للخصم',
                value: AppFormatters.money(openRemaining),
                color: const Color(0xFFC62828),
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: _KpiCard(
                icon: Icons.summarize_outlined,
                label: 'إجمالي المصروف',
                value: AppFormatters.money(totalPaid),
                color: const Color(0xFF6A1B9A),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: <Widget>[
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    value,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Advance card
// ============================================================================

class _AdvanceCard extends StatelessWidget {
  const _AdvanceCard({
    required this.advance,
    required this.onDelete,
  });

  final EmployeeAdvance advance;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool fullyDeducted = advance.isFullyDeducted;

    final Color statusColor = switch (advance.status) {
      AdvanceStatus.open => const Color(0xFFE65100),
      AdvanceStatus.partiallyDeducted => const Color(0xFFF9A825),
      AdvanceStatus.deducted => const Color(0xFF2E7D32),
    };

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.payments_outlined,
                    size: 20,
                    color: statusColor,
                  ),
                ),
                const SizedBox(width: AppSpacing.s10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        advance.employeeName ?? 'موظف',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        AppFormatters.date(advance.advanceDate),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      AppFormatters.money(advance.amount),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: scheme.error,
                      ),
                    ),
                    if (!fullyDeducted) ...<Widget>[
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        'متبقٍ: '
                        '${AppFormatters.money(advance.remainingAmount)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
                IconButton(
                  tooltip: 'حذف',
                  icon: const Icon(Icons.delete_outline, size: 20),
                  onPressed: onDelete,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            Row(
              children: <Widget>[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    child: Text(
                      advance.status.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (advance.reason != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: Text(
                      advance.reason!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Localization
// ============================================================================

String _failureMessage(AdvanceFailureType type) => switch (type) {
      AdvanceFailureType.network =>
        'تعذّر الاتصال بالخادم. تحقق من اتصالك.',
      AdvanceFailureType.unauthorized =>
        'لا تملك صلاحية إدارة السلف.',
      AdvanceFailureType.notFound => 'السلفة غير موجودة.',
      AdvanceFailureType.invalidInput => 'تحقق من المبلغ والموظف.',
      AdvanceFailureType.invalidResponse =>
        'تعذّر قراءة البيانات من الخادم.',
      AdvanceFailureType.unknown => 'حدث خطأ غير متوقع. حاول مرة أخرى.',
    };
