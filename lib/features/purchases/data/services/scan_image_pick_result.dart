// lib/features/purchases/data/services/scan_image_pick_result.dart
//
// نتيجة اختيار صورة فاتورة — مشتركة بين تنفيذ الموبايل وتنفيذ الويب.

import 'dart:typed_data';

class PickedScanImage {
  const PickedScanImage({
    required this.bytes,
    required this.mimeType,
    required this.name,
  });

  final Uint8List bytes;
  final String mimeType;
  final String name;
}
