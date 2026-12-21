// lib/features/accounting/presentation/pages/opening_balances_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../domain/entities/gl_account.dart';

/// الأرصدة الافتتاحية على الديسكتوب: جدول حسابات بأعمدة مدين ودائن.
///
/// نفس النموذج اللي في الموبايل ونفس التحقق، بس الأعمدة مصفوفة تحت بعضها
/// والإجمالي وحالة التوازن ثابتين فوق، فتقدر تدخل 30 حساب من غير ما تنزل.
class OpeningBalancesDesktopLayout extends StatefulWidget {
  const OpeningBalancesDesktopLayout({
    super.key,
    required this.accounts,
    required this.debitFor,
    required this.creditFor,
    required this.debitTotal,
    required this.creditTotal,
    required this.dateLabel,
    required this.onPickDate,
    required this.onChanged,
    required this.onSave,
    required this.saving,
    required this.error,
    this.onCalculate,
    this.calculating = false,
    this.note,
    this.info,
  });

  final List<GlAccount> accounts;
  final TextEditingController Function(String code) debitFor;
  final TextEditingController Function(String code) creditFor;
  final Money debitTotal;
  final Money creditTotal;
  final String dateLabel;
  final VoidCallback onPickDate;
  final VoidCallback onChanged;
  final Future<void> Function() onSave;
  final bool saving;
  final String? error;
  final VoidCallback? onCalculate;
  final bool calculating;
  final String? note;

  /// سطر معلوماتي (مش خطأ) — بيتعرض بسطح محايد مش أحمر.
  final String? info;

  @override
  State<OpeningBalancesDesktopLayout> createState() =>
      _OpeningBalancesDesktopLayoutState();
}

class _OpeningBalancesDesktopLayoutState
    extends State<OpeningBalancesDesktopLayout> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<GlAccount> get _accounts {
    final String query = _query.trim();
    if (query.isEmpty) return widget.accounts;
    return widget.accounts
        .where((GlAccount a) =>
            a.code.contains(query) || a.name.contains(query))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool balanced = widget.debitTotal == widget.creditTotal &&
        widget.debitTotal.units > 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DeskPageBar(
            title: 'الأرصدة الافتتاحية',
            subtitle: 'قيد واحد متوازن في بداية السنة',
            chips: <Widget>[
              DeskChip(
                label: balanced
                    ? 'متوازن'
                    : 'مدين ${AppFormatters.money(widget.debitTotal.toDouble())} · '
                        'دائن ${AppFormatters.money(widget.creditTotal.toDouble())}',
                color: balanced ? AppColors.tealAction : scheme.error,
              ),
            ],
            actions: <Widget>[
              SizedBox(
                width: 220,
                child: DesktopSearchBox(
                  controller: _search,
                  hint: 'بحث بالكود أو الاسم…',
                  onChanged: (String value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              TextButton.icon(
                onPressed: widget.onPickDate,
                icon: const Icon(Icons.event, size: 17),
                label: Text(widget.dateLabel),
              ),
              if (widget.onCalculate != null)
                TextButton.icon(
                  onPressed: widget.calculating ? null : widget.onCalculate,
                  icon: const Icon(Icons.calculate_outlined, size: 17),
                  label: Text(widget.calculating
                      ? '...'
                      : (widget.debitTotal.units > 0 ||
                              widget.creditTotal.units > 0
                          ? 'احسب من جديد'
                          : 'احسب من الوضع الحالي')),
                ),
              FilledButton.icon(
                onPressed: widget.saving ? null : () => widget.onSave(),
                icon: const Icon(Icons.check, size: 17),
                label: Text(widget.saving ? '...' : 'ترحيل الأرصدة'),
              ),
            ],
          ),
          if (widget.info != null) ...<Widget>[
            const SizedBox(height: AppSpacing.s8),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s12, vertical: AppSpacing.s8),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppSpacing.s8),
              ),
              child: Text(
                widget.info!,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: AppFontSize.f12_5,
                ),
              ),
            ),
          ],
          if (widget.note != null) ...<Widget>[
            const SizedBox(height: AppSpacing.s8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                widget.note!,
                style: TextStyle(color: scheme.onErrorContainer, fontSize: AppFontSize.f12_5),
              ),
            ),
          ],
          if (widget.error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.s8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                widget.error!,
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
                          child: Text(
                            'الحساب',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        SizedBox(
                          width: 130,
                          child: Text(
                            'مدين',
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s12),
                        SizedBox(
                          width: 130,
                          child: Text(
                            'دائن',
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: _accounts.length,
                      itemBuilder: (BuildContext context, int index) {
                        final GlAccount account = _accounts[index];
                        return Container(
                          height: 34,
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
                              SizedBox(
                                width: 56,
                                child: Text(
                                  account.code,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontFeatures: const <FontFeature>[
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  account.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                              SizedBox(
                                width: 130,
                                child: _AmountField(
                                  controller: widget.debitFor(account.code),
                                  onChanged: widget.onChanged,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.s12),
                              SizedBox(
                                width: 130,
                                child: _AmountField(
                                  controller: widget.creditFor(account.code),
                                  onChanged: widget.onChanged,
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
                        Expanded(
                          child: Text(
                            'الإجمالي',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        SizedBox(
                          width: 130,
                          child: Text(
                            AppFormatters.money(widget.debitTotal.toDouble()),
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: balanced
                                  ? AppColors.tealAction
                                  : scheme.error,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s12),
                        SizedBox(
                          width: 130,
                          child: Text(
                            AppFormatters.money(widget.creditTotal.toDouble()),
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: balanced
                                  ? AppColors.tealAction
                                  : scheme.error,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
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

class _AmountField extends StatelessWidget {
  const _AmountField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlign: TextAlign.end,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
        decoration: const InputDecoration(
          isDense: true,
          hintText: '0',
          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          border: OutlineInputBorder(),
        ),
        onChanged: (_) => onChanged(),
      ),
    );
  }
}
