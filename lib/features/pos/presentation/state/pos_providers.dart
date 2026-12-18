// lib/features/pos/presentation/state/pos_providers.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show FocusNode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/money.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/repositories/product_repository.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../domain/entities/pos_cart.dart';
import '../../domain/entities/pos_discount_input.dart';
import '../dialogs/pos_payment_entry.dart' show PosPaymentMethod;
import '../../domain/services/pos_tax_calculator.dart';
import 'pos_cart_notifier.dart';
import 'pos_search_notifier.dart';

// ============================================================================
// Primary providers
// ============================================================================

final NotifierProvider<PosCartNotifier, PosCart> posCartProvider =
    NotifierProvider<PosCartNotifier, PosCart>(PosCartNotifier.new);

final NotifierProvider<PosSearchNotifier, PosSearchState> posSearchProvider =
    NotifierProvider<PosSearchNotifier, PosSearchState>(
  PosSearchNotifier.new,
);

/// ⬇️ جديد: يتتبع المنتج الذي تمت إضافته للتو لتوجيه التركيز إلى حقل الكمية.
/// القيمة هي `key` الخاص بالسطر (productId::unitId).
final StateProvider<String?> focusedCartLineProvider =
    StateProvider<String?>((ref) => null);

/// الدفع المختار مبدئيًا من لوحة السلة على الديسكتوب. نافذة الدفع تبدأ عليه،
/// والافتراضي نقدي زي الأول.
final StateProvider<String> posPreferredPaymentMethodProvider =
    StateProvider<String>((ref) => PosPaymentMethod.cash);

/// السطر اللي حقل الكمية بتاعه ياخد التركيز (F4 على الديسكتوب).
final StateProvider<String?> posQuantityFocusProvider =
    StateProvider<String?>((ref) => null);

/// السطر اللي حقل السعر بتاعه ياخد التركيز (F6 على الديسكتوب).
final StateProvider<String?> posPriceFocusProvider =
    StateProvider<String?>((ref) => null);

/// خانة الخصم في بلوك الإجماليات (F5 على الديسكتوب).
final Provider<FocusNode> posDiscountFocusProvider = Provider<FocusNode>((ref) {
  final FocusNode node = FocusNode(debugLabel: 'pos-discount');
  ref.onDispose(node.dispose);
  return node;
});

/// وضع إدخال الخصم (مبلغ / نسبة) — حالة شاشة، مش متخزّنة في القاعدة.
///
/// `PosCart.discount` يفضل مبلغ دايمًا: النسبة بتتحوّل لمبلغ هنا قبل
/// [PosCartNotifier.setDiscount]، فكل اللي بيقرأ الخصم بعد كده (الفاتورة،
/// الطباعة، شيت الدفع، الإيصال) مش بيفرق معاه.
class PosDiscountInputNotifier extends Notifier<PosDiscountInput> {
  @override
  PosDiscountInput build() {
    // النسبة تفضل نسبة: لو السلة اتغيّرت (صنف اتزاد/اتشال) الخصم بيتحسب
    // من جديد على الإجمالي الجديد.
    ref.listen<PosTotals>(posTotalsProvider, (PosTotals? previous, PosTotals next) {
      if (state.mode != PosDiscountMode.percent) return;
      if (previous != null && previous.subtotal == next.subtotal) return;
      _applyPercent(next.subtotal);
    });
    return const PosDiscountInput();
  }

  /// تبديل الوضع. من المبلغ للنسبة بنودّي الرقم لنفس القيمة كنسبة، عشان
  /// الكاشير مايحسّش إن الخصم اتغيّر لمجرد إنه بدّل الوضع.
  void setMode(PosDiscountMode mode) {
    if (mode == state.mode) return;
    final PosTotals totals = ref.read(posTotalsProvider);

    // الرقم اللي في الخانة بيفضل زي ما هو، ومعناه هو اللي بيتغيّر.
    // الكاشير كتب 10 على 64 وبدّل لـ% → معناه «10%» = 57.60. قبل كده كان
    // بيحافظ على **المبلغ** فالناتج يفضل 54.00 والخانة تقول 10 — رقمين
    // متناقضين على شاشة واحدة.
    final double maxPercent = ref.read(maxDiscountPercentProvider);
    if (mode == PosDiscountMode.percent) {
      final double percent = PosDiscountInput.clampPercent(
        percent: totals.discount,
        maxPercent: maxPercent,
      );
      state = state.copyWith(mode: mode, percent: percent);
      _applyPercent(totals.subtotal, percent: percent);
      return;
    }

    // % → ج.م: نفس الرقم بقى مبلغ، مقصوص على سقف الشركة.
    final double amount = PosDiscountInput.clampAmount(
      amount: state.percent,
      subtotal: totals.subtotal,
      maxPercent: maxPercent,
    );
    state = state.copyWith(mode: mode);
    ref.read(posCartProvider.notifier).setDiscount(amount);
  }

  /// كتابة نسبة: بتتقصّ على سقف الشركة، والمبلغ بيتحسب على الإجمالي.
  void setPercent(double percent) {
    final double capped = PosDiscountInput.clampPercent(
      percent: percent,
      maxPercent: ref.read(maxDiscountPercentProvider),
    );
    state = state.copyWith(mode: PosDiscountMode.percent, percent: capped);
    _applyPercent(ref.read(posTotalsProvider).subtotal, percent: capped);
  }

  /// كتابة مبلغ: بيتقصّ على (الإجمالي × سقف الشركة).
  void setAmount(double amount) {
    final PosTotals totals = ref.read(posTotalsProvider);
    final double capped = PosDiscountInput.clampAmount(
      amount: amount,
      subtotal: totals.subtotal,
      maxPercent: ref.read(maxDiscountPercentProvider),
    );
    ref.read(posCartProvider.notifier).setDiscount(capped);
  }

  void _applyPercent(double subtotal, {double? percent}) {
    final double capped = PosDiscountInput.clampPercent(
      percent: percent ?? state.percent,
      maxPercent: ref.read(maxDiscountPercentProvider),
    );
    ref.read(posCartProvider.notifier).setDiscount(
          PosDiscountInput.amountForPercent(
            subtotal: subtotal,
            percent: capped,
          ),
        );
  }
}

final NotifierProvider<PosDiscountInputNotifier, PosDiscountInput>
    posDiscountInputProvider =
    NotifierProvider<PosDiscountInputNotifier, PosDiscountInput>(
  PosDiscountInputNotifier.new,
);

// ============================================================================
// Search results — server-side
// ============================================================================

final FutureProvider<List<Product>> posServerSearchProvider =
    FutureProvider<List<Product>>((ref) async {
  final PosSearchState search = ref.watch(posSearchProvider);
  if (search.isEmpty) {
    return const <Product>[];
  }

  bool isDisposed = false;
  ref.onDispose(() => isDisposed = true);

  await Future<void>.delayed(_debounceDelay);
  if (isDisposed) return const <Product>[];

  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) return const <Product>[];

  final ProductsPageResult page =
      await ref.read(productRepositoryProvider).listProductsPaged(
            companyId: companyId,
            offset: 0,
            limit: _maxResults,
            searchQuery: search.normalizedQuery,
            isActive: true,
            sortField: ProductSortField.name,
            sortAscending: true,
          );

  if (isDisposed) return const <Product>[];
  return page.items;
});

const Duration _debounceDelay = Duration(milliseconds: 200);
// كان 20: البحث بيجيب أول 20 نتيجة مرتّبة بالاسم بس، فأي صنف بيشارك
// بداية اسمه مع أكتر من 20 صنف كان بيختفي من النتائج نهائي.
const int _maxResults = 50;

final Provider<AsyncValue<List<Product>>> posSearchResultsProvider =
    Provider<AsyncValue<List<Product>>>((ref) {
  return ref.watch(posServerSearchProvider);
});

final Provider<bool> posHasSearchResultsProvider = Provider<bool>((ref) {
  final AsyncValue<List<Product>> results = ref.watch(posSearchResultsProvider);
  return results.maybeWhen(
    data: (List<Product> products) => products.isNotEmpty,
    orElse: () => false,
  );
});

// ============================================================================
// Totals
// ============================================================================

@immutable
class PosTotals extends Equatable {
  const PosTotals({
    required this.lineCount,
    required this.subtotal,
    required this.discount,
    required this.taxAmount,
    required this.total,
  });

  final int lineCount;
  final double subtotal;
  final double discount;
  final double taxAmount;
  final double total;

  bool get isEmpty => lineCount == 0;
  bool get isNotEmpty => lineCount > 0;

  @override
  List<Object?> get props =>
      <Object?>[lineCount, subtotal, discount, taxAmount, total];

  @override
  String toString() => 'PosTotals(lineCount: $lineCount, subtotal: $subtotal, '
      'discount: $discount, taxAmount: $taxAmount, total: $total)';
}

final Provider<PosTotals> posTotalsProvider = Provider<PosTotals>((ref) {
  final PosCart cart = ref.watch(posCartProvider);
  final double defaultTaxRate = ref.watch(defaultTaxRateProvider);

  final double afterDiscount =
      (cart.subtotalMoney - Money.fromDouble(cart.discount)).toDouble();
  final double tax = PosTaxCalculator.taxFor(
    afterDiscount: afterDiscount,
    manualTax: cart.taxAmount,
    defaultTaxRate: defaultTaxRate,
  );

  return PosTotals(
    lineCount: cart.lineCount,
    subtotal: cart.subtotal,
    discount: cart.discount,
    taxAmount: tax,
    total: PosTaxCalculator.totalFor(afterDiscount: afterDiscount, tax: tax),
  );
});
