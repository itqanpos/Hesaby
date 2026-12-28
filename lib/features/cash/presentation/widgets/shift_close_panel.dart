// lib/features/cash/presentation/widgets/shift_close_panel.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/number_input_formatter.dart';
import '../../../../core/money/pasted_number.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/cash_entities.dart';
import '../pages/shift_display_labels.dart';
import '../providers/cash_providers.dart';
import 'close_shift_dialog.dart';
import 'shift_cash_breakdown.dart';
import 'shift_person.dart';

/// لوحة «قفل وردية» على الديسكتوب: نفس أرقام شيت الموبايل جنب جدول الورديات،
/// عشان المدير يقفل من غير ما يسيب الشاشة.
class ShiftClosePanel extends ConsumerStatefulWidget {
  const ShiftClosePanel({super.key, required this.shift, this.onClosed});

  final Shift? shift;
  final ValueChanged<Shift>? onClosed;

  @override
  ConsumerState<ShiftClosePanel> createState() => _ShiftClosePanelState();
}

class _ShiftClosePanelState extends ConsumerState<ShiftClosePanel> {
  final TextEditingController _countedController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _countedController.addListener(_onTyped);
  }

  void _onTyped() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _countedController.removeListener(_onTyped);
    _countedController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit(Shift shift, double expected) async {
    final double? counted = double.tryParse(
      readPastedNumber(_countedController.text).normalized.trim(),
    );
    if (counted == null || counted < 0) {
      setState(() => _error = 'أدخل مبلغاً صحيحاً في النقدية الفعلية.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    Shift? closed;
    try {
      closed = await submitShiftClose(
        ref,
        shift: shift,
        countedCash: counted,
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
      );
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = closeShiftErrorMessage(e);
      });
      return;
    }
    // الوردية اتقفلت في القاعدة: تحديث الواجهة بعدين، مش جوه الـtry.
    if (!mounted) return;
    _countedController.clear();
    _notesController.clear();
    setState(() => _submitting = false);
    widget.onClosed?.call(closed);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Shift? shift = widget.shift;

    return Container(
      decoration: deskPanelDecoration(context),
      padding: const EdgeInsets.all(10),
      child: shift == null
          ? Center(
              child: Text(
                'اختار وردية من الجدول لقفلها.',
                style: deskText(size: Desk.fontSize, color: scheme.onSurfaceVariant),
              ),
            )
          : _body(theme, shift),
    );
  }

  Widget _body(ThemeData theme, Shift shift) {
    final ColorScheme scheme = theme.colorScheme;
    final AsyncValue<ShiftSummary> summaryAsync = ref.watch(
      shiftSummaryProvider((
        shiftId: shift.id,
        openingBalance: shift.openingBalance,
      )),
    );
    final ShiftSummary? summary = summaryAsync.valueOrNull;
    final double? expected = summary?.expected;
    final ShiftPerson person = shiftPersonOf(ref, shift);
    final bool previousDay = shift.isFromPreviousDay(DateTime.now());

    final double? counted = double.tryParse(
      readPastedNumber(_countedController.text).normalized.trim(),
    );
    final double? difference =
        (counted == null || expected == null) ? null : counted - expected;
    final ShiftDifferenceKind? kind = shiftDifferenceKindOf(difference);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                'قفل وردية',
                style: deskText(
                  size: Desk.titleFontSize,
                  weight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              if (previousDay)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: DeskColors.warningBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'من يوم سابق',
                    style: deskText(
                      size: Desk.smallFontSize,
                      color: DeskColors.warning,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s6),
          Text(
            '${person.name} · ${person.role}',
            style: deskText(
              size: Desk.fontSize,
              weight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          Text(
            'فتحت ${AppFormatters.dateTime(shift.openedAt)}',
            style: deskText(
              size: Desk.smallFontSize,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.s10),
          if (summary == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                summaryAsync.hasError
                    ? 'تعذّر حساب المتوقع من حركات الوردية.'
                    : 'جارٍ حساب المتوقع…',
                style: deskText(
                  size: Desk.smallFontSize,
                  color: summaryAsync.hasError
                      ? scheme.error
                      : scheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ShiftCashBreakdown(
              opening: shift.float,
              totals: summary.totals,
              expected: summary.expected,
              dense: true,
            ),
          const SizedBox(height: AppSpacing.s12),
          Text(
            'النقدية الفعلية (المعدود)',
            style: deskText(
              size: Desk.fontSize,
              weight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
          TextField(
            controller: _countedController,
            enabled: !_submitting,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              PasteSafeNumberInputFormatter(),
            ],
            style: deskText(
              size: 15,
              weight: FontWeight.w800,
              tabular: true,
            ),
            decoration: InputDecoration(
              isDense: true,
              hintText: '0.00',
              suffixText: AppFormatters.amountSymbol,
              border: const OutlineInputBorder(),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: shiftDifferenceBackground(context, kind),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: <Widget>[
                Text(
                  kind == null ? 'الفرق' : 'الفرق (${shiftDifferenceLabel(kind)})',
                  style: deskText(
                    size: Desk.smallFontSize,
                    weight: FontWeight.w700,
                    color: shiftDifferenceColor(context, kind),
                  ),
                ),
                const Spacer(),
                if (difference != null)
                  Icon(
                    shiftDifferenceIcon(kind),
                    size: 14,
                    color: shiftDifferenceColor(context, kind),
                  ),
                const SizedBox(width: AppSpacing.s4),
                Text(
                  difference == null
                      ? '—'
                      : AppFormatters.money(difference.abs()),
                  style: deskText(
                    size: Desk.fontSize,
                    weight: FontWeight.w800,
                    tabular: true,
                    color: shiftDifferenceColor(context, kind),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            'الفرق بيتسجل زي ما هو — مفيش قفل أوتوماتيك.',
            style: deskText(
              size: Desk.smallFontSize,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          TextField(
            controller: _notesController,
            enabled: !_submitting,
            maxLines: 2,
            style: deskText(size: Desk.fontSize),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'ملاحظات (اختياري)',
              border: OutlineInputBorder(),
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.s8),
            Text(
              _error!,
              style: deskText(
                size: Desk.smallFontSize,
                color: scheme.error,
                weight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.s10),
          AppButton(
            label: 'تأكيد القفل',
            icon: Icons.lock_outline,
            expanded: true,
            isLoading: _submitting,
            // نفس قاعدة الشيت: الحقل الفاضي مش صفر، فالتأكيد مقفول لحد ما
            // الكاشير يكتب المعدود.
            onPressed: _submitting || expected == null || counted == null
                ? null
                : () => _submit(shift, expected),
          ),
        ],
      ),
    );
  }
}
