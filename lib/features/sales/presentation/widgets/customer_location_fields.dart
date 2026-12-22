import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_text_field.dart';

/// إحداثيات العميل اللي رجعت من الجهاز.
typedef ResolvedLocation = ({double latitude, double longitude});

/// مصدر الموقع الحالي — قابل للاستبدال في التست والمعاينة.
typedef LocationResolver = Future<ResolvedLocation?> Function();

/// مركز الخريطة لما العميل لسه من غير موقع (القاهرة).
const LatLng kDefaultMapCenter = LatLng(30.0444, 31.2357);

/// قسم «الموقع» في نموذج العميل.
///
/// الخريطة هي الأساس: تضغط على المكان فيتحدد الموقع والإحداثيات تتكتب لوحدها.
/// الحقلين فاضلين للعرض والتأكيد، مش للإدخال.
///
/// ثلاث حالات مقصودة، ومفيش حالة رابعة:
///   * مفيش إحداثيات → «الموقع غير محدد» + خريطة على المركز الافتراضي
///   * فيه إحداثيات  → ماركر + «افتح في الخرائط» + الإحداثيات معروضة
///   * الجهاز رفض   → سبب الرفض مكتوب، والخريطة فاضلة تشتغل بالضغط
class CustomerLocationFields extends StatefulWidget {
  const CustomerLocationFields({
    required this.latitudeController,
    required this.longitudeController,
    this.enabled = true,
    this.resolveCurrentLocation,
    this.openMap,
    this.tileUrlTemplate = kOsmTileUrlTemplate,
    super.key,
  });

  /// قالب بلاطات OpenStreetMap — مجاني وبدون مفتاح، والإسناد تحت الخريطة.
  static const String kOsmTileUrlTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  final TextEditingController latitudeController;
  final TextEditingController longitudeController;
  final bool enabled;
  final LocationResolver? resolveCurrentLocation;

  /// فتح الخرائط — افتراضيًا لينك جوجل مابس، وقابل للاستبدال في التست.
  final Future<bool> Function(Uri uri)? openMap;

  /// قالب البلاطات — بيتغيّر في التست عشان مفيش شبكة.
  final String tileUrlTemplate;

  @override
  State<CustomerLocationFields> createState() => _CustomerLocationFieldsState();
}

class _CustomerLocationFieldsState extends State<CustomerLocationFields> {
  bool _locating = false;
  String? _failure;
  late final MapController _map = MapController();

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
    _map.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) {
      setState(() {});
    }
  }

  double? get _lat => double.tryParse(widget.latitudeController.text.trim());
  double? get _lng => double.tryParse(widget.longitudeController.text.trim());

  LatLng? get _point {
    final double? lat = _lat;
    final double? lng = _lng;
    if (lat == null || lng == null) {
      return null;
    }
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) {
      return null;
    }
    return LatLng(lat, lng);
  }

  Uri? get _mapUri {
    final LatLng? point = _point;
    if (point == null) {
      return null;
    }
    return Uri.parse('https://maps.google.com/?q=${point.latitude},${point.longitude}');
  }

  void _setPoint(LatLng point) {
    widget.latitudeController.text = point.latitude.toStringAsFixed(6);
    widget.longitudeController.text = point.longitude.toStringAsFixed(6);
    setState(() {
      _failure = null;
    });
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
      final ResolvedLocation? found = await resolver();
      if (!mounted) {
        return;
      }
      if (found == null) {
        setState(() {
          _locating = false;
          _failure = 'مقدرناش نقرا موقعك — اضغط على الخريطة أو اكتب الإحداثيات';
        });
        return;
      }
      final LatLng point = LatLng(found.latitude, found.longitude);
      _setPoint(point);
      _map.move(point, 16);
      setState(() {
        _locating = false;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _locating = false;
        _failure = 'مقدرناش نقرا موقعك — اضغط على الخريطة أو اكتب الإحداثيات';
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

  Future<void> _openOsmCopyright() async {
    await launchUrl(
      Uri.parse('https://www.openstreetmap.org/copyright'),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final LatLng? point = _point;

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
        Text(
          'اضغط على الخريطة عند مكان العميل — الإحداثيات تتكتب لوحدها.',
          style: theme.textTheme.bodySmall?.copyWith(color: AppColors.label),
        ),
        const SizedBox(height: AppSpacing.s8),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 16 / 10,
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: point ?? kDefaultMapCenter,
                initialZoom: point == null ? 11 : 16,
                onTap: widget.enabled
                    ? (TapPosition _, LatLng tapped) => _setPoint(tapped)
                    : null,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: <Widget>[
                TileLayer(
                  urlTemplate: widget.tileUrlTemplate,
                  userAgentPackageName: 'com.itqan.hesaby',
                  // بدون كاش داخلي: الكاش بيستخدم path_provider، ومش مدعوم
                  // على الويب. وبدون استثناءات: بلاطة مش جاية تبقى شفافة
                  // بدل ما الشاشة تقع.
                  tileProvider: NetworkTileProvider(
                    cachingProvider: const DisabledMapCachingProvider(),
                    silenceExceptions: true,
                  ),
                ),
                if (point != null)
                  MarkerLayer(
                    markers: <Marker>[
                      Marker(
                        point: point,
                        width: AppSpacing.s32,
                        height: AppSpacing.s32,
                        child: Icon(
                          Icons.location_on,
                          size: AppSpacing.s32,
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: _openOsmCopyright,
            child: Text(
              '© OpenStreetMap',
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: AppColors.label),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: AppTextField(
                controller: widget.latitudeController,
                label: 'خط العرض',
                hint: '30.044400',
                enabled: widget.enabled,
                readOnly: true,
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
                readOnly: true,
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
        else if (point == null)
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
