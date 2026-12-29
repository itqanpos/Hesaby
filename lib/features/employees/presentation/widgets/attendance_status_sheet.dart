// lib/features/employees/presentation/widgets/attendance_status_sheet.dart
//
// تسجيل حالة موظف في يوم: الحالة + وقت الحضور + وقت الانصراف.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInputFormatter;

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/attendance_record.dart';
import '../../domain/entities/employee.dart';
import '../../../../core/money/latin_digits_formatter.dart';

/// نتيجة الشيت: الحالة المطلوبة والأوقات.
class AttendanceSheetResult {
  const AttendanceSheetResult({
    required this.status,
    required this.checkInTime,
    required this.checkOutTime,
    this.overtimeHours = 0,
  });

  final AttendanceStatus status;
  final DateTime? checkInTime;
  final DateTime? checkOutTime;

  /// ساعات العمل الإضافي اللي الكاشير كتبها في الشيت.
  final double overtimeHours;
}

Future<AttendanceSheetResult?> showAttendanceStatusSheet({
  required BuildContext context,
  required Employee employee,
  required AttendanceRecord? record,
  required DateTime date,
}) {
  return showModalBottomSheet<AttendanceSheetResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext ctx) => _AttendanceStatusSheet(
      employee: employee,
      record: record,
      date: date,
    ),
  );
}

class _AttendanceStatusSheet extends StatefulWidget {
  const _AttendanceStatusSheet({
    required this.employee,
    required this.record,
    required this.date,
  });

  final Employee employee;
  final AttendanceRecord? record;
  final DateTime date;

  @override
  State<_AttendanceStatusSheet> createState() => _AttendanceStatusSheetState();
}

class _AttendanceStatusSheetState extends State<_AttendanceStatusSheet> {
  late AttendanceStatus _status = widget.record?.status ?? AttendanceStatus.present;
  late DateTime? _checkIn = widget.record?.checkInTime;
  late DateTime? _checkOut = widget.record?.checkOutTime;
  late final TextEditingController _overtimeCtrl = TextEditingController(
    text: (widget.record?.overtimeHours ?? 0) > 0
        ? _fmtOvertime(widget.record!.overtimeHours)
        : '0',
  );

  @override
  void dispose() {
    _overtimeCtrl.dispose();
    super.dispose();
  }

  bool get _needsTime =>
      _status == AttendanceStatus.present || _status == AttendanceStatus.late;

  Color _color(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return AppColors.success;
      case AttendanceStatus.absent:
        return AppColors.danger;
      case AttendanceStatus.late:
        return AppColors.warning;
      case AttendanceStatus.leave:
        return AppColors.info;
    }
  }

  Future<void> _pickTime({required bool checkIn}) async {
    final DateTime? current = checkIn ? _checkIn : _checkOut;
    final DateTime initial = current ?? DateTime.now();
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: checkIn ? 'وقت الحضور' : 'وقت الانصراف',
    );
    if (picked == null || !mounted) return;
    final DateTime value = DateTime(
      widget.date.year,
      widget.date.month,
      widget.date.day,
      picked.hour,
      picked.minute,
    );
    setState(() {
      if (checkIn) {
        _checkIn = value;
      } else {
        _checkOut = value;
      }
    });
  }

  /// 2.0 → «2»، 2.5 → «2.5» — نفس شكل باقي خانات الأرقام في الشاشة.
  static String _fmtOvertime(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s16,
          AppSpacing.s0,
          AppSpacing.s16,
          AppSpacing.s16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: AppSpacing.s18,
                  child: Text(
                    widget.employee.fullName.trim().isEmpty
                        ? '؟'
                        : widget.employee.fullName.characters.first,
                  ),
                ),
                const SizedBox(width: AppSpacing.s10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        widget.employee.fullName,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      if (widget.employee.position != null)
                        Text(
                          'الوظيفة: ${widget.employee.position}',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: AppColors.meta),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            Row(
              children: <Widget>[
                for (final AttendanceStatus status in AttendanceStatus.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                          end: AppSpacing.s4),
                      child: InkWell(
                        onTap: () => setState(() {
                          _status = status;
                          if (status == AttendanceStatus.present ||
                              status == AttendanceStatus.late) {
                            _checkIn ??= DateTime.now();
                          }
                        }),
                        borderRadius: BorderRadius.circular(AppRadius.r8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.s8),
                          decoration: BoxDecoration(
                            color: _status == status
                                ? _color(status).withValues(alpha: 0.12)
                                : null,
                            borderRadius: BorderRadius.circular(AppRadius.r8),
                            border: Border.all(
                              color: _status == status
                                  ? _color(status)
                                  : theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              status.label,
                              style: TextStyle(
                                fontSize: AppFontSize.f12,
                                fontWeight: FontWeight.w700,
                                color: _status == status
                                    ? _color(status)
                                    : AppColors.meta,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (_needsTime) ...<Widget>[
              const SizedBox(height: AppSpacing.s12),
              _TimeRow(
                label: 'وقت الحضور',
                value: _checkIn,
                onTap: () => _pickTime(checkIn: true),
              ),
              const SizedBox(height: AppSpacing.s6),
              _TimeRow(
                label: 'وقت الانصراف',
                value: _checkOut,
                onTap: () => _pickTime(checkIn: false),
              ),
              const SizedBox(height: AppSpacing.s8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s10,
                  vertical: AppSpacing.s4,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.r8),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Row(
                  children: <Widget>[
                    Text(
                      'ساعات إضافي',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.meta),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 80,
                      child: TextField(
                        controller: _overtimeCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        // أرقام بس — نفس قاعدة باقي خانات الشيت.
                        inputFormatters: <TextInputFormatter>[
                          const LatinDigitsFormatter(),
                        ],
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontSize: AppFontSize.f13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                        decoration: const InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          filled: false,
                          hintText: '0',
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s6),
                    Text(
                      'ساعة',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.meta),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.s12),
            SizedBox(
              height: AppColors.sizeActionButton,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(
                  AttendanceSheetResult(
                    status: _status,
                    checkInTime: _needsTime ? _checkIn : null,
                    checkOutTime: _needsTime ? _checkOut : null,
                    overtimeHours: _needsTime
                        ? (double.tryParse(_overtimeCtrl.text.trim()) ?? 0)
                        : 0,
                  ),
                ),
                child: const Text('حفظ'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final DateTime? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.r8),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s10,
          vertical: AppSpacing.s10,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.r8),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          children: <Widget>[
            Text(label,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.meta)),
            const Spacer(),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                value == null
                    ? '—'
                    : '${value!.hour.toString().padLeft(2, '0')}:'
                        '${value!.minute.toString().padLeft(2, '0')}',
                style: TextStyle(
                  fontSize: AppFontSize.f13,
                  fontWeight: FontWeight.w700,
                  color: value == null ? AppColors.meta : AppColors.ink,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s6),
            const Icon(Icons.schedule, size: AppSpacing.s18, color: AppColors.meta),
          ],
        ),
      ),
    );
  }
}
