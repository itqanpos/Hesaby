// lib/features/assistant/presentation/widgets/assistant_section.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../data/assistant_content.dart';
import '../../domain/entities/assistant_entry.dart';

/// قسم «المساعد» جوه صفحة الإعدادات: كل الأسئلة والأجوبة وشرح التطبيق في
/// مكان واحد، وفيه بحث داخلي.
///
/// القسم مقفول في الأول عشان صفحة الإعدادات تفضل نضيفة زي ما هي، وبيتفتح
/// لما المستخدم يضغط عليه.
class AssistantSection extends StatefulWidget {
  const AssistantSection({super.key, this.initiallyExpanded = false});

  /// بيستخدم في لقطات الشاشة والاختبارات عشان نعرض القسم مفتوح.
  final bool initiallyExpanded;

  @override
  State<AssistantSection> createState() => _AssistantSectionState();
}

class _AssistantSectionState extends State<AssistantSection> {
  late bool _expanded = widget.initiallyExpanded;
  final TextEditingController _searchController = TextEditingController();
  AssistantCategory? _category;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<AssistantEntry> get _results =>
      filterAssistantEntries(query: _query, category: _category);

  void _toggleExpanded() {
    setState(() => _expanded = !_expanded);
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildHeader(theme, scheme),
            if (_expanded) ...<Widget>[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // المساعد اللي بيجاوب بالأرقام — شاشة مستقلة.
                    OutlinedButton.icon(
                      onPressed: () => context.pushNamed(
                        AppRouter.assistantAskName,
                      ),
                      icon: const Icon(Icons.insights_outlined, size: 18),
                      label: const Text('اسأل عن أرقامك'),
                    ),
                    const SizedBox(height: AppSpacing.s12),
                    AppTextField(
                      controller: _searchController,
                      hint: 'ابحث: وردية، رصيد، نسخة احتياطية…',
                      prefixIcon: Icons.search,
                      textInputAction: TextInputAction.search,
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'مسح',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: _clearSearch,
                            ),
                      onChanged: (String value) {
                        setState(() => _query = value);
                      },
                    ),
                    const SizedBox(height: AppSpacing.s12),
                    _buildCategoryChips(scheme),
                    const SizedBox(height: AppSpacing.s10),
                    Text(
                      '${_results.length} سؤال',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: _results.isEmpty
                    ? _buildEmptyState(theme, scheme)
                    : _buildResults(theme, scheme),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, ColorScheme scheme) {
    return InkWell(
      onTap: _toggleExpanded,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.support_agent_outlined,
                color: scheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'المساعد',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    'الأسئلة والأجوبة وشرح التطبيق',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            AnimatedRotation(
              turns: _expanded ? 0.5 : 0,
              duration: const Duration(milliseconds: 180),
              child: Icon(
                Icons.expand_more,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChips(ColorScheme scheme) {
    final List<AssistantCategory?> options = <AssistantCategory?>[
      null,
      ...AssistantCategory.values,
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (final AssistantCategory? option in options)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(option?.label ?? 'الكل'),
                selected: _category == option,
                onSelected: (_) => setState(() => _category = option),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildResults(ThemeData theme, ColorScheme scheme) {
    final List<Widget> children = <Widget>[];

    for (final AssistantCategory category in AssistantCategory.values) {
      final List<AssistantEntry> entries = _results
          .where((AssistantEntry entry) => entry.category == category)
          .toList(growable: false);
      if (entries.isEmpty) {
        continue;
      }

      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 12, 2, 6),
          child: Row(
            children: <Widget>[
              Icon(
                _categoryIcon(category),
                size: 16,
                color: scheme.primary,
              ),
              const SizedBox(width: AppSpacing.s6),
              Text(
                category.label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );

      for (final AssistantEntry entry in entries) {
        children.add(_buildEntryTile(theme, scheme, entry));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _buildEntryTile(
    ThemeData theme,
    ColorScheme scheme,
    AssistantEntry entry,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Theme(
        // الشكل الخارجي هو اللي بيرسم الحدود، فبنشيل خط ExpansionTile.
        data: theme.copyWith(dividerColor: AppColors.transparent),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          title: Text(
            entry.question,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          children: <Widget>[
            Text(
              entry.answer,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.7,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: <Widget>[
          Icon(Icons.search_off, size: 40, color: scheme.outline),
          const SizedBox(height: AppSpacing.s10),
          Text(
            'مفيش سؤال بالكلمة دي',
            style: theme.textTheme.titleSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            'جرّب كلمة تانية، أو اختار «الكل» واتفرج على الأقسام.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  static IconData _categoryIcon(AssistantCategory category) {
    switch (category) {
      case AssistantCategory.invoices:
        return Icons.receipt_long_outlined;
      case AssistantCategory.inventory:
        return Icons.warehouse_outlined;
      case AssistantCategory.cash:
        return Icons.account_balance_wallet_outlined;
      case AssistantCategory.backup:
        return Icons.cloud_sync_outlined;
      case AssistantCategory.rep:
        return Icons.local_shipping_outlined;
      case AssistantCategory.notifications:
        return Icons.notifications_none;
      case AssistantCategory.subscription:
        return Icons.card_membership_outlined;
      case AssistantCategory.settings:
        return Icons.tune_outlined;
    }
  }
}
