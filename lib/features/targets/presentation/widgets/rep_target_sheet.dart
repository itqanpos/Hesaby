// lib/features/targets/presentation/widgets/rep_target_sheet.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/utils/formatters.dart';
import '../../data/repositories/targets_repository.dart';
import '../../domain/entities/rep_target_info.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/money/latin_digits_formatter.dart';

/// نوع الإعداد اللي بيتعدّل من الشيت.
enum _TargetKind {
  monthlyTarget('monthly_target', 'مبلغ شهري'),
  netSalesCommission('net_sales_commission', 'نسبة من صافي البيع'),
  none('none', 'بدون');

  const _TargetKind(this.value, this.label);

  final String value;
  final String label;
}

/// تعديل هدف الشهر ونسبة العمولة لمندوب واحد.
///
/// الكتابة بتمر على `set_rep_target` / `clear_rep_target` في الداتابيز، وهي
/// اللي بتتحقق من الصلاحية (مالك/أدمن/مدير) وبتكتب صف بتاريخ الشهر، فالشهور
/// اللي فاتت مش بتتغير.
class RepTargetSheet extends StatefulWidget {
  const RepTargetSheet({
    super.key,
    required this.companyId,
    required this.salesRepId,
    required this.repName,
    this.repository,
  });

  final String companyId;
  final String salesRepId;
  final String repName;
  final TargetsRepository? repository;

  static Future<bool?> show(
    BuildContext context, {
    required String companyId,
    required String salesRepId,
    required String repName,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => RepTargetSheet(
        companyId: companyId,
        salesRepId: salesRepId,
        repName: repName,
      ),
    );
  }

  @override
  State<RepTargetSheet> createState() => _RepTargetSheetState();
}

class _RepTargetSheetState extends State<RepTargetSheet> {
  late final TargetsRepository _repo =
      widget.repository ?? TargetsRepository(Supabase.instance.client);
  final TextEditingController _value = TextEditingController();

  _TargetKind _kind = _TargetKind.monthlyTarget;
  RepTargetInfo? _info;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final RepTargetInfo info = await _repo.load(
        companyId: widget.companyId,
        salesRepId: widget.salesRepId,
      );
      if (!mounted) return;
      setState(() {
        _info = info;
        _loading = false;
        _kind = info.commissionRate > 0 && info.target <= 0
            ? _TargetKind.netSalesCommission
            : _TargetKind.monthlyTarget;
        _value.text = _kind == _TargetKind.netSalesCommission
            ? _trim(info.commissionRate)
            : _trim(info.target);
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = translateTargetsError(error);
      });
    }
  }

  static String _trim(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }

  Future<void> _save() async {
    final double? parsed = double.tryParse(_value.text.trim());

    if (_kind != _TargetKind.none) {
      if (parsed == null || parsed < 0) {
        setState(() => _error = 'اكتب رقم صحيح أكبر من أو يساوي صفر.');
        return;
      }
      if (_kind == _TargetKind.netSalesCommission && parsed > 100) {
        setState(() => _error = 'النسبة لازم تكون بين 0 و 100.');
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      if (_kind == _TargetKind.none) {
        await _repo.clearTarget(
          companyId: widget.companyId,
          salesRepId: widget.salesRepId,
          kind: _TargetKind.monthlyTarget.value,
        );
        await _repo.clearTarget(
          companyId: widget.companyId,
          salesRepId: widget.salesRepId,
          kind: _TargetKind.netSalesCommission.value,
        );
      } else {
        await _repo.setTarget(
          companyId: widget.companyId,
          salesRepId: widget.salesRepId,
          kind: _kind.value,
          amount: _kind == _TargetKind.monthlyTarget ? parsed : null,
          rate: _kind == _TargetKind.netSalesCommission ? parsed : null,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = translateTargetsError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.s16,
        right: AppSpacing.s16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'الهدف والعمولة — ${widget.repName}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.s4),
            Text(
              'التغيير بيسري من أول الشهر الحالي. الشهور اللي فاتت مش بتتغير.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.s24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_info != null) ...<Widget>[
              _ProgressBlock(info: _info!),
              const SizedBox(height: AppSpacing.s20),
            ],
            Text(
              'النوع',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final _TargetKind kind in _TargetKind.values)
                  ChoiceChip(
                    label: Text(kind.label),
                    selected: _kind == kind,
                    onSelected: (_) {
                      setState(() {
                        _kind = kind;
                        _error = null;
                      });
                    },
                  ),
                ChoiceChip(
                  label: const Text('أنواع تانية — قريبًا'),
                  selected: false,
                  onSelected: null,
                ),
              ],
            ),
            if (_kind != _TargetKind.none) ...<Widget>[
              const SizedBox(height: AppSpacing.s16),
              TextField(
                controller: _value,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: <TextInputFormatter>[
                  const LatinDigitsFormatter(),
                ],
                decoration: InputDecoration(
                  labelText: _kind == _TargetKind.monthlyTarget
                      ? AppFormatters.withCurrencyUnit('الهدف الشهري')
                      : 'النسبة من صافي البيع (%)',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: AppSpacing.s12),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.error,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.s20),
            FilledButton(
              onPressed: _saving || _loading ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ'),
            ),
          ],
        ),
      ),
    );
  }
}

/// الأرقام اللي المندوب شايفها في التطبيق، بنفس الحساب.
class _ProgressBlock extends StatelessWidget {
  const _ProgressBlock({required this.info});

  final RepTargetInfo info;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.s14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withAlpha(120),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'الشهر ${info.currentMonth}',
                  style: theme.textTheme.labelLarge,
                ),
              ),
              Text(
                AppFormatters.percent(info.progressPercent),
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: info.achieved ? scheme.primary : scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: info.progress,
              minHeight: 8,
            ),
          ),
          const SizedBox(height: AppSpacing.s12),
          _Line(
            label: 'الهدف',
            value: info.hasTarget
                ? AppFormatters.money(info.target)
                : 'مفيش هدف متسجل',
          ),
          _Line(label: 'صافي البيع', value: AppFormatters.money(info.currentNetSales)),
          _Line(
            label: 'المتبقي',
            value: info.hasTarget ? AppFormatters.money(info.remaining) : '—',
          ),
          _Line(
            label: 'الأيام المتبقية',
            value: '${info.daysRemaining}',
          ),
          _Line(
            label: 'نسبة العمولة',
            value: '${_trimRate(info.commissionRate)}%',
          ),
          _Line(
            label: 'العمولة المستحقة',
            value: AppFormatters.money(info.commissionAmount),
          ),
        ],
      ),
    );
  }

  static String _trimRate(double rate) {
    if (rate == rate.roundToDouble()) return rate.toStringAsFixed(0);
    return rate.toStringAsFixed(2);
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s3),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
