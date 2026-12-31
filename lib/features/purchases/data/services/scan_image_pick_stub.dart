// lib/features/purchases/data/services/scan_image_pick_stub.dart
//
// اختيار صورة الفاتورة على الموبايل/الديسكتوب: الكاميرا، أو معرض الصور،
// أو ملفات الجهاز.

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import 'scan_image_pick_result.dart';

Future<PickedScanImage?> pickScanImage(ScanImageSource source) async {
  if (source == ScanImageSource.files) {
    final FilePickerResult? result =
        await FilePicker.platform.pickFiles(withData: true);
    final PlatformFile? file = result?.files.isEmpty ?? true
        ? null
        : result!.files.single;
    final Uint8List? bytes = file?.bytes;
    if (file == null || bytes == null || bytes.isEmpty) return null;
    return PickedScanImage(
      bytes: bytes,
      mimeType: mimeTypeOfImage(file.name, null),
      name: file.name,
    );
  }

  final XFile? file = await ImagePicker().pickImage(
    source: source == ScanImageSource.camera
        ? ImageSource.camera
        : ImageSource.gallery,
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
