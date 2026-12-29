// test/core/telemetry/frame_jank_test.dart
//
// ملخص التقطيع هو اللي بيتقرأ منه «التطبيق بيهنج ولا لأ» على الجهاز. لو
// الحساب غلط، الرقم اللي بيوصل للتليمتري بيضلّل بدل ما يفيد.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/telemetry/frame_jank_reporter.dart';

void main() {
  test('percentile picks a real frame value, nearest rank', () {
    final List<double> sorted = <double>[1, 2, 3, 4, 5, 6, 7, 8, 9, 10];
    expect(FrameJankReporter.percentile(sorted, 50), 5);
    expect(FrameJankReporter.percentile(sorted, 95), 10);
    expect(FrameJankReporter.percentile(sorted, 100), 10);
    expect(FrameJankReporter.percentile(const <double>[], 95), 0);
    expect(FrameJankReporter.percentile(const <double>[7], 95), 7);
  });

  test('slow percent is slow frames over all frames', () {
    const FrameJankSummary summary = FrameJankSummary(
      frames: 200,
      slowFrames: 25,
      frozenFrames: 1,
      p95TotalMs: 41,
      worstTotalMs: 720,
      p95BuildMs: 22,
      p95RasterMs: 19,
    );
    expect(summary.slowPercent, 12.5);
    expect(summary.isEmpty, isFalse);
    expect(summary.toMeta()['frozen'], 1);
  });

  test('an empty window reports nothing', () {
    const FrameJankSummary summary = FrameJankSummary(
      frames: 0,
      slowFrames: 0,
      frozenFrames: 0,
      p95TotalMs: 0,
      worstTotalMs: 0,
      p95BuildMs: 0,
      p95RasterMs: 0,
    );
    expect(summary.isEmpty, isTrue);
    expect(summary.slowPercent, 0);
  });
}
