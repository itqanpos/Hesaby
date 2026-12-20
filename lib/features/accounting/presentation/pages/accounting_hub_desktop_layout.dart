// lib/features/accounting/presentation/pages/accounting_hub_desktop_layout.dart

import 'package:flutter/material.dart';
import '../../../../../app/theme/app_colors.dart';


/// One entry in the accounting hub.
class AccountingHubEntry {
  const AccountingHubEntry({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.group,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// اسم المجموعة اللي الكارت تحتها («المصاريف»، «دفاتر وإعدادات»). أول
  /// كارت في كل مجموعة بيطلع فوقه عنوان المجموعة.
  final String? group;
}

/// مدخل المحاسبة على الديسكتوب: كروت الشاشات في شبكة + كارت السنة المالية.
///
/// نفس بيانات شاشة الموبايل، بس بالشكل المعتمد للويندوز: كروت مضغوطة في
/// شبكة تلات أعمدة بدل قايمة طويلة، وكارت السنة المالية فوقهم.
class AccountingHubDesktopLayout extends StatelessWidget {
  const AccountingHubDesktopLayout({
    super.key,
    required this.entries,
    required this.fiscalYearLabel,
    required this.canEditFiscalYear,
    required this.onPickFiscalMonth,
  });

  final List<AccountingHubEntry> entries;
  final String fiscalYearLabel;
  final bool canEditFiscalYear;
  final VoidCallback onPickFiscalMonth;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      'المحاسبة',
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'دليل الحسابات والقيود والأرصدة والتقارير الختامية',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s14),
          if (canEditFiscalYear)
            InkWell(
              onTap: onPickFiscalMonth,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  border: Border.all(color: scheme.outlineVariant),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.event_repeat_outlined,
                        size: 20, color: scheme.primary),
                    const SizedBox(width: AppSpacing.s10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text('بداية السنة المالية',
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                          Text(fiscalYearLabel,
                              style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_left, color: scheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.s14),
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final int columns = constraints.maxWidth >= 1080
                    ? 3
                    : (constraints.maxWidth >= 720 ? 2 : 1);
                const double gap = 12;
                final double width =
                    (constraints.maxWidth - gap * (columns - 1)) / columns;
                return SingleChildScrollView(
                  child: Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: <Widget>[
                      for (int i = 0; i < entries.length; i++) ...<Widget>[
                        if (entries[i].group != null &&
                            (i == 0 || entries[i - 1].group != entries[i].group))
                          SizedBox(
                            width: constraints.maxWidth,
                            child: _GroupHeader(title: entries[i].group!),
                          ),
                        SizedBox(
                          width: width,
                          child: _HubCard(entry: entries[i]),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// عنوان مجموعة فوق كروت الديسكتوب.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _HubCard extends StatelessWidget {
  const _HubCard({required this.entry});

  final AccountingHubEntry entry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: entry.onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: entry.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(entry.icon, size: 19, color: entry.color),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      entry.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s6),
              Icon(Icons.chevron_left, size: 18, color: scheme.outline),
            ],
          ),
        ),
      ),
    );
  }
}
