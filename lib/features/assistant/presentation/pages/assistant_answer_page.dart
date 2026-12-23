// lib/features/assistant/presentation/pages/assistant_answer_page.dart
//
// الإجابة: رقم واحد كبير + سطر سياق واحد + «افتح التقرير الكامل».
// لما مفيش بيانات بيظهر «—» مش صفر.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../employees/presentation/providers/sales_rep_providers.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../domain/assistant_answer.dart';
import '../../domain/assistant_question.dart';
import '../providers/assistant_providers.dart';

class AssistantAnswerPage extends ConsumerWidget {
  const AssistantAnswerPage({required this.request, super.key});

  final AssistantRequest request;

  AssistantQuestion get _question => kAssistantQuestions
      .firstWhere((AssistantQuestion q) => q.id == request.questionId);

  /// تقرير موجود يفتح لو المستخدم عايز التفاصيل.
  String? _reportRouteName() {
    switch (_question.source) {
      case AssistantSource.salesSummary:
      case AssistantSource.repSales:
      case AssistantSource.topProducts:
        return AppRouter.reportSalesSummaryName;
      case AssistantSource.profitLoss:
        return AppRouter.reportProfitLossName;
      case AssistantSource.receivables:
        return AppRouter.reportReceivablesName;
      case AssistantSource.lowStock:
        return AppRouter.reportLowStockName;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<AssistantAnswer> answer =
        ref.watch(assistantAnswerProvider(request));
    final ThemeData theme = Theme.of(context);

    return AppShell(
      appBar: AppBar(title: Text(_question.label)),
      body: answer.when(
        loading: () => const AppLoader(),
        error: (Object error, StackTrace _) => AppErrorView(
          title: 'مقدرناش نجيب الرقم',
          message: 'حاول تاني بعد شوية.',
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.invalidate(assistantAnswerProvider(request)),
        ),
        data: (AssistantAnswer data) => ListView(
          padding: const EdgeInsets.all(AppSpacing.s14),
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(AppSpacing.s14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(AppRadius.r12),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    data.title,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: AppSpacing.s10),
                  _Amount(
                    value: data.displayValue,
                    unit: data.unit,
                    muted: !data.hasData,
                  ),
                  const SizedBox(height: AppSpacing.s6),
                  Text(
                    data.contextLine,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: AppColors.meta),
                  ),
                  if (_reportRouteName() != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.s12),
                    OutlinedButton.icon(
                      onPressed: () =>
                          context.pushNamed(_reportRouteName()!),
                      icon: const Icon(Icons.open_in_new, size: AppSpacing.s18),
                      label: const Text('افتح التقرير الكامل'),
                    ),
                  ],
                ],
              ),
            ),
            if (!data.hasData) ...<Widget>[
              const SizedBox(height: AppSpacing.s10),
              Text(
                'الرقم بيظهر «—» لما مفيش بيانات، مش صفر.',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: AppFontSize.f10_5,
                  color: AppColors.meta,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.s10),
            _RelatedHint(request: request),
          ],
        ),
      ),
    );
  }
}

/// الرقم بالإنجليزي والوحدة على يمينه — زي الفواتير.
class _Amount extends StatelessWidget {
  const _Amount({required this.value, required this.unit, required this.muted});

  final String value;
  final String? unit;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Text(
              value,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: muted ? AppColors.meta : AppColors.ink,
                height: 1,
              ),
            ),
            if (unit != null) ...<Widget>[
              const SizedBox(width: AppSpacing.s6),
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s3),
                child: Text(
                  unit!,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: AppColors.meta),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// سطر «من نفس الفترة» — بيوري نفس الاختيارات اللي اتاخدت.
class _RelatedHint extends ConsumerWidget {
  const _RelatedHint({required this.request});

  final AssistantRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<String> parts = <String>[
      'الفترة: ${assistantPeriodLabel(request.period)}',
    ];

    if (request.repId != null) {
      final reps = ref.watch(salesRepsProvider).valueOrNull;
      final name = reps
          ?.where((r) => r.id == request.repId)
          .map((r) => r.fullName)
          .firstOrNull;
      if (name != null) parts.add('المندوب: $name');
    }
    if (request.customerId != null) {
      final customers = ref.watch(customersProvider).valueOrNull;
      final name = customers
          ?.where((c) => c.id == request.customerId)
          .map((c) => c.name)
          .firstOrNull;
      if (name != null) parts.add('العميل: $name');
    }
    if (request.productId != null) {
      final products = ref.watch(productsProvider).valueOrNull;
      final name = products
          ?.where((p) => p.id == request.productId)
          .map((p) => p.name)
          .firstOrNull;
      if (name != null) parts.add('الصنف: $name');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final String line in parts)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s2),
            child: Text(
              line,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: AppFontSize.f10_5,
                    color: AppColors.meta,
                  ),
            ),
          ),
      ],
    );
  }
}
