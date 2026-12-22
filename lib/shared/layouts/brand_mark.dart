// lib/shared/layouts/brand_mark.dart
//
// علامة حسابي (اللوجو) جوه مربع بحواف مدورة — الشكل اللي بيظهر في هيدر
// السايد بار على الموبايل والديسكتوب.
//
// الأصل المستخدم شفاف (`assets/images/splash_image.png`) مش الأيقونة
// المليانة، عشان الورقة البيضا في اللوجو تفضل باينة فوق خلفية السايد بار
// الغامقة. المربع أبيض بإطار رفيع زي كارت اللوجو في شاشة الدخول.

import 'package:flutter/material.dart';

class BrandMarkTile extends StatelessWidget {
  const BrandMarkTile({super.key, this.size = 42, this.radius});

  /// طول ضلع المربع.
  final double size;

  /// نصف قطر الحواف. الافتراضي 28% من [size] زي كارت شاشة الدخول.
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius ?? size * 0.28),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      padding: EdgeInsets.all(size * 0.12),
      child: Image.asset(
        'assets/images/splash_image.png',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}
