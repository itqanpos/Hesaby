// lib/core/push/platform/app_badge_web.dart

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Sets the number on the installed app's icon with the Badging API.
///
/// Chrome on Android badges the icon of any page that asks. iOS badges only a
/// site that is on the home screen and running standalone, which is the same
/// condition web push itself needs there. A browser without the API simply
/// does nothing, so the call is guarded rather than assumed.
Future<void> setAppBadge(int count) async {
  try {
    final JSObject? navigator = globalContext['navigator'] as JSObject?;
    if (navigator == null) return;

    if (count > 0) {
      if (!navigator.has('setAppBadge')) return;
      final JSFunction setBadge = navigator['setAppBadge'] as JSFunction;
      setBadge.callAsFunction(navigator, count.toJS);
      return;
    }

    if (!navigator.has('clearAppBadge')) return;
    final JSFunction clearBadge = navigator['clearAppBadge'] as JSFunction;
    clearBadge.callAsFunction(navigator);
  } on Object {
    // A badge is decoration: never let it break a screen.
  }
}
