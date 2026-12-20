// lib/features/employees/presentation/widgets/rep_targets_tab.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../targets/domain/entities/rep_target_info.dart';
import '../../../targets/presentation/providers/targets_providers.dart';
import '../../../targets/presentation/widgets/rep_target_sheet.dart';
import '../../domain/entities/sales_rep.dart';
import '../providers/sales_rep_providers.dart';

/// هدف الشهر ونسبة العمولة لكل مندوب، من صفحة الفريق.
///
/// قبل كده الإعداد الوحيد كان على `reps.target` و`reps.commission` من غير أي
/// شاشة، فكل مندوب جديد بيبدأ بصفر ومحدش يقدر يغيّره. الشاشة دي بتقرا نفس
/// الأرقام اللي شاشة الأهداف بتقراها، وبتفتح نفس شيت التعديل لكل مندوب.
class RepTargetsTab extends ConsumerWidget {
  const RepTargetsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    if (companyId == null) {
      return const Center(child: Text('لم يتم اختيار شركة.'));
    }
    final AsyncValue<List<SalesRep>> repsAsync = ref.watch(salesRepsProvider);

    return repsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object error, StackTrace stack) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('تعذّر تحميل المندوبين: $error'),
        ),
      ),
      data: (List<SalesRep> reps) {
        final List<SalesRep> active =
            reps.where((SalesRep r) => r.isActive).toList(growable: false);
        if (active.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('مفيش مندوبين نشطين في الشركة دي.'),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            await ref.read(salesRepsProvider.notifier).refresh();
            for (final SalesRep rep in active) {
              ref.invalidate(repTargetProvider(rep.id));
            }
          },
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: active.length,
            separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.s10),
            itemBuilder: (BuildContext context, int i) =>
                _RepTargetCard(companyId: companyId, rep: active[i]),
          ),
        );
      },
    );
  }
}

class _RepTargetCard extends ConsumerWidget {
  const _RepTargetCard({required this.companyId, required this.rep});

  final String companyId;
  final SalesRep rep;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final AsyncValue<RepTargetInfo> infoAsync =
        ref.watch(repTargetProvider(rep.id));

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: <Widget>[
            CircleAvatar(
              radius: 18,
              child: Text(
                rep.fullName.isEmpty ? '؟' : rep.fullName.substring(0, 1),
                style: const TextStyle(fontSize: AppFontSize.f14),
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    rep.fullName,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    rep.branchName,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s6),
                  infoAsync.when(
                    loading: () => const SizedBox(
                      height: 14,
                      width: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    error: (Object error, StackTrace stack) => Text(
                      'تعذّر تحميل الأرقام',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.error),
                    ),
                    data: (RepTargetInfo info) => _numbers(theme, info),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'تعديل الهدف والعمولة',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final bool? saved = await RepTargetSheet.show(
                  context,
                  companyId: companyId,
                  salesRepId: rep.id,
                  repName: rep.fullName,
                );
                if (saved == true) ref.invalidate(repTargetProvider(rep.id));
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _numbers(ThemeData theme, RepTargetInfo info) {
    final String targetText = info.hasTarget
        ? 'الهدف: ${AppFormatters.money(info.target)} '
            '(${AppFormatters.percent(info.progressPercent)})'
        : 'الهدف: مش محدد';
    final String commissionText = info.commissionRate > 0
        ? 'العمولة: ${info.commissionRate.toStringAsFixed(2)}%'
        : 'العمولة: مش محددة';

    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: <Widget>[
        Text(targetText, style: theme.textTheme.bodySmall),
        Text(commissionText, style: theme.textTheme.bodySmall),
        Text(
          'صافي الشهر: ${AppFormatters.money(info.currentNetSales)}',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
