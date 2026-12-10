// lib/core/push/platform/web_push_platform_stub.dart

/// Facts about the browser's push support. On a phone the answer is always
/// "not a browser", so everything is false.
class WebPushPlatform {
  const WebPushPlatform({
    this.isBrowser = false,
    this.isIos = false,
    this.isStandalone = false,
    this.hasNotificationApi = false,
    this.hasPushManager = false,
    this.hasServiceWorker = false,
  });

  final bool isBrowser;
  final bool isIos;

  /// True when the page runs as an installed app (home screen), which iOS
  /// requires before it will allow push at all.
  final bool isStandalone;

  final bool hasNotificationApi;
  final bool hasPushManager;
  final bool hasServiceWorker;
}

WebPushPlatform readWebPushPlatform() => const WebPushPlatform();

/// The path the browser registers the push worker from. Only the web build can
/// answer this; a phone never registers a worker.
String webServiceWorkerPath() => 'firebase-messaging-sw.js';
