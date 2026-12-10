// lib/core/push/platform/web_push_platform_web.dart

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'web_push_platform_stub.dart' show WebPushPlatform;

// The conditional export in web_push_platform.dart swaps the whole file, so
// the type has to be visible from this one too.
export 'web_push_platform_stub.dart' show WebPushPlatform;

/// Reads what Safari, Chrome or an in-app browser exposes.
///
/// iOS is the one platform where the answer changes with how the site was
/// opened: Safari allows web push only for a site added to the home screen and
/// running standalone, and only from iOS 16.4.
WebPushPlatform readWebPushPlatform() {
  final web.Navigator navigator = web.window.navigator;
  final String agent = navigator.userAgent;
  final bool isIos = agent.contains('iPhone') ||
      agent.contains('iPad') ||
      agent.contains('iPod');

  // Safari on iOS exposes navigator.standalone; every browser answers the
  // display-mode media query.
  final bool standaloneByNavigator = (navigator as JSObject)
          .getProperty<JSBoolean?>('standalone'.toJS)
          ?.toDart ??
      false;
  final bool standaloneByMedia =
      web.window.matchMedia('(display-mode: standalone)').matches;

  return WebPushPlatform(
    isBrowser: true,
    isIos: isIos,
    isStandalone: standaloneByNavigator || standaloneByMedia,
    hasNotificationApi: (web.window as JSObject).has('Notification'),
    hasPushManager: (web.window as JSObject).has('PushManager'),
    hasServiceWorker: (navigator as JSObject).has('serviceWorker'),
  );
}

/// Where `firebase-messaging-sw.js` lives for this deployment.
///
/// The plugin's default is `/firebase-messaging-sw.js` at the origin root. On
/// GitHub Pages the app is served from a sub-path, so that URL is a 404 and the
/// token request fails with `failed-service-worker-registration`. The build's
/// `<base href>` is the one URL that is right on every host.
String webServiceWorkerPath() =>
    Uri.parse(web.document.baseURI).resolve('firebase-messaging-sw.js').path;
