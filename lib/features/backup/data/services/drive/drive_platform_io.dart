// lib/features/backup/data/services/drive/drive_platform_io.dart

import 'dart:io';

/// Android matches the app by package name and signing certificate, so Drive is
/// usable there with no client ID in the build.
bool get drivePlatformMatchesApp => Platform.isAndroid;
