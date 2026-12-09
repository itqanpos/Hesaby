// lib/core/push/platform/app_badge.dart
//
// The number on the app icon.
//
// A phone shows it on the launcher icon, a browser on the installed web app's
// icon, and both are told the same thing: how many alerts are unread. Split
// behind a conditional import because the web answer is a browser API and the
// Android answer is a plugin.

export 'app_badge_stub.dart'
    if (dart.library.io) 'app_badge_io.dart'
    if (dart.library.js_interop) 'app_badge_web.dart';
