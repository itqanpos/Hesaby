// lib/shared/layouts/brand_mark.dart
//
// علامة حسابي (اللوجو) جوه مربع بحواف مدورة — الشكل اللي بيظهر في هيدر
// السايد بار على الموبايل والديسكتوب.
//
// الأصل المستخدم شفاف (`assets/images/mark.webp`) مش الأيقونة
// المليانة، عشان الورقة البيضا في اللوجو تفضل باينة فوق خلفية السايد بار
// الغامقة. المربع أبيض بإطار رفيع زي كارت اللوجو في شاشة الدخول.
//
// مفيش ألوان ولا مقاسات صريحة هنا: اللون من `AppColors`، والمقاسات نسبة
// من [size] (بوابة التوكنز في `tool/design_token_gate.dart`).

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// نسبة الحشو الداخلي من ضلع المربع.
const double _kPadFactor = 0.12;

/// نسبة استدارة الحواف من ضلع المربع.
const double _kRadiusFactor = 0.28;

class BrandMarkTile extends StatefulWidget {
  const BrandMarkTile({super.key, this.size = 42, this.radius});

  /// طول ضلع المربع.
  final double size;

  /// نصف قطر الحواف. الافتراضي [_kRadiusFactor] من [size].
  final double? radius;

  @override
  State<BrandMarkTile> createState() => _BrandMarkTileState();
}

class _BrandMarkTileState extends State<BrandMarkTile> {
  /// العلامة بتتحمّل قبل أول فريم، فالمربع ما بيبانش فاضي.
  static bool _precached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      precacheImage(const AssetImage('assets/images/mark.webp'), context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double size = widget.size;
    final double? radius = widget.radius;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.onBrand,
        borderRadius: BorderRadius.circular(radius ?? size * _kRadiusFactor),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      padding: EdgeInsets.all(size * _kPadFactor),
      child: Image.asset(
        'assets/images/mark.webp',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}
