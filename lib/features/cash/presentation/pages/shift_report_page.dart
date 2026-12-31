// lib/features/cash/presentation/pages/shift_report_page.dart

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/money/pasted_number.dart';
import '../../../../shared/desktop/desktop_kit.dart'
    hide DesktopKpiStrip, DesktopShortcutBar;
import '../../../../shared/widgets/desktop/desktop_bars.dart';
import '../../../../shared/widgets/desktop/desktop_table.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart' show ReceiptPaperSize;
import '../../../reports/data/services/pdf_report_builder.dart';
import '../../data/services/pdf_shift_report_thermal_builder.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../../pos/data/services/thermal_pdf_printer.dart';
import '../../../pos/presentation/providers/printer_providers.dart';
import '../../../../core/printing/print_messages.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/shift_totals.dart';
import '../providers/cash_providers.dart';
import '../widgets/shift_cash_breakdown.dart';
import '../../../../core/printing/pdf_handoff.dart';
import '../../../../core/utils/file_names.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../../shared/printing/paper_size_resolver.dart';

class ShiftReportPage extends ConsumerStatefulWidget {
  const ShiftReportPage({super.key, required this.shiftId});
  final String shiftId;

  @override
  ConsumerState<ShiftReportPage> createState() => _ShiftReportPageState();
}

class _ShiftReportPageState extends ConsumerState<ShiftReportPage> {
  @override
  void initState() {
    super.initState();
    // الوردية ممكن تكون اتقفلت والحركات اتكتبت بعد ما الشاشة اتفتحت قبل كده.
    // من غير إعادة الجلب هنا، «تفاصيل الحركات» بتفضل على المجموعة القديمة
    // بينما «المتوقع» بييجي مخزّن من صف الوردية — فالرقمين بيختلفوا في نفس
    // المستند.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(shiftByIdProvider(widget.shiftId));
      ref.invalidate(shiftTransactionsProvider(widget.shiftId));
    });
  }

  Future<void> _printReport(
    BuildContext context,
    WidgetRef ref,
    Shift shift,
    List<CashTransaction> transactions,
    String cashierName,
    double expected,
    double? actual,
    double? diff,
    ShiftTotals totals,
  ) async {
    final ReceiptPaperSize preferred = resolvedReceiptSize(ref);
    final ReceiptPaperSize? selectedSize = await showDialog<ReceiptPaperSize>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('اختر مقاس الطباعة'),
        children: [
          for (final ReceiptPaperSize size in paperSizeChoices(preferred))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, size),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  Icon(size == ReceiptPaperSize.a4
                      ? Icons.description_outlined
                      : Icons.receipt_long_outlined),
                  const SizedBox(width: AppSpacing.s8),
                  Text(paperSizeOptionLabel(size, preferred)),
                ]),
              ),
            ),
        ],
      ),
    );

    if (selectedSize == null || !context.mounted) return;

    final CompanySettings? settings = ref.read(companySettingsProvider).valueOrNull;
    final style = settings == null ? const PrintStyleSettings.defaults() : PrintStyleSettings.fromCompanySettings(settings);
    final contextState = ref.read(companyContextProvider);

    final doc = ReportDocument(
      title: 'تقرير وردية',
      companyName: contextState.currentCompany?.name ?? '—',
      branchName: contextState.currentBranch?.name,
      generatedAt: DateTime.now(),
      periodLabel: 'وردية ${AppFormatters.dateTime(shift.openedAt)}',
      sections: [
        ReportSection(
          title: 'ملخص الوردية',
          kpis: [
            ReportKpi(label: 'الكاشير', value: cashierName),
            ReportKpi(label: 'الافتتاحي', value: _pdfMoney(shift.openingBalance)),
            ReportKpi(
                label: 'صافي النقد',
                value: _pdfMoney(totals.netCash),
                emphasized: true),
            // بدون علامات العزل ثنائي الاتجاه (U+2066/U+2069): خط الـPDF
            // مالوش glyph ليهم فبيطلعوا مربعات فاضية جنب «ج.م».
            ReportKpi(label: 'المتوقع', value: _pdfMoney(expected)),
            ReportKpi(
                label: 'الفعلي (المعدود)',
                value: actual == null ? '—' : _pdfMoney(actual)),
            ReportKpi(
                label: 'الفرق',
                value: diff == null ? '—' : _pdfMoney(diff),
                emphasized: true),
          ],
        ),
        // تفصيل النقد كجدول مش كروت: كل بند سطر واحد. الكروت كانت بتاكل
        // نص الصفحة، فآخر حركة في الجدول كانت بتنزل لصفحة تانية لوحدها.
        if (totals.cashLines.isNotEmpty)
          ReportSection(
            title: 'تفصيل النقد',
            // عمودين وارد/صادر بدل رقم بإشارة: على الورق العربي علامة السالب
            // بتقفز لآخر المقطع، فبند خارج كان بيطلع «57.50» من غير سالب
            // والكاشير يجمع بإيده غلط. نفس شكل جدول الحركات اللي تحت.
            table: ReportTable(
              headers: const <String>['البند', 'وارد', 'صادر'],
              flex: const <double>[3, 1, 1],
              rows: <List<String>>[
                for (final ShiftCashLine line in totals.cashLines)
                  <String>[
                    line.label,
                    line.incoming
                        ? AppFormatters.moneyPlain(line.amount)
                        : '—',
                    line.incoming
                        ? '—'
                        : AppFormatters.moneyPlain(line.amount),
                  ],
                if (totals.cardIn != 0)
                  <String>[
                    'بطاقة (مش في الدرج)',
                    AppFormatters.moneyPlain(totals.cardIn),
                    '—',
                  ],
              ],
            ),
          ),
        ReportSection(
          title: 'تفاصيل الحركات (${transactions.length})',
          table: ReportTable(
            // العملة في رأس العمود مش في كل خلية: العمود ضيق على 80 مم،
            // و«ج.م» جنب كل رقم بتنزل سطر لوحدها.
            headers: [
              'النوع',
              'الحساب',
              AppFormatters.withCurrencyUnit('وارد'),
              AppFormatters.withCurrencyUnit('صادر'),
            ],
            flex: const [2, 2, 1, 1],
            rows: [
              for (final tx in transactions)
                [
                  _movementLabel(tx),
                  tx.accountName,
                  tx.direction == CashDirection.inFlow
                      ? AppFormatters.moneyPlain(tx.amount)
                      : '—',
                  tx.direction == CashDirection.outFlow
                      ? AppFormatters.moneyPlain(tx.amount)
                      : '—',
                ]
            ],
          ),
        ),
      ],
    );

    try {
      // الورق الحراري له مستند خاص بيه: `PdfReportBuilder` في الفرع الحراري
      // بيرسم الـKPIs بس، فتقرير الوردية كان بيطلع ملخص من غير حركات.
      final bytes = selectedSize == ReceiptPaperSize.a4
          ? await PdfReportBuilder.build(
              document: doc,
              style: style,
              size: selectedSize,
            )
          : await PdfShiftReportThermalBuilder.build(
              shift: shift,
              transactions: transactions,
              cashierName: cashierName,
              expected: expected,
              actual: actual,
              diff: diff,
              totals: totals,
              size: selectedSize,
              style: style,
              companyName: contextState.currentCompany?.name,
              branchName: contextState.currentBranch?.name,
            );
      // A name a printer and a filesystem both like: latin, digits and a date.
      final String fileName =
          'shift-${FileNames.date(shift.openedAt)}.pdf';

      // على الويب مفيش طابعة التطبيق: التقرير بيتسلّم للمتصفح على طول.
      if (kIsWeb) {
        await handOffPdf(
          bytes: bytes,
          filename: fileName,
          context: context,
          kind: PdfHandoffKind.shiftReport,
          paperWidthMm: selectedSize.rollWidthMm,
        );
        return;
      }

      // «اطبع» بتطبع على طابعة التطبيق؛ لو مفيش طابعة بنقول السبب
      // وبنعرض «مشاركة» كاختيار صريح بدل ما نفتح الشيت في السر.
      final bool printed = selectedSize != ReceiptPaperSize.a4 &&
          await ThermalPdfPrinter(
            savedPrinter: () => ref.read(savedPrinterProvider.future),
            printerService: ref.read(printerServiceProvider),
          ).printPdf(
            pdfBytes: bytes,
            paperWidthDots: selectedSize == ReceiptPaperSize.mm58 ? 384 : 576,
          );

      if (!context.mounted) return;
      if (printed) return;

      showAppMessage(
        context,
        selectedSize == ReceiptPaperSize.a4
            ? kA4NotThermalMessage
            : kPrinterNotConnectedMessage,
        kind: AppMessageKind.error,
        actionLabel: 'مشاركة',
        onAction: () => handOffPdf(
          bytes: bytes,
          filename: fileName,
          context: context,
          kind: PdfHandoffKind.shiftReport,
        ),
      );
    } on Object {
      if (!context.mounted) return;
      showAppError(context, 'تعذّرت طباعة التقرير.');
    }
  }

  /// مبلغ جاهز للـPDF: مسافة غير قابلة للكسر بين الرقم والعملة.
  ///
  /// على 80 مم عمود المبلغ ضيق، وبمسافة عادية «ج.م» بتنزل سطر لوحدها.
  static String _pdfMoney(double value) =>
      AppFormatters.money(value).replaceAll(' ', '\u00A0');

  /// A compensating movement says what it is, not what it undoes.
  ///
  /// The reversal carries the refund category, but a company that has no such
  /// category falls back to the original one («بيع نقدي»), and then the
  /// statement shows a sale with a minus sign. The reversal is recognised by
  /// the note the database writes on it.
  /// اسم الحركة في التقرير.
  ///
  /// `categoryName` بيتقدّم على النوع في الحالات العادية، لكنه **غلط** على
  /// صفوف الاسترداد والمرتجعات: تصنيف الاسترداد المسجّل هو «بيع نقدي» زي
  /// الحركة الأصلية، فسطر الإلغاء كان بيطلع بنفس اسم البيع من غير أي إشارة
  /// إنه استرداد.
  static String _movementLabel(CashTransaction tx) {
    final String notes = tx.notes?.trim() ?? '';
    final String type = tx.sourceType;
    // سطر الاسترداد مش بيتعرف عليه من نص الملاحظات بس: قاعدة البيانات
    // بتكتب «عكس الحركة» على بعض الحركات، وفيه حركات إلغاء قديمة من غير
    // النص ده. الإشارة اللي مابتغلطش هي الاتجاه: البيع بيطلع فلوس من الدرج
    // (out)، وعكسه بيرجّعها (in). نفس الكلام لمرتجع البيع.
    // للبيع ومرتجع البيع الاتجاه هو الحكم، والنص مش حكم خالص: قاعدة البيانات
    // بتكتب «عكس الحركة» على الصف الأصلي كمان في بعض الحالات، فلو النص سبق
    // الاتجاه، البيع والاسترداد بياخدوا نفس الاسم والتقرير يبقى مش مفهوم.
    //   sale / sale_return + اتجاه in  → استرداد (الفلوس رجعت للدرج)
    //   نفس الأنواع + اتجاه out       → الحركة العادية
    // أنواع تانية (دفعات، مصروفات…) مالهاش اتجاه ثابت، فبتفضل على النص.
    // البيع النقدي بيطلع `in` (الفلوس داخلة الدرج)، وإلغاؤه بيطلع `out`.
    // مرتجع البيع العادي `out` (فلوس خارجة للعميل)، وإلغاء المرتجع `in`.
    final bool isReversal = switch (tx.sourceType) {
      'sale' => tx.direction == CashDirection.outFlow,
      'sale_return' => tx.direction == CashDirection.inFlow,
      _ => notes.startsWith('عكس الحركة'),
    };
    if (isReversal) {
      if (type == 'sale') {
        return 'استرداد نقدي — إلغاء فاتورة';
      }
      if (type == 'sale_return') {
        return 'استرداد نقدي — إلغاء مرتجع';
      }
      return 'استرداد نقدي';
    }
    if (type == 'sale_return' || type == 'customer_refund') {
      return _sourceLabel(type);
    }
    return tx.categoryName ?? _sourceLabel(type);
  }

  static String _sourceLabel(String sourceType) => switch (sourceType) {
        'sale' => 'بيع', 'sale_return' => 'مرتجع بيع', 'purchase' => 'مشتريات', 'expense' => 'مصروف', 'salary' => 'راتب', 'advance' => 'سلفة', 'manual' => 'حركة يدوية', 'shift_opening' => 'رصيد افتتاحي للوردية', _ => sourceType,
      };

  @override
  Widget build(BuildContext context) {
    final shiftAsync = ref.watch(shiftByIdProvider(widget.shiftId));
    final txAsync = ref.watch(shiftTransactionsProvider(widget.shiftId));
    final memberAsync = ref.watch(currentMemberProvider);

    final bool desktop = context.isDesktopOrWider;

    return AppShell(
      // تقرير للقراءة فقط: رجوع صريح لسجل الورديات، ومفيش أي زرار إغلاق
      // جوه الصفحة.
      appBar: desktop
          ? null
          : AppBar(
              title: const Text('تقرير الوردية'),
              leading: BackButton(
                onPressed: () => context.go(AppRouter.shiftsPath),
              ),
            ),
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      applyHorizontalPadding: !desktop,
      body: PullToRefresh(
        onRefresh: () async {
          ref.invalidate(shiftByIdProvider(widget.shiftId));
          ref.invalidate(shiftTransactionsProvider(widget.shiftId));
          await ref.read(shiftTransactionsProvider(widget.shiftId).future);
        },
        child: shiftAsync.when(
        loading: () => const AppLoader(),
        error: (e, _) => AppErrorView(
          title: 'تعذّر تحميل الوردية',
          message: 'حدث خطأ.',
          retryLabel: 'رجوع',
          onRetry: () => Navigator.pop(context),
        ),
        data: (shift) {
          final transactions = txAsync.valueOrNull ?? [];
          
          // معادلة واحدة للتطبيق كله (نفس اللي قايمة الورديات بتستخدمه).
          final ShiftTotals totals = computeShiftTotals(transactions);
          // حركات وصلت بعد القفل (بيعة/مصروف/تحصيل أوفلاين اتزامن متأخر):
          // بتتحسب على الوردية صح، بس أرقام الإقفال المخزّنة مش بتتغيّر —
          // فبنوريها بسطر بدل ما الفرق يبان من غير سبب.
          final LateMovements late = lateMovements(shift, transactions);
          // المتوقع = الافتتاحي + الصافي. الافتتاحي إقرار، مش حركة.
          final double liveExpected = totals.expectedFrom(shift.openingBalance);

          // وردية مقفولة: الأرقام اللي اتخزنت وقت الإقفال هي الحقيقة
          // (نفس اللي اتطبع واتعتمد)، فبنقراها من صف الوردية بدل ما نعيد
          // حسابها في الواجهة. وردية مفتوحة: مفيش مخزّن، فبنحسب.
          final bool closed = !shift.isOpen;
          final double expected =
              (closed ? shift.expectedClosingBalance : null) ?? liveExpected;

          // «الفعلي» هو النقدية اللي الكاشير عدّها وقت القفل، ومفيش مصدر
          // تاني ليه. وردية مفتوحة = لسه مفيش عدّ، فبيتعرض «—» بدل رقم
          // من رصيد الحساب (اللي كان بيطلع فرق وهمي).
          final double? actual = closed
              ? (shift.countedCash ?? shift.actualClosingBalance)
              : null;
          final double? diff = !closed
              ? null
              : (shift.variance ?? (actual == null ? null : actual - expected));
          final cashierName = memberAsync.valueOrNull?.displayName ?? 'موظف';

          if (context.isDesktopOrWider) {
            return _DesktopShiftReport(
              shift: shift,
              cashierName: cashierName,
              transactions: transactions,
              expected: expected,
              actual: actual,
              diff: diff,
              totals: totals,
              late: late,
              onRefresh: () async {
                ref.invalidate(shiftByIdProvider(widget.shiftId));
                ref.invalidate(shiftTransactionsProvider(widget.shiftId));
                await ref.read(shiftTransactionsProvider(widget.shiftId).future);
              },
              onPrint: () => _printReport(
                context,
                ref,
                shift,
                transactions,
                cashierName,
                expected,
                actual,
                diff,
                totals,
              ),
            );
          }

          return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              _SummaryCard(
                shift: shift,
                cashierName: cashierName,
                expected: expected,
                actual: actual,
                diff: diff,
                totals: totals,
                late: late,
                onPrint: () => _printReport(context, ref, shift, transactions,
                    cashierName, expected, actual, diff, totals),
              ),
              const SizedBox(height: AppSpacing.s16),
              Text('تفاصيل الحركات (${transactions.length})', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpacing.s8),
              if (transactions.isEmpty)
                const Text('لا توجد حركات في هذه الوردية.')
              else
                for (final tx in transactions)
                  ListTile(
                    // نفس دالة الـPDF. قبل كده الشاشة كانت بتقرأ categoryName
                    // مباشرة، فسطر الإلغاء كان بيطلع «بيع نقدي» في الشاشة
                    // بينما الـPDF والشاشة التانية بيقولوا استرداد.
                    title: Text(_movementLabel(tx)),
                    subtitle: Text('${tx.accountName} · ${AppFormatters.time(tx.transactionDate)}'),
                    trailing: Text(
                      '${tx.direction == CashDirection.inFlow ? '+' : '-'}${AppFormatters.money(tx.amount)}',
                      style: TextStyle(color: tx.direction == CashDirection.inFlow ? AppColors.successVivid : AppColors.dangerVivid, fontWeight: FontWeight.bold),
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

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.shift,
    required this.cashierName,
    required this.expected,
    required this.actual,
    required this.diff,
    required this.onPrint,
    required this.totals,
    required this.late,
  });

  final Shift shift;
  final String cashierName;
  final double expected;
  final double? actual;
  final double? diff;
  final VoidCallback onPrint;
  final ShiftTotals totals;
  final LateMovements late;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // القفل الإجباري بيسيب المعدود فاضي — الشارة بتقول كده، والمدير
            // بيسجّل المعدود من هنا (الفرق بيتحسب على الوردية دي نفسها).
            _AutoCloseNotice(shift: shift),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('الوردية: $cashierName', style: theme.textTheme.titleLarge),
                IconButton(icon: const Icon(Icons.print_outlined), tooltip: 'طباعة التقرير', onPressed: onPrint),
              ],
            ),
            Text('فُتحت: ${AppFormatters.dateTime(shift.openedAt)}', style: theme.textTheme.bodySmall),
            const Divider(),
            // نفس تفصيل شيت القفل بالحرف: الافتتاحي، بنود الدرج، صافي
            // النقد، المتوقع. رقم واحد لكل حاجة في كل الشاشات.
            ShiftCashBreakdown(
              opening: shift.float,
              totals: totals,
              expected: expected,
              // «المتوقع» بيتطبع تحت في سطر مستقل مع الفعلي والفرق.
              showExpected: false,
            ),
            const SizedBox(height: AppSpacing.s6),
            if (totals.cardIn != 0)
              _row(
                'بطاقة (مش في الدرج)',
                AppFormatters.money(totals.cardIn),
                color: Colors.blue,
              ),
            const Divider(),
            _row('المتوقع', signed(expected)),
            _row('الفعلي (المعدود)', _actualText()),
            _row('الفرق', _diffText(), isBold: true, color: (diff ?? 0) < 0 ? AppColors.dangerVivid : AppColors.successVivid),
            // وصلت بعد القفل: الأرقام فوق متخزنة وقت الإقفال، فالسطر ده
            // بيفسّر أي اختلاف بين الورقة والدرج.
            if (!late.isEmpty)
              _row(
                'حركات متأخرة بعد القفل',
                '\u2066${AppFormatters.integer(late.count)} حركة · '
                    '${AppFormatters.money(late.net)}\u2069',
                color: AppColors.dangerVivid,
              ),
          ],
        ),
      ),
    );
  }

  /// Money whose sign stays attached to the digits. The value was always
  /// right (-9.00); in an RTL paragraph the minus floated to the far side of
  /// the number and read as 9.00. Isolating the run keeps intl's own minus
  /// where it belongs without touching the calculation.
  static String signed(double value) => '\u2066${AppFormatters.money(value)}\u2069';

  String _actualText() => actual == null ? '—' : signed(actual!);

  String _diffText() => diff == null ? '—' : signed(diff!);

  Widget _row(String label, String value, {bool isBold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value, style: TextStyle(fontWeight: isBold ? FontWeight.bold : null, color: color)),
        ],
      ),
    );
  }
}

// ============================================================================
// Desktop
// ============================================================================

/// تقفيل الوردية على شاشة الويندوز: نفس أرقام تقرير الطباعة، بس في صف واحد
/// فوق وجدول حركات تحته، عشان المالك يراجع وردية في ثانية.
class _DesktopShiftReport extends StatelessWidget {
  const _DesktopShiftReport({
    required this.shift,
    required this.cashierName,
    required this.transactions,
    required this.expected,
    required this.actual,
    required this.diff,
    required this.totals,
    required this.late,
    required this.onRefresh,
    required this.onPrint,
  });

  final Shift shift;
  final String cashierName;
  final List<CashTransaction> transactions;
  final double expected;
  final double? actual;
  final double? diff;
  final ShiftTotals totals;
  final LateMovements late;
  final Future<void> Function() onRefresh;
  final VoidCallback onPrint;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool closed = !shift.isOpen;

    return CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.f5): () => onRefresh(),
          const SingleActivator(LogicalKeyboardKey.f7): onPrint,
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(context).maybePop(),
        },
        child: Focus(
          autofocus: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DesktopPageBar(
                title: 'تقرير الوردية',
                leading: <Widget>[
                  DesktopTag(label: cashierName, icon: Icons.person_outline),
                  const SizedBox(width: AppSpacing.s6),
                  DesktopTag(
                    label: closed ? 'مقفولة' : 'مفتوحة',
                    icon: closed ? Icons.lock_outline : Icons.lock_open_outlined,
                  ),
                  const SizedBox(width: AppSpacing.s6),
                  DesktopTag(
                    label: AppFormatters.dateTime(shift.openedAt),
                    icon: Icons.schedule,
                  ),
                  const SizedBox(width: AppSpacing.s6),
                  DesktopTag(
                    label: 'الافتتاحي ${AppFormatters.money(shift.float)}',
                    icon: Icons.savings_outlined,
                  ),
                ],
                actions: <Widget>[
                  DesktopBarButton(
                    icon: Icons.refresh,
                    label: 'تحديث',
                    shortcut: 'F5',
                    onPressed: () => onRefresh(),
                  ),
                  const SizedBox(width: AppSpacing.s6),
                  DesktopBarButton(
                    icon: Icons.ios_share,
                    label: 'طباعة',
                    shortcut: 'F7',
                    onPressed: onPrint,
                  ),
                  const SizedBox(width: AppSpacing.s6),
                  DesktopBarButton(
                    icon: Icons.arrow_forward,
                    label: 'رجوع',
                    shortcut: 'Esc',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              DesktopKpiStrip(
                items: <DesktopKpi>[
                  // الشريط للمجاميع بس؛ تفصيل البنود في اللوحة اللي على
                  // الشمال، عشان الشريط ما يتقصّش على 1366.
                  DesktopKpi(
                    'صافي النقد',
                    AppFormatters.money(totals.netCash),
                  ),
                  DesktopKpi(
                    'المتوقع',
                    AppFormatters.money(expected),
                    tone: DesktopKpiTone.primary,
                    emphasized: true,
                  ),
                  DesktopKpi(
                    'المعدود',
                    actual == null ? '—' : AppFormatters.money(actual!),
                  ),
                  DesktopKpi(
                    'الفرق',
                    diff == null ? '—' : AppFormatters.money(diff!),
                    tone: diff == null
                        ? DesktopKpiTone.neutral
                        : (diff!.abs() > 0.001
                            ? DesktopKpiTone.danger
                            : DesktopKpiTone.success),
                  ),
                  if (!late.isEmpty)
                    DesktopKpi(
                      'حركات متأخرة',
                      '${AppFormatters.integer(late.count)} · '
                          '${AppFormatters.money(late.net)}',
                      tone: DesktopKpiTone.danger,
                    ),
                ],
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: <Widget>[
                            Text(
                              'تفاصيل الحركات',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.s8),
                            Text(
                              '${transactions.length} حركة',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: DesktopTable(
                          fillHeight: true,
                          columns: const <DesktopTableColumn>[
                            DesktopTableColumn(label: 'الوقت', flex: 2),
                            DesktopTableColumn(label: 'الحركة', flex: 4),
                            DesktopTableColumn(label: 'الحساب', flex: 2),
                            DesktopTableColumn(
                              label: 'المبلغ',
                              flex: 2,
                              align: TextAlign.end,
                            ),
                          ],
                          rows: <List<String>>[
                            for (final CashTransaction tx in transactions)
                              <String>[
                                AppFormatters.time(tx.transactionDate),
                                _ShiftReportPageState._movementLabel(tx),
                                tx.accountName,
                                tx.direction == CashDirection.inFlow
                                    ? '+${AppFormatters.money(tx.amount)}'
                                    : '-${AppFormatters.money(tx.amount)}',
                              ],
                          ],
                          rowHeight: 28,
                          emptyMessage: 'لا توجد حركات في هذه الوردية.',
                        ),
                      ),
                    ],
                  )),
                      const SizedBox(width: AppSpacing.s8),
                      SizedBox(
                        width: 300,
                        child: DesktopPanel(
                          title: 'تفصيل النقد',
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                ShiftCashBreakdown(
                                  opening: shift.float,
                                  totals: totals,
                                  expected: expected,
                                  dense: true,
                                ),
                                if (totals.cardIn != 0) ...<Widget>[
                                  const SizedBox(height: AppSpacing.s6),
                                  Row(
                                    children: <Widget>[
                                      Text(
                                        'بطاقة (مش في الدرج)',
                                        style: deskText(
                                          size: Desk.smallFontSize,
                                          color: DeskColors.info,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        AppFormatters.money(totals.cardIn),
                                        style: deskText(
                                          size: Desk.fontSize,
                                          weight: FontWeight.w700,
                                          tabular: true,
                                          color: DeskColors.info,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: AppSpacing.s10),
                                Divider(
                                  height: 1,
                                  color: scheme.outlineVariant,
                                ),
                                const SizedBox(height: AppSpacing.s8),
                                for (final (String, String) row in <(String, String)>[
                                  (
                                    'المعدود',
                                    actual == null
                                        ? '—'
                                        : AppFormatters.money(actual!),
                                  ),
                                  (
                                    'الفرق',
                                    diff == null
                                        ? '—'
                                        : AppFormatters.money(diff!),
                                  ),
                                ])
                                  Padding(
                                    padding:
                                        const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      children: <Widget>[
                                        Text(
                                          row.$1,
                                          style: deskText(
                                            size: Desk.fontSize,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          row.$2,
                                          style: deskText(
                                            size: Desk.fontSize,
                                            weight: FontWeight.w800,
                                            tabular: true,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const DesktopShortcutBar(
                hints: <(String, String)>[
                  ('F5', 'تحديث'),
                  ('F7', 'طباعة'),
                  ('Esc', 'رجوع'),
                ],
              ),
            ],
        ),
      ),
    );
  }
}

/// شارة «اتقفلت إجباريًا قبل اليوم الجديد» + تسجيل المعدود بعد القفل.
///
/// القفل الإجباري بيسيب `counted_cash` و`variance` فاضيين (NULL) عشان الفرق
/// ما يتصفّرش. المدير/المالك بيسجّل المعدود هنا، و`record_late_shift_count`
/// بتحسب الفرق على نفس الوردية — مش على وردية النهاردة.
class _AutoCloseNotice extends ConsumerWidget {
  const _AutoCloseNotice({required this.shift});

  final Shift shift;

  Future<void> _recordCount(BuildContext context, WidgetRef ref) async {
    final double? counted = await showDialog<double>(
      context: context,
      builder: (BuildContext ctx) =>
          _LateCountDialog(expected: shift.expectedClosingBalance),
    );
    if (counted == null || !context.mounted) return;

    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(cashRepositoryProvider)
          .recordLateShiftCount(shiftId: shift.id, countedCash: counted);
      ref.invalidate(shiftByIdProvider(shift.id));
      messenger.showSnackBar(
        const SnackBar(content: Text('اتسجّل المعدود — الفرق اتحسب على الوردية دي')),
      );
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذّر تسجيل المعدود — جرّب تاني')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!shift.isAutoClosed) {
      return const SizedBox.shrink();
    }
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final CompanyMember? member =
        ref.watch(currentMemberProvider).valueOrNull;
    final bool canCount = member != null && member.canManageMembers;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.circular(AppRadius.r12),
          border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(Icons.lock_clock,
                      size: 18, color: AppColors.warning),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: Text(
                      'اتقفلت تلقائيًا قبل اليوم الجديد',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s6),
              Text(
                shift.awaitsCount
                    ? 'المعدود لسه ما اتسجلش، والفرق مفتوح. سجّله عشان الفرق يتحسب على الوردية دي.'
                    : 'المعدود اتسجل بعد القفل، والفرق محسوب على الوردية دي.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              if (shift.awaitsCount && canCount) ...<Widget>[
                const SizedBox(height: AppSpacing.s8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppButton(
                    label: 'سجّل المعدود',
                    icon: Icons.edit_note,
                    variant: AppButtonVariant.outline,
                    size: AppButtonSize.small,
                    onPressed: () => _recordCount(context, ref),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// خانة واحدة: المعدود. المتوقع معروض جنبها عشان الفرق يبان قبل الحفظ.
class _LateCountDialog extends StatefulWidget {
  const _LateCountDialog({required this.expected});

  final double? expected;

  @override
  State<_LateCountDialog> createState() => _LateCountDialogState();
}

class _LateCountDialogState extends State<_LateCountDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final double? value = double.tryParse(
      readPastedNumber(_controller.text).normalized.trim(),
    );
    if (value == null || value < 0) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final double? expected = widget.expected;
    return AlertDialog(
      title: const Text('سجّل المعدود'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            expected == null
                ? 'المتوقع مش متسجل.'
                : 'المتوقع: ${AppFormatters.money(expected)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.s8),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'المعدود في الدرج',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: <Widget>[
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(label: 'حفظ', onPressed: _submit),
      ],
    );
  }
}
