// lib/core/devices/device_identity.dart

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// معرّف ثابت للجهاز.
///
/// بيتولّد مرة واحدة على الجهاز نفسه وبيتخزن في SharedPreferences، وبيتبعت
/// مع تسجيل الجهاز عشان السيرفر يعرف الجهاز ده بعينه. مش توكن إشعارات:
/// `device_tokens` حاجة تانية خالص (توكنات Firebase).
///
/// ملاحظة أمانة: المعرّف ده بيتصفّر لو المستخدم مسح بيانات التطبيق أو نزّله
/// من جديد — يعني الجهاز هيتسجل كجهاز جديد. عشان كده شاشة إدارة الأجهزة
/// جزء من الشغل: المكان بيتفضّى من هناك.
abstract final class DeviceIdentity {
  static const String _prefsKey = 'hesaby.device_key.v1';

  static String? _cached;

  /// بيرجع المعرّف المحفوظ، وبيولّد واحد جديد لو مفيش.
  static Future<String> ensureKey() async {
    final String? cached = _cached;
    if (cached != null) {
      return cached;
    }

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    String? key = prefs.getString(_prefsKey);

    if (key == null || key.length < 8) {
      key = const Uuid().v4();
      await prefs.setString(_prefsKey, key);
    }

    _cached = key;
    return key;
  }

  /// المنصة اللي التطبيق شغال عليها، بالشكل اللي الجدول بيستقبله.
  static String get platform {
    if (kIsWeb) {
      return 'web';
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.linux:
        return 'linux';
      case TargetPlatform.fuchsia:
        return 'fuchsia';
    }
  }
}
