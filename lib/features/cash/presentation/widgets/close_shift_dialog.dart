// lib/features/cash/presentation/widgets/close_shift_dialog.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/number_input_formatter.dart';
import '../../../../core/money/pasted_number.dart';
import '../../../../core/network/operation_trigger.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/repositories/cash_repository.dart';
import '../pages/shift_display_labels.dart';
import '../providers/cash_providers.dart';
import 'shift_cash_breakdown.dart';
import 'shift_person.dart';
import '../../../../shared/utils/server_error_message.dart';

/// شيت قفل الوردية: الافتتاحي، وكل بند حرّك الدرج، وصافي النقد، والمتوقع،
/// وبعدهم المعدود والفرق.
///
/// على الموبايل بيطلع من تحت (زي التصميم المعتمد)، وعلى الديسكتوب نافذة في
/// النص. الأرقام كلها من [`shiftSummaryProvider`] — نفس اللي الشاشة والتقرير
/// بيقروا منه، مفيش حساب تاني هنا.
Future<Shift?> showCloseShiftDialog({
  required BuildContext context,
  required Shift shift,
}) {
  if (isDeskLayout(context)) {
    return showDialog<Shift>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: _CloseShiftSheet(shift: shift, inDialog: true),
        ),
      ),
    );
  }
  return showModalBottomSheet<Shift>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    builder: (BuildContext ctx) => _CloseShiftSheet(shift: shift),
  );
}

/// يقفل وردية بالمعرّف الصريح ويحدّث كل اللي بيعتمد على الحركة.
///
/// مشترك بين شيت الموبايل ولوحة الديسكتوب، عشان القفل يبقى له طريق واحد:
/// نفس النداء، ونفس الريفريش، ونفس رسائل الخطأ.
Future<Shift> submitShiftClose(
  WidgetRef ref, {
  required Shift shift,
  required double countedCash,
  String? notes,
}) async {
  // بالمعرّف الصريح: المدير بيقفل وردية غيره، مش ورديته هو.
  final Shift closed = await ref.read(cashRepositoryProvider).closeShift(
        shiftId: shift.id,
        countedCash: countedCash,
        notes: notes,
      );
  ref.invalidate(todayShiftsProvider);
  ref.invalidate(openShiftsProvider);
  ref.invalidate(activeShiftProvider);
  ref.invalidate(treasuryBalancesProvider);
  ref.invalidate(drawerCashProvider);
  // قفل وردية مش حركة فلوس، فالحسابات ما بتتغيرش؛ اللي بيتغير حالة الوردية
  // والدرج. اللي بيتأثر بيتحدّث هنا صراحةً.
  ref.invalidate(cashOverviewProvider);
  ref.invalidate(cashDayTotalsProvider);
  ref.invalidate(cashTransactionsProvider);
  // قفل وردية يوم سابق بيفكّ طابور العمليات اللي كان مستني.
  await ref.read(operationTriggerProvider).triggerIfPossible();
  return closed;
}

/// رسالة الخطأ من إقفال وردية. القاعدة بترفض غير صاحب الوردية أو مدير.
String closeShiftErrorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is CashException) {
    final String raw = (error.cause ?? '').toString().toLowerCase();
    if (raw.contains('shift_not_yours')) {
      return 'مش صلاحيتك تقفل وردية حد تاني — صاحبها أو مدير/مالك بس.';
    }
    if (raw.contains('shift_already_closed')) {
      return 'الوردية دي اتقفلت خلاص. حدّث الشاشة.';
    }
    return switch (error.type) {
      CashFailureType.network => 'تعذّر الاتصال بالخادم.',
      CashFailureType.unauthorized => 'لا تملك صلاحية إغلاق الوردية.',
      CashFailureType.notFound => 'الوردية غير موجودة.',
      CashFailureType.invalidInput => 'تحقق من المبلغ المُدخل.',
      CashFailureType.invalidResponse => 'تعذّر قراءة البيانات.',
      CashFailureType.shiftRequired =>
        'لا يمكن تسجيل الحركة بدون وردية مفتوحة. افتح وردية ثم أعد المحاولة.',
      CashFailureType.unknown => 'حدث خطأ غير متوقع.',
    };
  }
  return 'تعذّر إغلاق الوردية. حاول مرة أخرى.';
}

class _CloseShiftSheet extends ConsumerStatefulWidget {
  const _CloseShiftSheet({required this.shift, this.inDialog = false});

  final Shift shift;
  final bool inDialog;

  @override
  ConsumerState<_CloseShiftSheet> createState() => _CloseShiftSheetState();
}

class _CloseShiftSheetState extends ConsumerState<_CloseShiftSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _actualController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  bool _isSubmitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // الفرق بيتحدّث وأنت بتكتب، مش بعد الحفظ.
    _actualController.addListener(_onTyped);
  }

  void _onTyped() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _actualController.removeListener(_onTyped);
    _actualController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit(double expected) async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final double actual =
        double.tryParse(readPastedNumber(_actualController.text).normalized.trim()) ??
            0;
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      final Shift closed = await submitShiftClose(
        ref,
        shift: widget.shift,
        countedCash: actual,
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(closed);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = closeShiftErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Shift shift = widget.shift;

    // نفس مصدر الشاشة والتقرير: الافتتاحي + صافي حركات الوردية.
    final AsyncValue<ShiftSummary> summaryAsync =
        ref.watch(shiftSummaryProvider((
      shiftId: shift.id,
      openingBalance: shift.openingBalance,
    )));
    final ShiftSummary? summary = summaryAsync.valueOrNull;
    final double? expected = summary?.expected ??
        (shift.isOpen ? null : shift.expectedClosingBalance);

    final double? counted = double.tryParse(
      readPastedNumber(_actualController.text).normalized.trim(),
    );
    final double? difference =
        (counted == null || expected == null) ? null : counted - expected;
    final ShiftDifferenceKind? differenceKind =
        shiftDifferenceKindOf(difference);

    final ShiftPerson person = shiftPersonOf(ref, shift);
    final bool previousDay = shift.isFromPreviousDay(DateTime.now());

    final Widget content = Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _header(theme, person, previousDay),
          const SizedBox(height: AppSpacing.s14),
          if (summary == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                summaryAsync.hasError
                    ? 'تعذّر حساب المتوقع من حركات الوردية. أعد المحاولة قبل الإغلاق.'
                    : 'جارٍ حساب المتوقع من حركات الوردية…',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: summaryAsync.hasError ? scheme.error : null,
                ),
              ),
            )
          else
            ShiftCashBreakdown(
              opening: shift.float,
              totals: summary.totals,
              expected: summary.expected,
            ),
          const SizedBox(height: AppSpacing.s18),
          Text(
            'النقدية الفعلية (المعدود)',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.s6),
          TextFormField(
            controller: _actualController,
            enabled: !_isSubmitting,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              PasteSafeNumberInputFormatter(),
            ],
            textAlign: TextAlign.start,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              hintText: '0.00',
              border: const OutlineInputBorder(),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              suffixText: AppFormatters.amountSymbol,
            ),
            validator: (String? v) {
              final double? d = double.tryParse(
                readPastedNumber(v ?? '').normalized.trim(),
              );
              if (d == null || d < 0) return 'أدخل مبلغاً صحيحاً';
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.s12),
          _differenceBox(theme, difference, differenceKind),
          const SizedBox(height: AppSpacing.s8),
          Text(
            'الفرق بيتسجل زي ما هو — مفيش قفل أوتوماتيك.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.s16),
          Text('ملاحظات (اختياري)', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.s6),
          TextFormField(
            controller: _notesController,
            enabled: !_isSubmitting,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: AppFormatters.showCurrencySymbol
                  ? 'مثال: فرق فكة 18 ${AppFormatters.currencySymbol}'
                  : 'مثال: فرق فكة 18',
              border: const OutlineInputBorder(),
            ),
          ),
          if (summaryAsync.hasError || _error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.s12),
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.error_outline, color: scheme.onErrorContainer),
                    const SizedBox(width: AppSpacing.s8),
                    Expanded(
                      child: Text(
                        _error ??
                            'تعذّر حساب المتوقع من حركات الوردية. أعد المحاولة قبل الإغلاق.',
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.s18),
          Row(
            children: <Widget>[
              Expanded(
                child: AppButton(
                  label: 'إلغاء',
                  variant: AppButtonVariant.outline,
                  onPressed: _isSubmitting
                      ? null
                      : () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: AppSpacing.s10),
              Expanded(
                flex: 2,
                child: AppButton(
                  label: 'تأكيد القفل',
                  icon: Icons.lock_outline,
                  isLoading: _isSubmitting,
                  // مفيش قفل قبل ما المتوقع يبان، ومفيش قفل قبل ما الكاشير
                  // يكتب المعدود. الحقل الفاضي مش صفر: الصفر قيمة صحيحة
                  // (درج فاضي) وبتتحسب عجزًا كاملًا، أما الفاضي معناه «لسه
                  // ما عدّش» — فالتأكيد مقفول لحد ما يدخل رقم.
                  onPressed: _isSubmitting ||
                          expected == null ||
                          counted == null
                      ? null
                      : () => _submit(expected),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (widget.inDialog) {
      return Padding(padding: const EdgeInsets.all(18), child: content);
    }

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: AppSpacing.s14),
              content,
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData theme, ShiftPerson person, bool previousDay) {
    final ColorScheme scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    person.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (previousDay) const ShiftPreviousDayChip(),
                ],
              ),
              const SizedBox(height: AppSpacing.s2),
              Text(
                '${person.role} · فتحت ${AppFormatters.dateTime(widget.shift.openedAt)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.s10),
        ShiftRoleAvatar(isRep: person.isRep),
      ],
    );
  }

  Widget _differenceBox(
    ThemeData theme,
    double? difference,
    ShiftDifferenceKind? kind,
  ) {
    final Color color = shiftDifferenceColor(context, kind);
    final Color background = shiftDifferenceBackground(context, kind);
    final String label = shiftDifferenceLabel(kind);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: <Widget>[
          Text(
            kind == null ? 'الفرق' : 'الفرق ($label)',
            style: theme.textTheme.titleSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          if (difference != null) ...<Widget>[
            Icon(shiftDifferenceIcon(kind), size: 16, color: color),
            const SizedBox(width: AppSpacing.s4),
            Text(
              AppFormatters.money(difference.abs()),
              style: theme.textTheme.titleMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ]
          else
            Text(
              '—',
              style: theme.textTheme.titleMedium?.copyWith(color: color),
            ),
        ],
      ),
    );
  }
}
