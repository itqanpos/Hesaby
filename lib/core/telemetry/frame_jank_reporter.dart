// lib/core/telemetry/frame_jank_reporter.dart

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'telemetry.dart';

/// ملخص نافذة قياس واحدة: كام إطار، وكام واحد منهم اتأخر.
///
/// الفصل ده مقصود عشان الحساب يبقى دالة نقية تتست بنفسها من غير محرك.
@immutable
class FrameJankSummary {
  const FrameJankSummary({
    required this.frames,
    required this.slowFrames,
    required this.frozenFrames,
    required this.p95TotalMs,
    required this.worstTotalMs,
    required this.p95BuildMs,
    required this.p95RasterMs,
  });

  /// عدد الإطارات اللي اتقاست في النافذة.
  final int frames;

  /// إطارات عدّت [FrameJankReporter.slowFrameMs] (يعني المستخدم حسّها).
  final int slowFrames;

  /// إطارات عدّت [FrameJankReporter.frozenFrameMs] (تقطيعة واضحة).
  final int frozenFrames;

  final double p95TotalMs;
  final double worstTotalMs;
  final double p95BuildMs;
  final double p95RasterMs;

  /// نسبة الإطارات البطيئة من إجمالي الإطارات.
  double get slowPercent => frames == 0 ? 0 : slowFrames * 100 / frames;

  bool get isEmpty => frames == 0;

  Map<String, Object?> toMeta() => <String, Object?>{
        'frames': frames,
        'slow': slowFrames,
        'frozen': frozenFrames,
        'p95_ms': p95TotalMs.round(),
        'worst_ms': worstTotalMs.round(),
        'build_p95_ms': p95BuildMs.round(),
        'raster_p95_ms': p95RasterMs.round(),
      };
}

/// بيجمع توقيتات الإطارات اللي المحرك بيبعتها وبيبعت ملخص دوري للتليمتري.
///
/// ليه: قياس «التقطيع» اللي المستخدم بيحسه مينفعش يتاخد من زمن فتح الشاشة —
/// الشاشة بتفتح في 32ms وبرضه التمرير بيهنج. [SchedulerBinding.addTimingsCallback]
/// هو المصدر الرسمي لتوقيت كل إطار (build + raster) على الجهاز نفسه.
///
/// القياس مش بيتشغّل في debug: إطارات الـdebug بطيئة بطبيعتها (JIT وassertions)
/// والرقم بيطلع كدب. بيشتغل في release/profile بس.
class FrameJankReporter {
  FrameJankReporter({
    this.window = const Duration(seconds: 120),
    this.slowFrameMs = 16.7,
    this.frozenFrameMs = 700,
  });

  static final FrameJankReporter instance = FrameJankReporter();

  /// طول نافذة التجميع. تقرير واحد كل نافذة، مش تقرير لكل إطار.
  final Duration window;

  /// فوق المدة دي الإطار «بطيء» (60Hz).
  final double slowFrameMs;

  /// فوق المدة دي الإطار «متجمّد» — المستخدم شاف الشاشة واقفة.
  final double frozenFrameMs;

  final List<double> _totals = <double>[];
  final List<double> _builds = <double>[];
  final List<double> _rasters = <double>[];
  int _slow = 0;
  int _frozen = 0;

  Timer? _flushTimer;
  bool _running = false;

  bool get isRunning => _running;

  void start() {
    if (_running) return;
    if (!kReleaseMode && !kProfileMode) return;
    _running = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _scheduleFlush();
  }

  void stop() {
    if (!_running) return;
    _running = false;
    _flushTimer?.cancel();
    _flushTimer = null;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }

  void _scheduleFlush() {
    _flushTimer?.cancel();
    _flushTimer = Timer(window, _flush);
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final FrameTiming timing in timings) {
      final double build = timing.buildDuration.inMicroseconds / 1000;
      final double raster = timing.rasterDuration.inMicroseconds / 1000;
      final double total = build + raster;
      _totals.add(total);
      _builds.add(build);
      _rasters.add(raster);
      if (total > slowFrameMs) _slow++;
      if (total > frozenFrameMs) _frozen++;
    }
  }

  void _flush() {
    final FrameJankSummary summary = _summarize();
    _reset();
    if (!summary.isEmpty) {
      // قيمة المقياس = نسبة الإطارات البطيئة. التفاصيل في meta عشان سطر واحد
      // في الجدول يبقى كافي للمقارنة قبل/بعد.
      Telemetry.reportPerf(
        'frame_jank',
        Duration(microseconds: (summary.slowPercent * 1000).round()),
        meta: summary.toMeta(),
      );
    }
    if (_running) _scheduleFlush();
  }

  FrameJankSummary _summarize() {
    if (_totals.isEmpty) {
      return const FrameJankSummary(
        frames: 0,
        slowFrames: 0,
        frozenFrames: 0,
        p95TotalMs: 0,
        worstTotalMs: 0,
        p95BuildMs: 0,
        p95RasterMs: 0,
      );
    }
    final List<double> totals = List<double>.of(_totals)..sort();
    final List<double> builds = List<double>.of(_builds)..sort();
    final List<double> rasters = List<double>.of(_rasters)..sort();
    return FrameJankSummary(
      frames: totals.length,
      slowFrames: _slow,
      frozenFrames: _frozen,
      p95TotalMs: percentile(totals, 95),
      worstTotalMs: totals.last,
      p95BuildMs: percentile(builds, 95),
      p95RasterMs: percentile(rasters, 95),
    );
  }

  void _reset() {
    _totals.clear();
    _builds.clear();
    _rasters.clear();
    _slow = 0;
    _frozen = 0;
  }

  /// النسبة المئوية [p] من [sorted] (لازم تكون مرتبة تصاعديًا).
  ///
  /// أقرب رتبة (nearest-rank): مفيش استيفاء، فالرقم دايمًا قيمة إطار حقيقية.
  static double percentile(List<double> sorted, int p) {
    if (sorted.isEmpty) return 0;
    final int rank = ((p / 100) * sorted.length).ceil();
    final int index = math.min(math.max(rank - 1, 0), sorted.length - 1);
    return sorted[index];
  }
}
