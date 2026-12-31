// lib/features/purchases/data/services/scan_image_pick_stub.dart
//
// اختيار صورة الفاتورة على الموبايل/الديسكتوب: كاميرا على أندرويد وiOS،
// ومعرض الصور في غير كده.

import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import 'scan_image_pick_result.dart';

Future<PickedScanImage?> pickScanImage() async {
  final bool useCamera = defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  final XFile? file = await ImagePicker().pickImage(
    source: useCamera ? ImageSource.camera : ImageSource.gallery,
    imageQuality: 88,
    maxWidth: 2000,
  );
  if (file == null) return null;
  final Uint8List bytes = await file.readAsBytes();
  if (bytes.isEmpty) return null;
  return PickedScanImage(
    bytes: bytes,
    mimeType: mimeTypeOfImage(file.path, file.mimeType),
    name: file.name,
  );
}

String mimeTypeOfImage(String path, String? reported) {
  final String lower = path.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.heic')) return 'image/heic';
  final String? value = reported?.trim();
  if (value != null && value.startsWith('image/')) return value;
  return 'image/jpeg';
}
