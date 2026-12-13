// lib/shared/desktop/desktop_tokens.dart

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../layouts/app_navigation.dart';

/// مقاسات وألوان شاشات الديسكتوب (ويندوز).
///
/// كل شاشة ديسكتوب بتسحب من نفس المفردات: سايدبار 198px، توب بار 46px،
/// صف جدول 30px، خط 11.5–12.5px، وأرقام tabular عشان الأعمدة تتقرا رأسيًا.
abstract final class DeskTokens {
  // ---- مقاسات ----
  static const double sidebarWidth = 198;
  static const double topBarHeight = 46;
  static const double rowHeight = 30;
  static const double headerHeight = 30;
  static const double controlHeight = 28;
  static const double keyBarHeight = 28;
  static const double detailWidth = 340;
  static const double pagePadding = 10;
  static const double gap = 9;

  // ---- ألوان ----
  static const Color border = Color(0xFFE2E8E7);
  static const Color lineSoft = Color(0xFFEEF2F1);
  static const Color text = Color(0xFF12211F);
  static const Color muted = Color(0xFF5F716E);
  static const Color mutedSoft = Color(0xFF8A9A97);
  static const Color bg = Color(0xFFF5F7F7);
  static const Color surface = Colors.white;
  static const Color rowAlt = Color(0xFFFAFBFB);
  static const Color selectedRow = Color(0xFFEAF4F2);

  static const Color brand = Color(0xFF0F7B6C);
  static const Color brandSoft = Color(0xFFE8F3F1);

  static const Color green = Color(0xFF1E7B3F);
  static const Color greenSoft = Color(0xFFE9F4EA);
  static const Color amber = Color(0xFFB26A00);
  static const Color amberSoft = Color(0xFFFFF4E5);
  static const Color red = Color(0xFFC62828);
  static const Color redSoft = Color(0xFFFBEAEA);
  static const Color blue = Color(0xFF0369A1);
  static const Color blueSoft = Color(0xFFE6F2FA);
  static const Color purple = Color(0xFF6D5BD0);
  static const Color purpleSoft = Color(0xFFEFEBFB);

  // ---- نصوص ----
  static const List<FontFeature> _tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static const TextStyle title = TextStyle(
    fontSize: 14.5,
    fontWeight: FontWeight.w800,
    color: text,
  );

  static const TextStyle cell = TextStyle(
    fontSize: 12,
    color: text,
    height: 1.2,
    fontFeatures: _tabular,
  );

  static const TextStyle cellStrong = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: text,
    height: 1.2,
    fontFeatures: _tabular,
  );

  static const TextStyle cellMuted = TextStyle(
    fontSize: 12,
    color: muted,
    height: 1.2,
    fontFeatures: _tabular,
  );

  static const TextStyle head = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w700,
    color: muted,
    height: 1.2,
  );

  static const TextStyle small = TextStyle(
    fontSize: 11,
    color: mutedSoft,
    height: 1.2,
  );

  static const TextStyle smallStrong = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    color: muted,
    height: 1.2,
  );

  static const TextStyle kpiValue = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w800,
    color: text,
    height: 1.1,
    fontFeatures: _tabular,
  );

  static const TextStyle kpiLabel = TextStyle(
    fontSize: 11,
    color: muted,
    height: 1.1,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w800,
    color: text,
  );

  /// زخرفة الكارت الأبيض بحد رفيع — الوحدة الأساسية في الشاشة.
  static BoxDecoration card({double radius = 10}) => BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border),
      );
}

/// هل نعرض شكل الديسكتوب؟ نفس قاعدة لوحة التحكم: منصة سطح مكتب + عرض
/// كافٍ بعد السايدبار. الموبايل والتابلت بيفضلوا على شكلهم القديم بالحرف.
bool useDesktopLayout(BuildContext context) {
  final bool isDesktopPlatform = switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.linux ||
    TargetPlatform.macOS =>
      true,
    _ => false,
  };
  if (!isDesktopPlatform) {
    return false;
  }
  final double width = MediaQuery.sizeOf(context).width;
  // بنطرح عرض السايدبار الحقيقي (مش 198 المذكور في لغة التصميم) عشان
  // الجدول ما يبقاش مضغوط على شاشات 1280؛ تحت 1024 محتوى بيفضل شكل الموبايل.
  return width - AppSidebar.width >= 1024;
}
