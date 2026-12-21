// lib/features/accounting/presentation/pages/balance_sheet_page.dart

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../domain/entities/accounting_reports.dart';
import '../providers/accounting_providers.dart';
import 'balance_sheet_desktop_layout.dart';

/// الميزانية في تاريخ: الأصول في مواجهة الخصوم وحقوق الملكية.
class BalanceSheetPage extends ConsumerStatefulWidget {
  const BalanceSheetPage({super.key});

  @override
  ConsumerState<BalanceSheetPage> createState() => _BalanceSheetPageState();
}

class _BalanceSheetPageState extends ConsumerState<BalanceSheetPage> {
  late DateTime _asOf = DateTime.now();

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _asOf,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() => _asOf = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<BalanceSheet> sheetAsync =
        ref.watch(balanceSheetProvider(_asOf));

    // الويندوز: الأصول والخصوم في عمودين، والإجماليات فوق.
    if (isDeskLayout(context)) {
      return AppShell(
        hideAppBar: true,
        constrainContentWidth: false,
        applyHorizontalPadding: false,
        body: sheetAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('$error', textAlign: TextAlign.center),
            ),
          ),
          data: (BalanceSheet sheet) => BalanceSheetDesktopLayout(
            sheet: sheet,
            asOfLabel: DateFormat('yyyy-MM-dd').format(_asOf),
            onPickDate: _pickDate,
            onRefresh: () async => ref.invalidate(balanceSheetProvider(_asOf)),
          ),
        ),
      );
    }

    return AppShell(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go('/accounting')),
        title: const Text('الميزانية'),
      ),
      // اختيار التاريخ بقى فلتر فوق المحتوى، مش زرار في الهيدر.
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event, size: 18),
                label: Text('كما في ${DateFormat('yyyy-MM-dd').format(_asOf)}'),
              ),
            ),
          ),
          Expanded(child: _sheetBody(sheetAsync)),
        ],
      ),
    );
  }

  Widget _sheetBody(AsyncValue<BalanceSheet> sheetAsync) {
    return sheetAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('$error', textAlign: TextAlign.center),
          ),
        ),
      data: (BalanceSheet sheet) => _SheetView(sheet: sheet),
    );
  }
}

class _SheetView extends StatelessWidget {
  const _SheetView({required this.sheet});

  final BalanceSheet sheet;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
      children: <Widget>[
        // تحذير بس لما الدفاتر نفسها مش متوازنة — مش شرح، رقم وخلاص.
        if (!sheet.isBalanced)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.dangerSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                const Icon(Icons.error_outline, size: 18, color: _bsRed),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: Text(
                    AppFormatters.moneyPlain(sheet.imbalance.toDouble()),
                    style: const TextStyle(
                      fontSize: _bsValueSize,
                      fontWeight: FontWeight.w800,
                      color: _bsRed,
                    ),
                  ),
                ),
              ],
            ),
          ),
        // كارت الملخص: المعادلة في سطر واحد قبل أي جدول.
        _EquationCard(sheet: sheet),
        const SizedBox(height: AppSpacing.s8),
        _SectionCard(
          title: balanceSectionLabel(BalanceSection.asset),
          color: _bsTeal,
          rows: sheet.of(BalanceSection.asset),
          total: sheet.totalAssets,
        ),
        const SizedBox(height: AppSpacing.s8),
        _SectionCard(
          title: balanceSectionLabel(BalanceSection.liability),
          color: _bsOrange,
          rows: sheet.of(BalanceSection.liability),
          total: sheet.totalLiabilities,
        ),
        const SizedBox(height: AppSpacing.s8),
        _SectionCard(
          title: balanceSectionLabel(BalanceSection.equity),
          color: _bsGreen,
          rows: sheet.of(BalanceSection.equity),
          total: sheet.totalEquity,
        ),
      ],
    );
  }
}

/// كارت الملخص: الأصول = الخصوم + حقوق الملكية.
class _EquationCard extends StatelessWidget {
  const _EquationCard({required this.sheet});

  final BalanceSheet sheet;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: _EquationPart(
                label: balanceSectionLabel(BalanceSection.asset),
                amount: sheet.totalAssets.toDouble(),
                color: _bsTeal,
              ),
            ),
            const _EquationSign('='),
            Expanded(
              child: _EquationPart(
                label: balanceSectionLabel(BalanceSection.liability),
                amount: sheet.totalLiabilities.toDouble(),
                color: _bsOrange,
              ),
            ),
            const _EquationSign('+'),
            Expanded(
              child: _EquationPart(
                label: 'حقوق الملكية',
                amount: sheet.totalEquity.toDouble(),
                color: _bsGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EquationPart extends StatelessWidget {
  const _EquationPart({
    required this.label,
    required this.amount,
    required this.color,
  });

  final String label;
  final double amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final bool negative = amount < -0.005;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: _bsLabelSize, color: _bsGray),
        ),
        const SizedBox(height: AppSpacing.s4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            AppFormatters.moneyPlain(amount),
            textDirection: ui.TextDirection.ltr,
            style: TextStyle(
              fontSize: _bsValueSize,
              fontWeight: FontWeight.w800,
              color: negative ? _bsRed : color,
            ),
          ),
        ),
      ],
    );
  }
}

class _EquationSign extends StatelessWidget {
  const _EquationSign(this.sign);

  final String sign;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(
        sign,
        style: const TextStyle(
          fontSize: _bsValueSize,
          fontWeight: FontWeight.w700,
          color: _bsGray,
        ),
      ),
    );
  }
}

/// قسم واحد: العنوان وإجماليه في سطر واحد، وبعده الصفوف بخط فاصل رفيع.
class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.color,
    required this.rows,
    required this.total,
  });

  final String title;
  final Color color;
  final List<BalanceSheetRow> rows;
  final Money total;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: AppFontSize.f15,
                            fontWeight: FontWeight.w800,
                            color: _bsInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  AppFormatters.moneyPlain(total.toDouble()),
                  textDirection: ui.TextDirection.ltr,
                  style: TextStyle(
                    fontSize: AppFontSize.f15,
                    fontWeight: FontWeight.w800,
                    color: total.toDouble() < -0.005 ? _bsRed : _bsInk,
                  ),
                ),
              ],
            ),
          ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Text('—', style: TextStyle(color: _bsGray)),
            )
          else
            for (int i = 0; i < rows.length; i++)
              _AccountRow(
                row: rows[i],
                showDivider: i != rows.length - 1,
              ),
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.row, required this.showDivider});

  final BalanceSheetRow row;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final double amount = row.amount.toDouble();
    final bool negative = amount < -0.005;
    // الصف اللي بيفسّر رقم غريب (زي حركات خزنة غير مصنفة) بيتظلل برتقالي
    // فاتح عشان العين تلاقيه، مش عشان يبقى رقم مهم.
    final bool explains = _explainerCodes.contains(row.code);

    return Container(
      color: explains ? _bsHighlight : null,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Text(
                AppFormatters.moneyPlain(amount),
                textDirection: ui.TextDirection.ltr,
                style: TextStyle(
                  fontSize: _bsValueSize,
                  fontWeight: FontWeight.w800,
                  color: negative ? _bsRed : _bsInk,
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        row.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: _bsValueSize,
                          color: _bsInk,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s6),
                    Text(
                      row.code,
                      style: const TextStyle(
                        fontSize: _bsCodeSize,
                        color: _bsGray,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (showDivider)
            const Padding(
              padding: EdgeInsets.only(top: 7),
              child: Divider(height: 0.5, thickness: 0.5, color: _bsDivider),
            ),
        ],
      ),
    );
  }
}

/// نفس شكل الكروت في كل الأقسام: سطح أبيض، حد hairline، زوايا 14.
class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _bsDivider, width: 0.5),
      ),
      child: child,
    );
  }
}

// هوية حسابي — من الموك المعتمد للميزانية. الأرقام من المصمم، مش من عندي.
const Color _bsTeal = AppColors.tealAction;
const Color _bsOrange = Color(0xFF9A560A);
const Color _bsGreen = AppColors.success;
const Color _bsRed = AppColors.danger;
const Color _bsGray = AppColors.mutedDeep;
const Color _bsInk = Color(0xFF14201D);
const Color _bsDivider = Color(0xFFE3E8E6);
const Color _bsHighlight = AppColors.cream;
const double _bsValueSize = 13.5;
const double _bsLabelSize = 12;
const double _bsCodeSize = 11.5;

/// الحسابات اللي بتفسّر رقم غريب في الميزانية (حركات خزنة غير مصنفة).
const Set<String> _explainerCodes = <String>{'1299'};
