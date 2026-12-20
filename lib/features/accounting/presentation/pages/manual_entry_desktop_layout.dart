// lib/features/accounting/presentation/pages/manual_entry_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../domain/entities/gl_account.dart';

/// سطر في القيد اليدوي، بشكل تقراه شاشة الديسكتوب.
class ManualEntryLineView {
  const ManualEntryLineView({
    required this.amount,
    required this.accountCode,
    required this.isDebit,
  });

  final TextEditingController amount;
  final String? accountCode;
  final bool isDebit;
}

/// قيد يدوي على الديسكتوب: سطور في جدول، والبيان والتاريخ والإجمالي فوق.
///
/// نفس النموذج ونفس التحقق اللي في الموبايل (`JournalEntryDraft.validate`)،
/// بس السطور في أعمدة مصفوفة بدل صفوف واسعة، والزرار في الشريط فوق.
class ManualEntryDesktopLayout extends StatelessWidget {
  const ManualEntryDesktopLayout({
    super.key,
    required this.accounts,
    required this.memoController,
    required this.lines,
    required this.dateLabel,
    required this.onPickDate,
    required this.onChanged,
    required this.onAddLine,
    required this.onRemoveLine,
    required this.onToggleSide,
    required this.onSelectAccount,
    required this.debitTotal,
    required this.creditTotal,
    required this.balanced,
    required this.onSave,
    required this.saving,
    required this.error,
  });

  final List<GlAccount> accounts;
  final TextEditingController memoController;
  final List<ManualEntryLineView> lines;
  final String dateLabel;
  final VoidCallback onPickDate;
  final VoidCallback onChanged;
  final VoidCallback onAddLine;
  final void Function(int index) onRemoveLine;
  final void Function(int index) onToggleSide;
  final void Function(int index, String? code) onSelectAccount;
  final Money debitTotal;
  final Money creditTotal;
  final bool balanced;
  final Future<void> Function() onSave;
  final bool saving;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DeskPageBar(
            title: 'قيد يدوي',
            subtitle: 'مدين وداين متساويين قبل الترحيل',
            chips: <Widget>[
              DeskChip(
                label: 'مدين ${AppFormatters.money(debitTotal.toDouble())} · '
                    'دائن ${AppFormatters.money(creditTotal.toDouble())}',
                color: balanced ? const Color(0xFF0F7B6C) : scheme.error,
              ),
            ],
            actions: <Widget>[
              TextButton.icon(
                onPressed: onPickDate,
                icon: const Icon(Icons.event, size: 17),
                label: Text(dateLabel),
              ),
              FilledButton.icon(
                onPressed: saving || !balanced ? null : () => onSave(),
                icon: const Icon(Icons.check, size: 17),
                label: Text(saving ? '...' : 'ترحيل القيد'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          SizedBox(
            height: 36,
            child: TextField(
              controller: memoController,
              style: theme.textTheme.bodySmall,
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'البيان',
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          if (error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.s8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                error!,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.s10),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border.all(color: scheme.outlineVariant),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      border:
                          Border(bottom: BorderSide(color: scheme.outlineVariant)),
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(8)),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text('الحساب',
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                        ),
                        SizedBox(
                          width: 140,
                          child: Text('المبلغ',
                              textAlign: TextAlign.end,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: AppSpacing.s12),
                        SizedBox(
                          width: 90,
                          child: Text('النوع',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 36),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: lines.length,
                      itemBuilder: (BuildContext context, int index) {
                        final ManualEntryLineView line = lines[index];
                        return Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: scheme.outlineVariant
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: DropdownButton<String>(
                                  value: line.accountCode,
                                  isExpanded: true,
                                  underline: const SizedBox.shrink(),
                                  hint: Text('اختار حساب',
                                      style: theme.textTheme.bodySmall),
                                  items: <DropdownMenuItem<String>>[
                                    for (final GlAccount account in accounts)
                                      DropdownMenuItem<String>(
                                        value: account.code,
                                        child: Text(
                                          '${account.code} ${account.name}',
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ),
                                  ],
                                  onChanged: (String? value) =>
                                      onSelectAccount(index, value),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.s8),
                              SizedBox(
                                width: 140,
                                height: 30,
                                child: TextField(
                                  controller: line.amount,
                                  keyboardType: const TextInputType
                                      .numberWithOptions(decimal: true),
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontFeatures: const <FontFeature>[
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    hintText: '0',
                                    contentPadding: EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 6),
                                    border: OutlineInputBorder(),
                                  ),
                                  onChanged: (_) => onChanged(),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.s12),
                              SizedBox(
                                width: 90,
                                child: TextButton(
                                  onPressed: () => onToggleSide(index),
                                  child: Text(
                                    line.isDebit ? 'مدين' : 'دائن',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: line.isDebit
                                          ? const Color(0xFF0F7B6C)
                                          : const Color(0xFFE65100),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 36,
                                child: IconButton(
                                  tooltip: 'حذف السطر',
                                  onPressed: lines.length <= 2
                                      ? null
                                      : () => onRemoveLine(index),
                                  icon: const Icon(Icons.delete_outline, size: 18),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      border: Border(top: BorderSide(color: scheme.outlineVariant)),
                      borderRadius:
                          const BorderRadius.vertical(bottom: Radius.circular(8)),
                    ),
                    child: Row(
                      children: <Widget>[
                        TextButton.icon(
                          onPressed: onAddLine,
                          icon: const Icon(Icons.add, size: 17),
                          label: const Text('سطر جديد'),
                        ),
                        const Spacer(),
                        Text(
                          'مدين ${AppFormatters.money(debitTotal.toDouble())}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF0F7B6C),
                            fontFeatures:
                                const <FontFeature>[FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s14),
                        Text(
                          'دائن ${AppFormatters.money(creditTotal.toDouble())}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFFE65100),
                            fontFeatures:
                                const <FontFeature>[FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
