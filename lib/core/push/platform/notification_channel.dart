// lib/core/push/platform/notification_channel.dart
//
// The Android notification channel the server pushes to.
//
// Android 8+ files every notification under a channel, and the channel alone
// decides the sound and how loudly it interrupts. A push that names a channel
// the app never created falls back to a silent one, so the app creates it at
// startup before the first push can arrive.
//
// Split behind a conditional import: the web build has no channels and must
// not compile the Android plugin.

export 'notification_channel_stub.dart'
    if (dart.library.io) 'notification_channel_io.dart';
