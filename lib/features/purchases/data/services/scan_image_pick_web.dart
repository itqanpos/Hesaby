// lib/features/purchases/data/services/scan_image_pick_web.dart
//
// اختيار صورة الفاتورة على الويب.
//
// ليه مش `image_picker` على الويب: العنصر اللي بيفتح منتقي الملفات بيتعمل
// مرة واحدة وبيتبعت لنفس الـinput، فالمتصفح بيفتح المنتقي أول ضغطة بس،
// وأي ضغطة بعدها مابتعملش حاجة (مفيش input جديد ولا خطأ). هنا بنعمل
// عنصر `<input type=file>` جديد كل مرة ونشيله بعد الاختيار، فالمنتقي
// بيفتح مع كل ضغطة.

import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

import 'scan_image_pick_result.dart';

Future<PickedScanImage?> pickScanImage(ScanImageSource source) async {
  // أي عنصر قديم اتساب من محاولة اتلغت بيتشال الأول: من غير كده كل إلغاء
  // بيسيب عنصر مخفي في الصفحة.
  for (final html.Element stale
      in html.document.querySelectorAll('input[data-hesaby-scan-picker]')) {
    stale.remove();
  }

  final html.FileUploadInputElement input = html.FileUploadInputElement()
    ..setAttribute('data-hesaby-scan-picker', '1');
  switch (source) {
    case ScanImageSource.camera:
      // capture بيخلي المتصفح (على الموبايل) يفتح الكاميرا على طول.
      input
        ..accept = 'image/*'
        ..setAttribute('capture', 'environment');
    case ScanImageSource.gallery:
      input.accept = 'image/*';
    case ScanImageSource.files:
      input.accept = '';
  }
  input.style.display = 'none';
  html.document.body?.children.add(input);

  final Completer<PickedScanImage?> completer = Completer<PickedScanImage?>();
  void finish(PickedScanImage? value) {
    if (!completer.isCompleted) completer.complete(value);
  }

  final StreamSubscription<html.Event> changeSub =
      input.onChange.listen((html.Event _) async {
    final List<html.File>? files = input.files;
    if (files == null || files.isEmpty) {
      finish(null);
      return;
    }
    final html.File file = files.first;
    final html.FileReader reader = html.FileReader();
    reader.readAsArrayBuffer(file);
    await reader.onLoad.first;
    final Object? result = reader.result;
    final Uint8List bytes = result is ByteBuffer
        ? Uint8List.view(result)
        : Uint8List.fromList((result as List<int>));
    finish(
      PickedScanImage(
        bytes: bytes,
        mimeType: file.type.isEmpty ? 'image/jpeg' : file.type,
        name: file.name,
      ),
    );
  });

  // المستخدم قفل المنتقي من غير اختيار: مفيش change event، فبنقفل أول ما
  // النافذة ترجع التركيز.
  final StreamSubscription<html.Event> focusSub =
      html.window.onFocus.listen((html.Event _) {
    unawaited(Future<void>.delayed(
      const Duration(milliseconds: 700),
      () => finish(null),
    ));
  });

  input.click();
  final PickedScanImage? picked = await completer.future;
  await changeSub.cancel();
  await focusSub.cancel();
  input.remove();
  return picked;
}
