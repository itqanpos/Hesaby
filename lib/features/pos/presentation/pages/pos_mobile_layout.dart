// lib/features/pos/presentation/pages/pos_mobile_layout.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../cash/presentation/widgets/shift_gate.dart';
import '../../../products/domain/entities/product.dart';
import '../services/pos_barcode_scan_flow.dart';
import '../state/pos_providers.dart';
import '../state/pos_search_notifier.dart';
import '../widgets/pos_bottom_panel.dart';
import '../widgets/pos_inline_barcode_scanner.dart';
import '../widgets/pos_cart_list.dart';
import '../widgets/pos_customer_bar.dart';
import '../widgets/pos_results_list.dart';
import '../widgets/pos_search_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../app/theme/app_colors.dart';

/// POS layout for mobile screens (width < 600 dp).
///
/// Layout, top to bottom:
/// * [PosCustomerBar]     — attached customer.
/// * [PosSearchField]     — name / SKU / barcode search.
/// * Middle area:
///     - **Not searching**: cart fills the entire middle area.
///     - **Searching**:     a floating results dropdown hangs under the
///                          search field, over the cart; picking a product
///                          closes it and the cart keeps its place.
/// * [PosInlineBarcodeScanner] — بانر الكاميرا أعلى الشاشة لما الكاشير
///                          يفتح المسح (قرار محمد ٣١/١٢): الكاميرا بتاخد
///                          ~٣٣٪ من فوق، والسلة والبنود والإجماليات
///                          تحتها ظاهرة ومتفاعلة.
/// * [PosBottomPanel]     — compact totals + pay button. **Keyboard closed
///                          only** (see below).
///
/// Keyboard behaviour (Mohamed, 2026-12-21): while the cashier is typing, the
/// totals/pay block is **removed from the layout**, not squeezed above the
/// keyboard — the whole freed height goes to the search field, the results and
/// the cart. When the keyboard closes the block comes back, pinned at the
/// bottom. The screen itself is built with `resizeToAvoidBottomInset: false`,
/// so the keyboard height is subtracted here explicitly.
class PosMobileLayout extends ConsumerStatefulWidget {
  const PosMobileLayout({super.key});

  @override
  ConsumerState<PosMobileLayout> createState() => _PosMobileLayoutState();
}

class _PosMobileLayoutState extends ConsumerState<PosMobileLayout> {
  /// مفتاح البلوك السفلي: بنقيس ارتفاعه الفعلي بدل ما نفترضه.
  final GlobalKey _panelKey = GlobalKey();
  double _panelHeight = 0;

  /// مفتاح الـStack: بندي الطبقة العائمة إحداثياتها بالنسبة له.
  final GlobalKey _stackKey = GlobalKey();

  /// مفتاح خانة البحث: قائمة النتايج بتتعلّق تحت آخرها بالظبط.
  final GlobalKey _searchKey = GlobalKey();
  double _searchBottom = 0;

  /// قياس ارتفاع البلوك بعد كل بناء. القيمة بتتغيّر مع حجم خط المستخدم،
  /// فمش صح نحسبها بثابت.
  void _measurePanel() {
    final RenderObject? box = _panelKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final double h = box.size.height;
    if ((h - _panelHeight).abs() > 0.5 && mounted) {
      setState(() => _panelHeight = h);
    }
  }

  /// آخر خانة البحث بالنسبة للـStack — الطبقة العائمة بتتعلّق تحته مباشرة.
  void _measureSearch() {
    final RenderObject? field = _searchKey.currentContext?.findRenderObject();
    final RenderObject? stack = _stackKey.currentContext?.findRenderObject();
    if (field is! RenderBox || stack is! RenderBox || !field.hasSize) return;
    final double bottom =
        field.localToGlobal(Offset(0, field.size.height), ancestor: stack).dy;
    if ((bottom - _searchBottom).abs() > 0.5 && mounted) {
      setState(() => _searchBottom = bottom);
    }
  }

  /// باركود اتقرأ من بانر الكاميرا: يتضاف للسلة على طول، والكاميرا تفضل
  /// مفتوحة للصنف اللي بعده (مفيش شاشة بتفتح ومفيش إغلاق).
  Future<void> _handleScannedBarcode(String value) async {
    await posScanBarcodeToCart(context, ref, value);
  }

  void _closeInlineScanner() {
    ref.read(posInlineScannerOpenProvider.notifier).state = false;
  }

  @override
  Widget build(BuildContext context) {
    final PosSearchState search = ref.watch(posSearchProvider);
    final bool isSearching = search.isNotEmpty;
    final bool scannerOpen = ref.watch(posInlineScannerOpenProvider);

    // الشاشة (`resizeToAvoidBottomInset: false`) مش بتتصغّر مع الكيبور.
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurePanel();
      _measureSearch();
    });

    // ⚠️ شكل الشجرة **ثابت** في الحالتين (Stack فيه عنصرين). أي تبديل في شكل
    // الشجرة لحظة ما الكيبورد بيفتح (Column ← Stack) بيعيد تركيب خانة البحث،
    // وiOS Safari بيسيب الكيبورد أول ما الـinput بتاع Flutter يتنقل في الـDOM.
    // النتيجة اللي محمد شافها: دوس على البحث → مفيش كيبورد خالص.
    final Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // بانر الكاميرا: أول حاجة في الشاشة، والسلة تحته زي ما هي.
        if (scannerOpen)
          PosInlineBarcodeScanner(
            onDetected: _handleScannedBarcode,
            onClose: _closeInlineScanner,
          ),
        // شيب «اقفل وردية أمس» — بيظهر بس لما تكون فيه وردية من يوم سابق.
        const Padding(
          padding: EdgeInsets.fromLTRB(
              AppSpacing.s12, AppSpacing.s8, AppSpacing.s12, AppSpacing.s0),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ShiftPreviousDayChip(),
          ),
        ),
        const PosCustomerBar(),
        KeyedSubtree(key: _searchKey, child: const PosSearchField()),
        // السلة دايمًا هي المحتوى؛ نتايج البحث بتيجي طبقة عائمة فوقها.
        // عنوان «السلة» بيظهر وقت البحث بس (زي الشاشة اللي محمد شافها).
        Expanded(child: _CartSection(showLabel: isSearching)),
      ],
    );

    // المحتوى بيقف فوق الكيبور لما يفتح (viewInsets)، وفوق البلوك السفلي لما
    // يقفل. البلوك نفسه ثابت في آخر الشاشة الحقيقية، والكيبورد بيطلع فوقه
    // فيغطيه — مش بنشيله ومش بنزنقه فوق الكيبورد.
    final double contentBottom = keyboard > 0 ? keyboard : _panelHeight;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final AsyncValue<List<Product>> results =
            ref.watch(posSearchResultsProvider);
        final int rows = results.valueOrNull?.length ?? 0;
        final bool wantsResults =
            isSearching && (rows > 0 || results.isLoading);

        // الطبقة العائمة: تحت خانة البحث، وفوق السلة، ومسقوفة عشان متغطيش
        // بلوك الإجماليات المثبّت في الآخر.
        final double stackHeight = constraints.maxHeight;
        final double areaBottom = stackHeight - contentBottom;
        final double layerTop = _searchBottom + AppSpacing.s4;
        final double roomForLayer = areaBottom - layerTop - AppSpacing.s8;
        final double screenCap = MediaQuery.sizeOf(context).height * 0.4;
        final double layerCap =
            roomForLayer < screenCap ? roomForLayer : screenCap;

        final Widget? resultsLayer =
            wantsResults && _searchBottom > 0 && layerCap > _kResultRowHeight
                ? _ResultsDropdown(
                    top: layerTop,
                    maxHeight: layerCap,
                    rows: rows,
                  )
                : null;

        return Stack(
          key: _stackKey,
          children: <Widget>[
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              bottom: contentBottom,
              child: content,
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child:
                  KeyedSubtree(key: _panelKey, child: const PosBottomPanel()),
            ),
            // ⬇️ آخر عنصر في الـStack: إضافته أو شيله مش بتحرّك عناصر قبله،
            // فخانة البحث مش بتتعمل من جديد.
            if (resultsLayer != null) resultsLayer,
          ],
        );
      },
    );
  }
}

// ============================================================================
// Cart section — السلة + عنوانها وقت البحث
// ============================================================================

class _CartSection extends StatelessWidget {
  const _CartSection({required this.showLabel});

  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool tight =
            constraints.maxHeight < _kLabelsHeight + _cartRowFloor(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showLabel && !tight)
              _SectionLabel(
                icon: Icons.shopping_cart_outlined,
                label: L10n.current.cart,
                tone: _LabelTone.neutral,
              ),
            const Expanded(child: _CartArea()),
          ],
        );
      },
    );
  }
}

// ============================================================================
// Results dropdown — قائمة منسدلة تحت خانة البحث
// ============================================================================

/// نتايج البحث كقائمة منسدلة عائمة: خلفية + حواف مدوّرة + ظل، بتقعد تحت
/// خانة البحث مباشرة وفوق السلة، وبتختفي خالص أول ما الكاشير يختار صنف.
///
/// الارتفاع على قد المحتوى بسقف محسوب (٤٠٪ من الشاشة، ومايعدّيش بداية بلوك
/// الإجماليات)، ولو النتايج أكتر من السقف بتتمرّر جوّاها.
class _ResultsDropdown extends StatelessWidget {
  const _ResultsDropdown({
    required this.top,
    required this.maxHeight,
    required this.rows,
  });

  final double top;
  final double maxHeight;
  final int rows;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    // عنوان الطبقة + حشوها الرأسي.
    const double chrome = _kLabelsHeight / 2 + AppSpacing.s8;
    final int fitRows = ((maxHeight - chrome) / _kResultRowHeight).floor();
    final int shownRows =
        rows > 0 ? (rows < fitRows ? rows : (fitRows < 1 ? 1 : fitRows)) : 1;
    final double listHeight = shownRows * _kResultRowHeight + AppSpacing.s8;

    return Positioned(
      top: top,
      left: AppSpacing.s8,
      right: AppSpacing.s8,
      child: Material(
        color: scheme.surface,
        elevation: 8,
        borderRadius: BorderRadius.circular(AppColors.radiusCard),
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppColors.radiusCard),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _SectionLabel(
                  icon: Icons.search,
                  label: L10n.current.searchResults,
                  tone: _LabelTone.accent,
                ),
                SizedBox(
                  height: listHeight,
                  // ⬇️ compact: true — قائمة خطية بدون كروت على الهاتف
                  child: const PosResultsList(compact: true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Cart area — صف صنف واحد على الأقل
// ============================================================================

/// السلة بتاخد المساحة اللي فضلت، لكن مش أقل من صف صنف كامل.
///
/// الكيبورد بياكل تلت الشاشة، والبلوك السفلي وخانة البحث بيكبروا مع حجم خط
/// المستخدم، فكانت السلة بتتضغط لصفر والكاشير مايشوفش أصنافه (شرطة رفيعة
/// مكان الصف). لو المساحة أقل من صف، بنديها صف وبنخليها تتحرك جوّاها.
class _CartArea extends StatelessWidget {
  const _CartArea();

  @override
  Widget build(BuildContext context) {
    final double rowFloor = _cartRowFloor(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxHeight >= rowFloor) return const PosCartList();
        return SingleChildScrollView(
          child: SizedBox(height: rowFloor, child: const PosCartList()),
        );
      },
    );
  }
}

/// ارتفاع صف نتيجة بحث واحدة (الصف ≈ ٥٦ + فاصل).
const double _kResultRowHeight = 58;

/// عنوانا «نتائج البحث» و«السلة».
const double _kLabelsHeight = 48;

/// ارتفاع صف صنف واحد في السلة (بدون حجم الخط).
const double _kCartRowHeight = 56;

/// حد صف السلة بحجم خط المستخدم نفسه.
double _cartRowFloor(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(_kCartRowHeight);

// ============================================================================
// Small helpers
// ============================================================================

enum _LabelTone { accent, neutral }

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.icon,
    required this.label,
    required this.tone,
  });

  final IconData icon;
  final String label;
  final _LabelTone tone;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color color =
        tone == _LabelTone.accent ? scheme.primary : scheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.s12, AppSpacing.s4, AppSpacing.s12, AppSpacing.s2),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: AppSpacing.s6),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
            ),
          ),
          const Spacer(),
          Container(
            width: 24,
            height: 2,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}
