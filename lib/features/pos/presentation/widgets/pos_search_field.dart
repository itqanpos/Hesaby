// lib/features/pos/presentation/widgets/pos_search_field.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/app_text_field.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/pos_cart_line.dart';
import '../../domain/services/barcode_scanner_service.dart';
import '../dialogs/pos_duplicate_line_dialog.dart';
import '../widgets/pos_unit_selector_sheet.dart';
import '../widgets/pos_mixed_carton_sheet.dart';
import '../services/mobile_scanner_service.dart';
import '../state/pos_focus_providers.dart';
import 'pos_results_list.dart' show posStockMapProvider;
import '../state/pos_providers.dart';
import '../state/pos_search_notifier.dart';
import '../../../../l10n/app_localizations.dart';
import '../services/pos_barcode_scan_flow.dart';
import '../services/pos_product_add_flow.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_feedback.dart';

/// POS search field — the cashier's primary input.
///
/// Responsibilities:
/// * Keep the local [TextEditingController] in sync with
///   `posSearchProvider`.
/// * **Debounce the notifier update** so a large catalogue is not filtered
///   on every keystroke.
/// * Use the shared [posSearchFocusNodeProvider] so the POS page can
///   focus this field via keyboard shortcuts (F2).
/// * Provide a Scan affordance backed by [BarcodeScannerService] when the
///   current platform supports a camera.
/// * Support HID scanners (USB / Bluetooth barcode readers) transparently:
///   those devices type into the focused field and press Enter, so
///   [TextField.onSubmitted] is used to trigger a quick-add when exactly
///   one product matches the query.
/// * Offer a clear button when the field is not empty.
class PosSearchField extends ConsumerStatefulWidget {
  const PosSearchField({super.key});

  @override
  ConsumerState<PosSearchField> createState() => _PosSearchFieldState();
}

class _PosSearchFieldState extends ConsumerState<PosSearchField> {
  static const BarcodeScannerService _scanner = MobileScannerServiceImpl();

  /// How long to wait after the last keystroke before pushing the query
  /// into the notifier.
  static const Duration _debounceDelay = Duration(milliseconds: 300);

  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  /// Pending debounce timer. `null` when no update is scheduled.
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    final String initial = ref.read(posSearchProvider).query;
    _controller = TextEditingController(text: initial);
    _focusNode = ref.read(posSearchFocusNodeProvider);
    _focusNode.addListener(_handleFocusChange);
    // الخانة ممكن تكون مركزة أصلًا وقت البناء (تبديل layout أو رجوع للشاشة)،
    // وساعتها الـlistener مش هيتنادى.
    if (_focusNode.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _selectAllIfAny();
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.removeListener(_handleFocusChange);
    _controller.dispose();
    // The FocusNode is owned by `posSearchFocusNodeProvider` and must not
    // be disposed here.
    super.dispose();
  }

  /// أول ما الخانة تاخد التركيز، النص القديم بيتحدد كله — فأول حرف جديد
  /// بيمسحه ويكتب مكانه، بدل ما الكاشير يمسح ست حروف قبل ما يبدأ.
  ///
  /// التحديد بيحصل **متزامن** مع التركيز، مش بعد الفريم: دوسة الإصبع اللي
  /// بتحط المؤشر جوه النص بتيجي بعد طلب التركيز، فبتلغي التحديد وبتسيب
  /// المؤشر في مكانها — يعني تعديل جزء من البحث لسه شغال.
  void _handleFocusChange() {
    if (!_focusNode.hasFocus) return;
    _selectAllIfAny();
  }

  /// نفس التحديد بس بعد ما الفريم يخلص — لمسارات التركيز اللي بتيجي من
  /// برّه الخانة (إضافة صنف، F2، زر المسح).
  void _selectAllAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_focusNode.hasFocus) return;
      _selectAllIfAny();
    });
  }

  void _selectAllIfAny() {
    final String text = _controller.text;
    if (text.isEmpty) return;
    if (_controller.selection.baseOffset == 0 &&
        _controller.selection.extentOffset == text.length) {
      return;
    }
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: text.length,
    );
  }

  // ---------------------------------------------------------------------------
  // Debounce helpers
  // ---------------------------------------------------------------------------

  void _scheduleQuery(String value) {
    _debounce?.cancel();
    _debounce = Timer(_debounceDelay, () {
      _debounce = null;
      if (!mounted) {
        return;
      }
      ref.read(posSearchProvider.notifier).setQuery(value);
    });
  }

  void _commitQueryNow(String value) {
    _debounce?.cancel();
    _debounce = null;
    ref.read(posSearchProvider.notifier).setQuery(value);
  }

  // ---------------------------------------------------------------------------
  // Handlers
  // ---------------------------------------------------------------------------

  void _handleQueryChanged(String value) {
    _scheduleQuery(value);
  }

  void _handleClear() {
    _debounce?.cancel();
    _debounce = null;
    _controller.clear();
    ref.read(posSearchProvider.notifier).clear();
    requestPosSearchFocus(ref);
  }

  Future<void> _handleScan() async {
    if (!_scanner.isSupported) {
      _showUnsupportedMessage();
      return;
    }

    // الموبايل: الكاميرا بقت بانر جوه الشاشة (قرار محمد ٣١/١٢) — الزرار
    // بيفتحها ويقفلها، والسلة بتفضل ظاهرة. الشاشة الكاملة بقت للتابلت
    // والويب بس، لأن مساحتهم مش بتسمح ببانر فوق السلة.
    if (posUsesInlineScanner(context)) {
      FocusScope.of(context).unfocus();
      final bool open = ref.read(posInlineScannerOpenProvider);
      ref.read(posInlineScannerOpenProvider.notifier).state = !open;
      return;
    }

    final String? barcode = await _scanner.scan(context);
    if (!mounted) {
      return;
    }
    if (barcode == null || barcode.trim().isEmpty) {
      return;
    }

    final String value = barcode.trim();

    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _lastSubmitted = value;

    await posScanBarcodeToCart(context, ref, value);
    if (!mounted) {
      return;
    }
    _finishQuickAdd();
  }

  Future<void> _handleSubmitted(String value) async {
    _commitQueryNow(value);
    _lastSubmitted = value;

    await Future<void>.delayed(Duration.zero);
    if (!mounted) {
      return;
    }

    await _quickAddIfSingleMatch();
  }

  /// آخر نص اتبعت للإضافة السريعة — بنقارن بيه قبل مسح الخانة.
  String _lastSubmitted = '';

  Future<void> _quickAddIfSingleMatch() async {
    final List<Product>? products =
        ref.read(posSearchResultsProvider).valueOrNull;
    if (products == null) {
      // Results still loading: nothing to decide yet.
      return;
    }

    if (products.isEmpty) {
      if (ref.read(posSearchProvider).normalizedQuery.isEmpty) {
        return;
      }
      _showMessage(L10n.current.noProductMatchesThatSearch);
      return;
    }

    if (products.length > 1) {
      _showMessage(
          L10n.current.moreThanOneProductMatchesPickTheProductFromTheLi);
      return;
    }

    final Product product = products.first;

    if (product.isMixedCarton) {
      if (!mounted) return;
      await showPosMixedCartonSheet(context: context, product: product);
      if (!mounted) return;
      _handleClear();
      return;
    }

    // منتج بأكتر من وحدة: الوحدة الافتراضية مش دايمًا اللي الكاشير عايزها
    // (كرتونة ولا قطعة)، فبنسيبه يختار بدل ما نضيفها بهدوء.
    // الإضافة بالوحدة الأساسية على طول؛ شيت الوحدات بس لو الأساسية مش
    // متاحة أو سعرها صفر. تغيير الوحدة بعد كده من سطر السلة.
    if (!posBaseUnitUsable(product, ref.read(unitsProvider).valueOrNull)) {
      if (!mounted) return;
      await showPosUnitSelectorSheet(context: context, product: product);
      if (!mounted) return;
      _handleClear();
      return;
    }

    // ⬇️ جلب المخزون الفعلي قبل الإضافة
    final double? stock = await _fetchStockFor(ref, product.id);
    if (!mounted) return;

    // ⬇️ فحص مسبق بناءً على المخزون الفعلي
    final PosCartLine? existing = findExistingCartLine(
      ref.read(posCartProvider),
      product.id,
      product.defaultUnitId,
    );

    if (stock != null) {
      final double currentQty = existing?.quantity ?? 0;
      final double newQty = currentQty + 1;
      if (newQty > stock) {
        _showMessage(
          stock <= 0
              ? L10n.current.noStockLeftFor(product.name)
              : L10n.current.onlyAvailableAndYouAlreadyHaveInTheCart(
                  product.name,
                  _formatQty(stock),
                  _formatQty(currentQty),
                ),
        );
        _finishQuickAdd();
        return;
      }
    }

    switch (posQuickAddProduct(ref, product, availableStock: stock)) {
      case PosQuickAddResult.success:
        _finishQuickAdd();
        // صنف كان موجود في السلة: الكمية اتزادت، وبنقول للكاشير كام — من غير
        // ما نوقف المسح بدايلوج زي الأول.
        if (existing != null) {
          posShowDuplicateNotice(
            context,
            productName: product.name,
            newQuantity: existing.quantity + 1,
            unitName: existing.unitName,
          );
        }
      case PosQuickAddResult.noBranch:
        _showMessage(L10n.current.chooseTheBranchBeforeAddingProducts);
      case PosQuickAddResult.unitsNotLoaded:
        _showMessage(L10n.current.theUnitsAreStillLoadingTryAgain);
      case PosQuickAddResult.noDefaultUnit:
        _showMessage(L10n.current.couldNotWorkOutTheDefaultUnitForThisProduct);
      case PosQuickAddResult.rejected:
        if (stock != null) {
          _showMessage(
            stock <= 0
                ? L10n.current.noStockLeftFor(product.name)
                : L10n.current.onlyAvailable(product.name, _formatQty(stock)),
          );
        } else {
          _showMessage(L10n.current.couldNotAddToTheCart(product.name));
        }
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    showAppMessage(context, message);
  }

  void _finishQuickAdd() {
    // بنمسح بس لو الخانة لسه فيها نفس النص اللي اتبعت. لو الكاشير بدأ يكتب
    // كلمة تانية، نصه بيفضل والبحث الجديد بيكمل (ومايلغيش الـdebounce بتاعه).
    if (_controller.text.trim() == _lastSubmitted.trim()) {
      _debounce?.cancel();
      _debounce = null;
      _controller.clear();
      ref.read(posSearchProvider.notifier).clear();
    }
    _focusNode.requestFocus();
  }

  void _showUnsupportedMessage() {
    showAppMessage(
      context,
      L10n.current.cameraScanningIsNotSupportedOnThisDeviceUseAnExt,
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(posSearchSelectAllTickProvider, (int? _, int __) {
      _selectAllAfterFrame();
    });
    ref.listen<PosSearchState>(
      posSearchProvider,
      (PosSearchState? previous, PosSearchState next) {
        // ما نكتبش فوق اللي الكاشير بيكتبه. مسار الإضافة السريع بينضّف
        // الـprovider، وكان بيوصل هنا وبيمسح الكلمة الجديدة — نفس باج فاتورة
        // الشراء.
        if (_focusNode.hasFocus) return;
        if (next.query != _controller.text) {
          _controller.value = TextEditingValue(
            text: next.query,
            selection: TextSelection.collapsed(
              offset: next.query.length,
            ),
          );
        }
      },
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.s12, AppSpacing.s0, AppSpacing.s12, AppSpacing.s8),
      child: AppTextField(
        controller: _controller,
        focusNode: _focusNode,
        hint: L10n.current.searchByNameCodeOrScanTheBarcode,
        prefixIcon: Icons.search,
        autofocus: false,
        enabled: true,
        textInputAction: TextInputAction.search,
        onChanged: _handleQueryChanged,
        onSubmitted: _handleSubmitted,
        suffixIcon: ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (
            BuildContext context,
            TextEditingValue value,
            Widget? _,
          ) {
            return _SuffixActions(
              // The camera scanner only exists on Android, iOS and the web.
              // On the Windows desktop build the button could only ever show
              // "not supported", so it is not drawn at all: a cashier there
              // uses a USB scanner, which types into this field and Enter
              // adds the single match.
              showScan: _scanner.isSupported,
              showClear: value.text.isNotEmpty,
              onScan: _handleScan,
              onClear: _handleClear,
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  static String _formatQty(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }
}

// ============================================================================
// Stock helper — mirrors the one in pos_results_list.dart
// ============================================================================

/// Returns the current stock of [productId] in the active branch, or
/// `null` if it cannot be determined (no branch, network error, missing
/// balance). When `null`, the caller should skip the local pre-check and
/// let the server be the source of truth.
///
/// NOTE: assumes [InventoryBalance] exposes a `quantityOnHand` numeric
/// field. If the field name differs, adjust the accessor below.
Future<double?> _fetchStockFor(WidgetRef ref, String productId) async {
  try {
    final String? branchId = ref.read(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentBranch?.id,
      ),
    );
    if (branchId == null) return null;

    // رصيد المخزن اللي نقطة البيع شغالة عليه.
    final Map<String, double> stock =
        await ref.read(posStockMapProvider(branchId).future);
    return stock[productId] ?? 0;
  } on Object {
    return null;
  }
}

// ============================================================================
// Suffix actions — Scan + Clear
// ============================================================================

class _SuffixActions extends StatelessWidget {
  const _SuffixActions({
    required this.showScan,
    required this.showClear,
    required this.onScan,
    required this.onClear,
  });

  /// Whether this platform has a camera scanner at all.
  final bool showScan;
  final bool showClear;
  final VoidCallback onScan;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showScan)
          IconButton(
            tooltip: L10n.current.scanBarcode,
            icon: Icon(
              Icons.qr_code_scanner,
              color: scheme.onSurfaceVariant,
            ),
            onPressed: onScan,
          ),
        if (showClear)
          IconButton(
            tooltip: L10n.current.clearSearch,
            icon: Icon(
              Icons.close,
              color: scheme.onSurfaceVariant,
            ),
            onPressed: onClear,
          ),
      ],
    );
  }
}
