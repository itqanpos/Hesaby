// lib/features/pos/presentation/pages/pos_mobile_layout.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../cash/presentation/widgets/shift_gate.dart';
import '../../../products/domain/entities/product.dart';
import '../state/pos_providers.dart';
import '../state/pos_search_notifier.dart';
import '../widgets/pos_bottom_panel.dart';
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
///     - **Searching**:     search results and cart share the middle area
///                          equally; each keeps at least one visible row and
///                          scrolls inside itself.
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

  @override
  Widget build(BuildContext context) {
    final PosSearchState search = ref.watch(posSearchProvider);
    final bool isSearching = search.isNotEmpty;

    // الشاشة (`resizeToAvoidBottomInset: false`) مش بتتصغّر مع الكيبور.
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;

    WidgetsBinding.instance.addPostFrameCallback((_) => _measurePanel());

    // ⚠️ شكل الشجرة **ثابت** في الحالتين (Stack فيه عنصرين). أي تبديل في شكل
    // الشجرة لحظة ما الكيبورد بيفتح (Column ← Stack) بيعيد تركيب خانة البحث،
    // وiOS Safari بيسيب الكيبورد أول ما الـinput بتاع Flutter يتنقل في الـDOM.
    // النتيجة اللي محمد شافها: دوس على البحث → مفيش كيبورد خالص.
    final Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // شيب «اقفل وردية أمس» — بيظهر بس لما تكون فيه وردية من يوم سابق.
        const Padding(
          padding: EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s8, AppSpacing.s12, AppSpacing.s0),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ShiftPreviousDayChip(),
          ),
        ),
        const PosCustomerBar(),
        const PosSearchField(),
        Expanded(
          child: isSearching ? const _SplitView() : const _CartArea(),
        ),
      ],
    );

    // المحتوى بيقف فوق الكيبور لما يفتح (viewInsets)، وفوق البلوك السفلي لما
    // يقفل. البلوك نفسه ثابت في آخر الشاشة الحقيقية، والكيبورد بيطلع فوقه
    // فيغطيه — مش بنشيله ومش بنزنقه فوق الكيبورد.
    final double contentBottom = keyboard > 0 ? keyboard : _panelHeight;

    return Stack(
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
          child: KeyedSubtree(key: _panelKey, child: const PosBottomPanel()),
        ),
      ],
    );
  }
}

// ============================================================================
// Split view — results + cart
// ============================================================================

class _SplitView extends ConsumerWidget {
  const _SplitView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // النتايج والسلة بيتقاسموا المساحة بالتساوي، وكل واحد فيهم له حد أدنى
    // صف ظاهر كامل وبيعمل سكرول جوّاه. لو المساحة أقل من صفين + العنوانين،
    // العنوانين (ديكور) بيتشالوا والاتنين بيتحطّوا في منطقة بتتحرك.
    final AsyncValue<List<Product>> results =
        ref.watch(posSearchResultsProvider);
    final int rows = results.valueOrNull?.length ?? 0;
    final bool wantsResults = rows > 0 || results.isLoading;

    final double cartFloor = _cartRowFloor(context);
    final double resultsFloor = _resultsRowFloor(context);
    final double halfFloor =
        cartFloor > resultsFloor ? cartFloor : resultsFloor;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double available = constraints.maxHeight;
        final bool tight = available < _kLabelsHeight + 2 * halfFloor;

        if (!wantsResults) {
          // مفيش نتايج: السلة بتاخد المساحة كلها.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (!tight)
                _SectionLabel(
                  icon: Icons.shopping_cart_outlined,
                  label: L10n.current.cart,
                  tone: _LabelTone.neutral,
                ),
              const Expanded(child: _CartArea()),
            ],
          );
        }

        if (tight) {
          // مساحة ضيقة جدًا: صف نتيجة + صف سلة، والمنطقة كلها بتتحرك.
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(
                  height: resultsFloor,
                  child: const PosResultsList(compact: true),
                ),
                const _ThinDivider(),
                SizedBox(height: cartFloor, child: const PosCartList()),
              ],
            ),
          );
        }

        // قسم النتايج بيتقاس على محتواه بسقف نص المساحة الوسطى: بنتيجة أو
        // اتنين مبيبقاش فيه فراغ ميت بين آخر نتيجة والسلة، والسلة بتبدأ
        // تحته مباشرة. لو النتايج أكتر من السقف، الليستة بتتحرك جوّاها.
        final double room = available - _kLabelsHeight;
        final double halfCap = room / 2;
        final double cartKeep = cartFloor;
        final double cap = halfCap < room - cartKeep ? halfCap : room - cartKeep;
        final double desired =
            rows > 0 ? rows * _kResultRowHeight + AppSpacing.s8 : resultsFloor;
        final double resultsHeight =
            desired < cap ? desired : (cap < resultsFloor ? resultsFloor : cap);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _SectionLabel(
              icon: Icons.search,
              label: L10n.current.searchResults,
              tone: _LabelTone.accent,
            ),
            SizedBox(
              height: resultsHeight,
              // ⬇️ compact: true — قائمة خطية بدون كروت على الهاتف
              child: const PosResultsList(compact: true),
            ),
            const _ThinDivider(),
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

/// حد صف النتيجة بحجم خط المستخدم نفسه.
double _resultsRowFloor(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(_kResultRowHeight);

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
    final Color color = tone == _LabelTone.accent
        ? scheme.primary
        : scheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s4, AppSpacing.s12, AppSpacing.s2),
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

class _ThinDivider extends StatelessWidget {
  const _ThinDivider();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
      color: scheme.outlineVariant.withValues(alpha: 0.5),
    );
  }
}
