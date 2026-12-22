import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_text_field.dart';

/// إحداثيات العميل اللي رجعت من الجهاز.
typedef ResolvedLocation = ({double latitude, double longitude});

/// مصدر الموقع الحالي — قابل للاستبدال في التست والمعاينة.
/// الافتراضي بيتوصّل بالجهاز/المتصفح من برّه الويدجت، فالتست مش محتاج
/// أي صلاحية موقع ولا بلوجن.
typedef LocationResolver = Future<ResolvedLocation?> Function();

/// قسم «الموقع» في نموذج العميل.
///
/// ثلاث حالات مقصودة:
///   * مفيش إحداثيات  → «الموقع غير محدد» (مش سطر فاضي بيسكت)
///   * إحداثيات       → لينك «افتح في الخرائط» للتحقق
///   * الجهاز رفض    → سبب الرفض مكتوب، مش زرار بيسكت
class CustomerLocationFields extends StatefulWidget {
  const CustomerLocationFields({
    required this.latitudeController,
    required this.longitudeController,
    this.enabled = true,
    this.resolveCurrentLocation,
    this.openMap,
    super.key,
  });

  final TextEditingController latitudeController;
  final TextEditingController longitudeController;
  final bool enabled;
  final LocationResolver? resolveCurrentLocation;

  /// فتح الخرائط — افتراضيًا لينك جوجل مابس، وقابل للاستبدال في التست.
  final Future<bool> Function(Uri uri)? openMap;

  @override
  State<CustomerLocationFields> createState() => _CustomerLocationFieldsState();
}

class _CustomerLocationFieldsState extends State<CustomerLocationFields> {
  bool _locating = false;
  String? _failure;

  @override
  void initState() {
    super.initState();
    widget.latitudeController.addListener(_refresh);
    widget.longitudeController.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.latitudeController.removeListener(_refresh);
    widget.longitudeController.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) {
      setState(() {});
    }
  }

  double? get _lat => double.tryParse(widget.latitudeController.text.trim());
  double? get _lng => double.tryParse(widget.longitudeController.text.trim());

  bool get _hasPoint => _lat != null && _lng != null;

  Uri? get _mapUri {
    final double? lat = _lat;
    final double? lng = _lng;
    if (lat == null || lng == null) {
      return null;
    }
    return Uri.parse('https://maps.google.com/?q=$lat,$lng');
  }

  Future<void> _useCurrentLocation() async {
    final LocationResolver? resolver = widget.resolveCurrentLocation;
    if (resolver == null) {
      setState(() {
        _failure = 'الموقع مش متاح على الجهاز ده';
      });
      return;
    }
    setState(() {
      _locating = true;
      _failure = null;
    });
    try {
      final ResolvedLocation? point = await resolver();
      if (!mounted) {
        return;
      }
      if (point == null) {
        setState(() {
          _locating = false;
          _failure = 'مقدرناش نقرا موقعك — اكتب الإحداثيات بنفسك';
        });
        return;
      }
      widget.latitudeController.text =
          point.latitude.toStringAsFixed(6);
      widget.longitudeController.text =
          point.longitude.toStringAsFixed(6);
      setState(() {
        _locating = false;
        _failure = null;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _locating = false;
        _failure = 'مقدرناش نقرا موقعك — اكتب الإحداثيات بنفسك';
      });
    }
  }

  Future<void> _openInMaps() async {
    final Uri? uri = _mapUri;
    if (uri == null) {
      return;
    }
    final Future<bool> Function(Uri)? opener = widget.openMap;
    if (opener != null) {
      await opener(uri);
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              'الموقع — اختياري',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed:
                  widget.enabled && !_locating ? _useCurrentLocation : null,
              icon: _locating
                  ? const SizedBox(
                      width: AppSpacing.s14,
                      height: AppSpacing.s14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location, size: AppSpacing.s18),
              label: Text(_locating ? 'بنجيب موقعك…' : 'استخدم موقعي الحالي'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: AppTextField(
                controller: widget.latitudeController,
                label: 'خط العرض',
                hint: '30.044400',
                enabled: widget.enabled,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: AppTextField(
                controller: widget.longitudeController,
                label: 'خط الطول',
                hint: '31.235700',
                enabled: widget.enabled,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s6),
        if (_failure != null)
          Text(
            _failure!,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.error),
          )
        else if (!_hasPoint)
          Text(
            'الموقع غير محدد',
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.label),
          )
        else
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: widget.enabled ? _openInMaps : null,
              icon: const Icon(Icons.map_outlined, size: AppSpacing.s18),
              label: const Text('افتح في الخرائط'),
            ),
          ),
      ],
    );
  }
}
