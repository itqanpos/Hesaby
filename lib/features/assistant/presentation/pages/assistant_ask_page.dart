// lib/features/assistant/presentation/pages/assistant_ask_page.dart
//
// المساعد (النسخة المجانية): قايمة أسئلة ثابتة، وكل سؤال بياخد اختياراته
// (فترة / مندوب / عميل / صنف) وبعدها بيجاوب برقم واحد من نفس مصدر التقرير.
// مفيش API ولا ذكاء اصطناعي.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../employees/presentation/providers/sales_rep_providers.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../reports/domain/entities/report_period.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../domain/assistant_question.dart';
import '../providers/assistant_providers.dart';
import 'assistant_answer_page.dart';

class AssistantAskPage extends ConsumerStatefulWidget {
  const AssistantAskPage({super.key});

  @override
  ConsumerState<AssistantAskPage> createState() => _AssistantAskPageState();
}

class _AssistantAskPageState extends ConsumerState<AssistantAskPage> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<AssistantQuestion> get _results {
    final String q = _query.trim();
    if (q.isEmpty) return kAssistantQuestions;
    return kAssistantQuestions
        .where((AssistantQuestion question) =>
            question.label.contains(q) || question.hint.contains(q))
        .toList(growable: false);
  }

  Future<void> _open(AssistantQuestion question) async {
    AssistantRequest request = AssistantRequest(questionId: question.id);

    if (question.inputs.contains(AssistantInput.period)) {
      final ReportPeriod? period = await _pickPeriod();
      if (period == null || !mounted) return;
      request = AssistantRequest(
        questionId: question.id,
        period: period,
        repId: request.repId,
        customerId: request.customerId,
        productId: request.productId,
      );
    }

    if (question.inputs.contains(AssistantInput.rep)) {
      final String? repId = await _pickRep();
      if (repId == null || !mounted) return;
      request = AssistantRequest(
        questionId: request.questionId,
        period: request.period,
        repId: repId,
        customerId: request.customerId,
        productId: request.productId,
      );
    }

    if (question.inputs.contains(AssistantInput.customer)) {
      final String? customerId = await _pickCustomer();
      if (customerId == null || !mounted) return;
      request = AssistantRequest(
        questionId: request.questionId,
        period: request.period,
        repId: request.repId,
        customerId: customerId,
        productId: request.productId,
      );
    }

    if (question.inputs.contains(AssistantInput.product)) {
      final String? productId = await _pickProduct();
      if (productId == null || !mounted) return;
      request = AssistantRequest(
        questionId: request.questionId,
        period: request.period,
        repId: request.repId,
        customerId: request.customerId,
        productId: productId,
      );
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AssistantAnswerPage(request: request),
      ),
    );
  }

  Future<ReportPeriod?> _pickPeriod() {
    return showModalBottomSheet<ReportPeriod>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(
                  AppSpacing.s16, AppSpacing.s0, AppSpacing.s16, AppSpacing.s8),
              child: Text('الفترة',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            for (final (String label, ReportPeriodType type) in <(String, ReportPeriodType)>[
              ('النهاردة', ReportPeriodType.today),
              ('الأسبوع ده', ReportPeriodType.thisWeek),
              ('الشهر ده', ReportPeriodType.thisMonth),
              ('آخر ٣٠ يوم', ReportPeriodType.last30Days),
            ])
              ListTile(
                title: Text(label),
                onTap: () => Navigator.of(ctx).pop(ReportPeriod(type: type)),
              ),
            const SizedBox(height: AppSpacing.s8),
          ],
        ),
      ),
    );
  }

  Future<String?> _pickRep() async {
    final reps = await ref.read(salesRepsProvider.future);
    if (!mounted) return null;
    return _pickFromList<String>(
      title: 'المندوب',
      options: <(String, String)>[
        for (final rep in reps) (rep.id, rep.fullName),
      ],
    );
  }

  Future<String?> _pickCustomer() async {
    final customers = await ref.read(customersProvider.future);
    if (!mounted) return null;
    return _pickFromList<String>(
      title: 'العميل',
      options: <(String, String)>[
        for (final customer in customers) (customer.id, customer.name),
      ],
    );
  }

  Future<String?> _pickProduct() async {
    final products = await ref.read(productsProvider.future);
    if (!mounted) return null;
    return _pickFromList<String>(
      title: 'الصنف',
      options: <(String, String)>[
        for (final product in products) (product.id, product.name),
      ],
    );
  }

  Future<String?> _pickFromList<T>({
    required String title,
    required List<(T, String)> options,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.s16, AppSpacing.s0, AppSpacing.s16, AppSpacing.s8),
                child: Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              if (options.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.s16),
                  child: Text('مفيش اختيارات متاحة'),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: options.length,
                    itemBuilder: (BuildContext _, int i) => ListTile(
                      title: Text(options[i].$2),
                      onTap: () => Navigator.of(ctx).pop(options[i].$1 as String),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<AssistantQuestion> results = _results;
    final Map<AssistantSection, List<AssistantQuestion>> grouped =
        <AssistantSection, List<AssistantQuestion>>{};
    for (final AssistantQuestion question in results) {
      grouped.putIfAbsent(question.section, () => <AssistantQuestion>[]).add(question);
    }

    return AppShell(
      appBar: AppBar(title: const Text('المساعد')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.s14),
        children: <Widget>[
          AppTextField(
            controller: _search,
            hint: 'اسأل عن مبيعاتك… مثلًا: مبيعات النهاردة',
            prefixIcon: Icons.search,
            onChanged: (String value) => setState(() => _query = value),
          ),
          const SizedBox(height: AppSpacing.s12),
          for (final AssistantSection section in AssistantSection.values)
            if (grouped[section] != null) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s6),
                child: Text(
                  section.label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.meta,
                      ),
                ),
              ),
              for (final AssistantQuestion question in grouped[section]!)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s6),
                  child: _QuestionTile(
                    question: question,
                    onTap: () => _open(question),
                  ),
                ),
              const SizedBox(height: AppSpacing.s6),
            ],
        ],
      ),
    );
  }
}

class _QuestionTile extends StatelessWidget {
  const _QuestionTile({required this.question, required this.onTap});

  final AssistantQuestion question;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.r12),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s12,
          vertical: AppSpacing.s8,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.r12),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: AppSpacing.s32,
              height: AppSpacing.s32,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppRadius.r8),
              ),
              child: Icon(question.icon,
                  size: AppSpacing.s18, color: theme.colorScheme.primary),
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    question.label,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    question.hint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: AppFontSize.f10_5,
                      color: AppColors.meta,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_left, size: AppSpacing.s20, color: AppColors.meta),
          ],
        ),
      ),
    );
  }
}
