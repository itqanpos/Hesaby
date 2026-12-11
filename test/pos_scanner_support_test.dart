import 'package:flutter/foundation.dart' show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/presentation/services/mobile_scanner_service.dart';

/// The POS search field draws its camera-scan button only when
/// [MobileScannerServiceImpl.isSupported] is true. On the Windows desktop
/// build it is false, so the button is not drawn at all and the cashier uses
/// a USB scanner through the search field instead.
void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('camera scanning is unsupported on Windows', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(const MobileScannerServiceImpl().isSupported, isFalse);
  });

  test('camera scanning is unsupported on Linux and macOS', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(const MobileScannerServiceImpl().isSupported, isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(const MobileScannerServiceImpl().isSupported, isFalse);
  });

  test('camera scanning is still supported on Android and iOS', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(const MobileScannerServiceImpl().isSupported, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(const MobileScannerServiceImpl().isSupported, isTrue);
  });
}
