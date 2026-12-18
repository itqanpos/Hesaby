// ألوان وأحجام كروت التقارير — من الموك المعتمد (الميزانية أول واحدة).
//
// المصمم حدّد الأرقام دي، فبتتستخدم زي ما هي بدل ما كل شاشة تحسب من عندها.
import 'package:flutter/material.dart';

abstract final class ReportPalette {
  static const Color teal = Color(0xFF0F7B6C);
  static const Color orange = Color(0xFF9A560A);
  static const Color green = Color(0xFF0E7440);
  static const Color red = Color(0xFFC0392B);
  static const Color gray = Color(0xFF5F716E);
  static const Color ink = Color(0xFF14201D);
  static const Color divider = Color(0xFFE3E8E6);
  static const Color highlight = Color(0xFFFDF5EA);
  static const Color surface = Color(0xFFFFFFFF);

  /// حجم الأرقام في الصفوف والكروت.
  static const double valueSize = 13.5;
  static const double labelSize = 12;
  static const double codeSize = 11.5;
  static const double headerSize = 15;
  static const double radius = 14;
}
