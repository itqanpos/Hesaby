// lib/features/expenses/presentation/pages/expenses_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../domain/entities/expense.dart';
import '../../domain/repositories/expense_repository.dart';
import '../providers/expense_providers.dart';
import '../widgets/expense_form_sheet.dart';

/// Expenses list page.
///
/// Interaction model: tapping the card does nothing — edit / delete are
/// reached only from the per-card overflow menu.
class ExpensesPage extends ConsumerStatefulWidget {
  const ExpensesPage({super.key});

  @override
  ConsumerState<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends ConsumerState<ExpensesPage> {
  final TextEditingController _searchController = TextEditingController();
  String get _query => ref.watch(expenseSearchProvider);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Expense> _filter(List<Expense> all) {
    final String q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all.where((Expense e) {
      return e.description.toLowerCase().contains(q) ||
          (e.categoryName ?? '').toLowerCase().contains(q) ||
          (e.reference ?? '').toLowerCase().contains(q);
    }).toList(growable: false);
  }

  Future<void> _openForm({Expense? existing}) async {
    final bool? saved = await showExpenseFormSheet(
      context: context,
      existing: existing,
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(existing == null
                ? 'تم تسجيل المصروف'
                : 'تم تحديث المصروف'),
          ),
        );
    }
  }

  Future<void> _confirmDelete(Expense expense) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('حذف المصروف'),
        content: Text(
          'هل تريد حذف "${expense.description}"?\n'
          'لا يمكن التراجع عن هذا الإجراء.',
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
    if (ok != true || !mounted) return;

    try {
      await ref.read(expensesProvider.notifier).delete(expense.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف المصروف')),
      );
    } on ExpenseException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_failureMessage(e.type))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Expense>> async = ref.watch(expensesProvider);
    final ExpenseFilter filter = ref.watch(expenseFilterProvider);

    final bool desk = isDeskLayout(context);
    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      applyHorizontalPadding: !desk,
      appBar: desk
          ? null
          : AppBar(
        leading: BackButton(
          onPressed: () => context.goNamed(AppRouter.settingsName),
        ),

              title: const Text('المصروفات'),
            ),
      // الهيدر: رجوع + عنوان + ⋮ بس. «مسح الفلاتر» بقى بند جوه ⋮،
      // وزر «مصروف جديد» طلع فوق القايمة بدل الزرار العائم.
      pageActions: desk || filter.isEmpty
          ? const <PageAction>[]
          : <PageAction>[
              PageAction(
                icon: Icons.filter_alt_off_outlined,
                label: 'مسح الفلاتر',
                onSelected: () =>
                    ref.read(expenseFilterProvider.notifier).clear(),
              ),
            ],
      body: PullToRefresh(
        onRefresh: () async {
          await ref.read(expensesProvider.notifier).refresh();
        },
        child: async.when(
        loading: () => const AppLoader(),
        error: (Object e, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل المصروفات',
          message: e is ExpenseException
              ? _failureMessage(e.type)
              : 'حدث خطأ غير متوقع.',
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.read(expensesProvider.notifier).refresh(),
        ),
        data: (List<Expense> all) {
          final List<Expense> filtered = _filter(all);
          final ExpensesTotals totals =
              ref.watch(expensesTotalsProvider).valueOrNull ??
                  ExpensesTotals.empty;
          final bool searching = _query.trim().isNotEmpty;

          // الويندوز: شريط فيه العنوان والبحث وزر «مصروف جديد» (الـFAB كان
          // بيختفي مع الـAppBar)، والكروت في شبكة عمودين.
          if (desk) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: Row(
                    children: <Widget>[
                      Text(
                        'المصروفات',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: AppSpacing.s16),
                      SizedBox(
                        width: 320,
                        child: AppTextField(
                          controller: _searchController,
                          hint: 'ابحث بالوصف أو التصنيف',
                          prefixIcon: Icons.search,
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'مسح',
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    _searchController.clear();
                                    ref
                                        .read(expenseSearchProvider.notifier)
                                        .state = '';
                                  },
                                ),
                          onChanged: (String v) => ref
                              .read(expenseSearchProvider.notifier)
                              .state = v,
                        ),
                      ),
                      if (!filter.isEmpty)
                        IconButton(
                          tooltip: 'مسح الفلاتر',
                          icon: const Icon(Icons.filter_alt_off_outlined),
                          onPressed: () =>
                              ref.read(expenseFilterProvider.notifier).clear(),
                        ),
                      const Spacer(),
                      // زرار واحد دائمًا: القايمة الفاضية عندها زرارها في
                      // نص الحالة، فصف الفلتر بيسيب مكانه لها بدل ما يبقى
                      // نفس الزرار مرتين على الشاشة.
                      if (all.isNotEmpty)
                        FilledButton.icon(
                          onPressed: () => _openForm(),
                          icon: const Icon(Icons.receipt_long_outlined, size: 18),
                          label: const Text('مصروف جديد'),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: _KpiRow(
                    count: totals.count,
                    total: totals.total,
                    filtered: searching,
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? AppEmptyView(
                          icon: all.isEmpty
                              ? Icons.receipt_long_outlined
                              : Icons.search_off_outlined,
                          title: all.isEmpty ? 'لا مصروفات' : 'لا نتائج',
                          message: all.isEmpty
                              ? 'ابدأ بتسجيل أول مصروف للشركة.'
                              : 'لم يُطابق أي مصروف البحث.',
                          action: all.isEmpty
                              ? AppButton(
                                  label: 'مصروف جديد',
                                  icon: Icons.add,
                                  onPressed: () => _openForm(),
                                )
                              : null,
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
                                    for (final Expense e in filtered)
                                      SizedBox(
                                        width: width,
                                        child: _ExpenseCard(
                                          expense: e,
                                          onEdit: () => _openForm(existing: e),
                                          onDelete: () => _confirmDelete(e),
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
                child: _KpiRow(
                  count: totals.count,
                  total: totals.total,
                  filtered: searching,
                ),
              ),
              AppTextField(
                controller: _searchController,
                hint: 'ابحث بالوصف أو التصنيف',
                prefixIcon: Icons.search,
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'مسح',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchController.clear();
                          ref.read(expenseSearchProvider.notifier).state = '';
                        },
                      ),
                onChanged: (String v) =>
                    ref.read(expenseSearchProvider.notifier).state = v,
              ),
              const SizedBox(height: AppSpacing.s8),
              // صف الفلتر: الإجراء الأساسي فوق القايمة، مفيش زرار عائم.
              // والقايمة الفاضية بتشيله: الحالة الفاضية عندها زرارها.
              if (all.isNotEmpty)
                Row(
                  children: <Widget>[
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: () => _openForm(),
                      icon: const Icon(Icons.add, size: AppSpacing.s18),
                      label: const Text('مصروف جديد'),
                    ),
                  ],
                ),
              Expanded(
                child: filtered.isEmpty
                    ? AppEmptyView(
                        icon: all.isEmpty
                            ? Icons.receipt_long_outlined
                            : Icons.search_off_outlined,
                        title: all.isEmpty ? 'لا مصروفات' : 'لا نتائج',
                        message: all.isEmpty
                            ? 'ابدأ بتسجيل أول مصروف للشركة.'
                            : 'لم يُطابق أي مصروف البحث.',
                        action: all.isEmpty
                            ? AppButton(
                                label: 'مصروف جديد',
                                icon: Icons.add,
                                onPressed: () => _openForm(),
                              )
                            : null,
                      )
                    : ListView.separated(physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 20),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: AppSpacing.s8),
                        itemBuilder: (BuildContext _, int i) {
                          final Expense e = filtered[i];
                          return _ExpenseCard(
                            expense: e,
                            onEdit: () => _openForm(existing: e),
                            onDelete: () => _confirmDelete(e),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      ),
    );
  }
}

// ============================================================================
// KPI
// ============================================================================

class _KpiRow extends StatelessWidget {
  const _KpiRow({
    required this.count,
    required this.total,
    required this.filtered,
  });

  final int count;
  final double total;

  /// True when the search box is narrowing the list: the label has to say the
  /// figure describes those results, not every expense.
  final bool filtered;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _KpiCard(
            icon: Icons.receipt_long_outlined,
            label: filtered ? 'عدد النتائج المفلترة' : 'عدد المصروفات',
            value: AppFormatters.integer(count),
            color: AppColors.info,
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _KpiCard(
            icon: Icons.trending_down_outlined,
            label: filtered ? 'إجمالي النتائج المفلترة' : 'الإجمالي',
            value: AppFormatters.money(total),
            color: const Color(0xFFC62828),
          ),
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
// Expense card
// ============================================================================

class _ExpenseCard extends StatelessWidget {
  const _ExpenseCard({
    required this.expense,
    required this.onEdit,
    required this.onDelete,
  });

  final Expense expense;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.error.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.trending_down_outlined,
                color: scheme.error,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    expense.description,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Row(
                    children: <Widget>[
                      if (expense.categoryName != null) ...<Widget>[
                        Icon(
                          Icons.category_outlined,
                          size: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.s4),
                        Flexible(
                          child: Text(
                            expense.categoryName!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s8),
                      ],
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: AppSpacing.s4),
                      Text(
                        AppFormatters.date(expense.expenseDate),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  '− ${AppFormatters.money(expense.amount)}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.error,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                PopupMenuButton<_ExpenseAction>(
                  tooltip: 'خيارات',
                  onSelected: (_ExpenseAction a) {
                    switch (a) {
                      case _ExpenseAction.edit:
                        onEdit();
                      case _ExpenseAction.delete:
                        onDelete();
                    }
                  },
                  itemBuilder: (BuildContext _) =>
                      <PopupMenuEntry<_ExpenseAction>>[
                    const PopupMenuItem<_ExpenseAction>(
                      value: _ExpenseAction.edit,
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('تعديل'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    const PopupMenuItem<_ExpenseAction>(
                      value: _ExpenseAction.delete,
                      child: ListTile(
                        leading: Icon(Icons.delete_outline),
                        title: Text('حذف'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _ExpenseAction { edit, delete }

// ============================================================================
// Localization
// ============================================================================

String _failureMessage(ExpenseFailureType type) => switch (type) {
      ExpenseFailureType.network =>
        'تعذّر الاتصال بالخادم. تحقق من اتصالك.',
      ExpenseFailureType.unauthorized =>
        'لا تملك صلاحية إدارة المصروفات.',
      ExpenseFailureType.notFound => 'المصروف غير موجود.',
      ExpenseFailureType.invalidInput => 'تحقق من البيانات المُدخلة.',
      ExpenseFailureType.shiftRequired =>
        'لا يمكن تسجيل مصروف كاش بدون وردية مفتوحة. افتح وردية وكمّل.',
      ExpenseFailureType.invalidResponse =>
        'تعذّر قراءة البيانات من الخادم.',
      ExpenseFailureType.unknown => 'حدث خطأ غير متوقع. حاول مرة أخرى.',
    };
