// lib/core/push/platform/app_badge_io.dart

import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:flutter/foundation.dart';

/// Sets the number on the launcher icon.
///
/// Android draws the badge itself only when the launcher supports it (Samsung,
/// Xiaomi, Huawei and most vendor launchers do; stock Android shows a dot
/// instead of a number). The plugin reports whether the launcher took it, and
/// a launcher that refuses is not an error worth surfacing: the in-app bell
/// still shows the count.
Future<void> setAppBadge(int count) async {
  if (kIsWeb) return;
  try {
    final bool supported = await AppBadgePlus.isSupported();
    if (!supported) return;
    // Zero is how the API clears the badge: there is no remove method.
    await AppBadgePlus.updateBadge(count);
  } on Object catch (error) {
    debugPrint('App badge could not be updated: $error');
  }
}
