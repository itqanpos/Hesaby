// lib/core/push/platform/web_push_platform.dart
//
// What the browser itself can tell us about push, without Firebase.
//
// Split behind a conditional import so the Android build never sees a web
// library.

export 'web_push_platform_stub.dart'
    if (dart.library.js_interop) 'web_push_platform_web.dart';
