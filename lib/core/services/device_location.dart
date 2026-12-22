import 'package:geolocator/geolocator.dart';

import '../../features/sales/presentation/widgets/customer_location_fields.dart';

/// موقع الجهاز الحالي — بيشتغل على الموبايل وعلى الويب.
///
/// بيرجع null لو المستخدم رفض، أو الصلاحية مقفولة، أو الخدمة مش شغالة.
/// مش بيرمي استثناء لسبب متوقع: الشاشة بتقول «مقدرناش نقرا موقعك»
/// وتخلي المستخدم يكتب الإحداثيات بنفسه.
Future<ResolvedLocation?> currentDeviceLocation() async {
  final bool serviceOn = await Geolocator.isLocationServiceEnabled();
  if (!serviceOn) {
    return null;
  }

  LocationPermission permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    return null;
  }

  final Position position = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 15),
    ),
  );
  return (latitude: position.latitude, longitude: position.longitude);
}
