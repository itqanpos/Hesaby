// test/features/pos/esc_pos_raster_slice_test.dart

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/esc_pos_receipt_builder.dart';

/// الطابعات الحرارية بترفض أمر `GS v 0` لمقطع أطول من ~1662 نقطة وبتطبع
/// بياناته كنص. كشف الحساب بيوصل 900 مم (~6400 نقطة)، فكان بيطلع رموز.
/// الصورة بقت بتتقسم مقاطع، وده اللي بيتحقق منه هنا.
Future<ui.Image> _tallImage(int width, int height) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = Colors.white,
  );
  canvas.drawRect(
    Rect.fromLTWH(8, 8, width - 16, 40),
    Paint()..color = Colors.black,
  );
  final ui.Picture picture = recorder.endRecording();
  return picture.toImage(width, height);
}

void main() {
  test('a tall raster is sliced into GS v 0 blocks under the printer limit',
      () async {
    const int width = 576;
    const int height = 3000;
    final ui.Image image = await _tallImage(width, height);
    final List<int> payload =
        await EscPosReceiptBuilder.encodeRasterImage(image);
    image.dispose();

    final int widthBytes = (width + 7) ~/ 8;
    final List<int> heights = <int>[];
    int offset = 0;
    while (offset + 8 <= payload.length) {
      expect(payload.sublist(offset, offset + 4), <int>[0x1D, 0x76, 0x30, 0x00],
          reason: 'كل مقطع لازم يبدأ بأمر GS v 0');
      final int headerWidth =
          payload[offset + 4] + (payload[offset + 5] << 8);
      final int sliceHeight =
          payload[offset + 6] + (payload[offset + 7] << 8);
      expect(headerWidth, widthBytes);
      expect(sliceHeight, lessThanOrEqualTo(EscPosReceiptBuilder.maxRasterSliceDots));
      heights.add(sliceHeight);
      offset += 8 + headerWidth * sliceHeight;
    }

    expect(offset, payload.length, reason: 'مفيش بايتات زيادة بعد المقاطع');
    expect(heights.fold<int>(0, (int a, int b) => a + b), height,
        reason: 'المقاطع بتغطي الصورة كلها');
    expect(heights.length, greaterThan(1),
        reason: 'صورة 3000 نقطة لازم تبقى أكتر من مقطع');
  });

  test('a short raster stays one block', () async {
    final ui.Image image = await _tallImage(576, 400);
    final List<int> payload =
        await EscPosReceiptBuilder.encodeRasterImage(image);
    image.dispose();
    expect(payload.sublist(0, 4), <int>[0x1D, 0x76, 0x30, 0x00]);
    expect(payload[6] + (payload[7] << 8), 400);
    expect(payload.length, 8 + 72 * 400);
  });

  test('the POS envelope starts with ESC @ and ends with feed and cut', () {
    expect(EscPosReceiptBuilder.initBytes, <int>[0x1B, 0x40]);
    expect(EscPosReceiptBuilder.feedAndCutBytes,
        <int>[0x1B, 0x64, 0x04, 0x1D, 0x56, 0x42, 0x00]);
  });
}
