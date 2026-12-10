// lib/features/backup/data/services/drive/drive_platform.dart

// Whether this platform identifies the app to Google by package name and
// signing certificate instead of a client ID compiled into the build.
//
// Android does: the OAuth client is registered for the app's package plus the
// release certificate's SHA-1, and Google matches the installed app against
// that pair, so no client ID string belongs in an Android build. Everywhere
// else a client ID has to be provided.
export 'drive_platform_io.dart'
    if (dart.library.html) 'drive_platform_web.dart';
