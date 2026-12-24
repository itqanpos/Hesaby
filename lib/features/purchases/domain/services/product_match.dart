// lib/features/purchases/domain/services/product_match.dart
//
// مطابقة اسم صنف مقروء من فاتورة بصنف موجود في المخزن.
//
// الاسم على الفاتورة مش هيكون مطابق حرفيًا لاسم الصنف عندنا، فالمطابقة
// بتشتغل على تطبيع عربي (همزات/تاء مربوطة/تشكيل) + هيكل الكلمة، وباركود
// أو كود لو الاسم نفسه كود. سعر التكلفة بيكسر التعادل بس — مش بيخلق مطابقة.

import 'package:equatable/equatable.dart';

import '../../../../core/text/arabic_search.dart';
import '../../../products/domain/entities/product.dart';

/// أرقام عربية (٠-٩) وفارسية (۰-۹) → لاتينية، عشان «٤٠» على الصنف تلاقي
/// «40» على الفاتورة.
String _latinDigits(String input) {
  const String arabic = '٠١٢٣٤٥٦٧٨٩';
  const String persian = '۰۱۲۳۴۵۶۷۸۹';
  final StringBuffer out = StringBuffer();
  for (final int rune in input.runes) {
    final String ch = String.fromCharCode(rune);
    final int a = arabic.indexOf(ch);
    final int p = persian.indexOf(ch);
    if (a != -1) {
      out.write(a);
    } else if (p != -1) {
      out.write(p);
    } else {
      out.write(ch);
    }
  }
  return out.toString();
}

enum ProductMatchReason {
  /// الاسم المقروء هو باركود/كود صنف بالظبط.
  code,

  /// الاسم مطابق بعد التطبيع.
  exactName,

  /// الاسم بيبدأ بنفس الكلمة.
  prefix,

  /// الاسم فيه الكلمة.
  contains,

  /// هيكل الكلمة متطابق (حروف ناقصة/زيادة).
  skeleton,
}

class ProductMatch extends Equatable {
  const ProductMatch({
    required this.product,
    required this.score,
    required this.reason,
  });

  final Product product;

  /// 0..1 — أعلى = أوثق.
  final double score;
  final ProductMatchReason reason;

  /// المطابقة محتاجة تأكيد بشري دايمًا لو مش كود أو اسم مطابق.
  bool get needsReview =>
      reason != ProductMatchReason.code && reason != ProductMatchReason.exactName;

  @override
  List<Object?> get props => <Object?>[product.id, score, reason];
}

/// بيرجّع أفضل [limit] مرشحين مرتبين بالأولوية.
List<ProductMatch> matchScannedLine({
  required String scannedName,
  required List<Product> catalog,
  double unitCost = 0,
  int limit = 3,
}) {
  final String query = normalizeArabicForSearch(_latinDigits(scannedName.trim()));
  if (query.isEmpty) return const <ProductMatch>[];

  final String querySkeleton = arabicSearchSkeleton(query);
  final List<ProductMatch> matches = <ProductMatch>[];

  for (final Product product in catalog) {
    final String normalizedCode = normalizeArabicForSearch(
      <String?>[product.barcode, product.sku]
          .whereType<String>()
          .where((String c) => c.trim().isNotEmpty)
          .join(' '),
    );

    ProductMatchReason? reason;
    double score;

    if (normalizedCode.isNotEmpty && normalizedCode.contains(query) && query.length >= 3) {
      reason = ProductMatchReason.code;
      score = 1;
    } else {
      final ArabicSearchText text =
          ArabicSearchText(name: _latinDigits(product.name));
      final ArabicMatchRank rank = text.rank(query, querySkeleton);
      switch (rank) {
        case ArabicMatchRank.prefix:
          reason = ProductMatchReason.prefix;
          score = 0.85;
        case ArabicMatchRank.contains:
          reason = ProductMatchReason.contains;
          score = 0.75;
        case ArabicMatchRank.skeleton:
          reason = ProductMatchReason.skeleton;
          score = 0.6;
        case ArabicMatchRank.code:
          reason = ProductMatchReason.code;
          score = 0.9;
        case ArabicMatchRank.none:
          reason = null;
          score = 0;
      }
      if (reason == ProductMatchReason.prefix &&
          text.normalizedName == query) {
        reason = ProductMatchReason.exactName;
        score = 0.95;
      }
    }

    if (reason == null) continue;

    // سعر التكلفة بيكسر التعادل: نفس السعر = دليل إضافي بسيط.
    if (unitCost > 0 && product.costPrice > 0) {
      final double diff = (product.costPrice - unitCost).abs() / unitCost;
      if (diff <= 0.01) score = (score + 0.04).clamp(0, 0.99).toDouble();
    }

    matches.add(ProductMatch(product: product, score: score, reason: reason));
  }

  matches.sort((ProductMatch a, ProductMatch b) {
    final int byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    return a.product.name.compareTo(b.product.name);
  });

  return matches.take(limit).toList(growable: false);
}
