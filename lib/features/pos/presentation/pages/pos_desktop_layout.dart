// lib/features/pos/presentation/pages/pos_desktop_layout.dart
//
// POS layout for desktop and wide-desktop screens (width ≥ 1024 dp).
//
// Approved desktop design (1366×768 base): a thin strip with the shift state
// and today's numbers, a dense product table in the middle, the cart column on
// the side, and the shortcut bar under everything. The phone and tablet
// layouts are separate files and are not touched by this one.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../cash/presentation/providers/cash_providers.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/category.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/category_providers.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../domain/entities/pos_cart.dart';
import '../dialogs/pos_payment_entry.dart' show PosPaymentMethod;
import '../services/pos_product_add_flow.dart';
import '../state/pos_catalog_view.dart';
import '../../../cash/presentation/widgets/shift_gate.dart';
import '../state/pos_keypad_state.dart';
import '../state/pos_providers.dart';
import '../state/pos_search_notifier.dart';
import '../widgets/pos_cart_list.dart';
import '../widgets/pos_categories_bar.dart' show posSelectedCategoryProvider;
import '../widgets/pos_customer_bar.dart';
import '../widgets/pos_drawer_button.dart';
import '../widgets/pos_pay_button.dart';
import '../widgets/pos_results_list.dart' show posStockMapProvider;
import '../widgets/pos_numeric_keypad.dart';
import '../widgets/pos_search_field.dart';
import '../widgets/pos_totals_bar.dart';
import '../../../../app/theme/app_colors.dart';

class PosDesktopLayout extends ConsumerWidget {
  const PosDesktopLayout({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // لوحة الأرقام الجانبية بتظهر بس لما يكون فيه خانة رقمية مختارة، وبتاخد
    // ٣٠٠ من العرض — الكتالوج هو اللي بيقصر، والسلة وبيان الدفع بيفضلوا زي ما
    // هم (اتجاه «ب» المعتمد).
    final PosKeypadTarget? keypadTarget = ref.watch(posKeypadProvider);

    return PosTouchInputScope(
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.fromLTRB(AppSpacing.s8, AppSpacing.s8, AppSpacing.s8, AppSpacing.s6),
          child: _PosShiftStrip(),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.s8, AppSpacing.s0, AppSpacing.s8, AppSpacing.s0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Right side in RTL: the product catalogue.
                const Expanded(child: _PosCatalogPanel()),
                const SizedBox(width: AppSpacing.s8),
                const SizedBox(width: 392, child: _PosCartPanel()),
                if (keypadTarget != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.s8),
                  const PosNumericKeypad(),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s6),
        DesktopShortcutBar(
          items: const <(String, String)>[
            ('F2', 'بحث'),
            ('F3', 'العميل'),
            ('F4', 'كمية'),
            ('F5', 'خصم'),
            ('F6', 'سعر'),
            ('F9', 'دفع'),
            ('Esc', 'إلغاء'),
          ],
        ),
      ],
      ),
    );
  }
}

// ============================================================================
// Shift / day strip
// ============================================================================

class _PosShiftStrip extends ConsumerWidget {
  const _PosShiftStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CompanyContextState contextState = ref.watch(companyContextProvider);
    final String? companyId = contextState.currentCompany?.id;
    final String? branchId = contextState.currentBranch?.id;

    final AsyncValue<dynamic> shiftAsync = ref.watch(activeShiftProvider);
    final bool shiftOpen = shiftAsync.valueOrNull != null;
    final DateTime? openedAt = shiftAsync.valueOrNull?.openedAt as DateTime?;

    final AsyncValue<SalesDayMonthTotals?> dayAsync = companyId == null
        ? const AsyncValue<SalesDayMonthTotals>.data(
            SalesDayMonthTotals(todayTotal: 0, todayCount: 0, monthTotal: 0, monthCount: 0),
          )
        : ref.watch(salesDayMonthTotalsProvider(
            SalesDayMonthArgs(companyId: companyId, branchId: branchId),
          ));
    final SalesDayMonthTotals? day = dayAsync.valueOrNull;

    return DesktopKpiStrip(
      items: <DeskKpi>[
        DeskKpi(
          'الوردية',
          shiftOpen
              ? 'مفتوحة ${openedAt == null ? '' : '· ${DateFormat('HH:mm', 'en_US').format(openedAt.toLocal())}'}'
              : 'مقفولة',
          color: shiftOpen ? DeskColors.success : DeskColors.warning,
          icon: shiftOpen ? Icons.lock_open_outlined : Icons.lock_outline,
        ),
        DeskKpi('مبيعات اليوم', day == null ? '—' : DeskFormat.money(day.todayTotal)),
        DeskKpi('فواتير اليوم', day == null ? '—' : DeskFormat.count(day.todayCount)),
        DeskKpi('الفرع', contextState.currentBranch?.name ?? '—'),
      ],
      trailing: <Widget>[
        // زرار قفل وردية أمس في مكان دائم صغير (بيظهر بس لما تكون فيه).
        const ShiftPreviousDayChip(dense: true),
        Text(
          AppFormatters.showCurrencySymbol
              ? 'الأسعار بالـ${AppFormatters.currencySymbol} · بدون ضريبة العرض'
              : 'الأسعار بدون ضريبة العرض',
          style: deskText(size: Desk.smallFontSize, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

// ============================================================================
// Catalogue panel
// ============================================================================

class _PosCatalogPanel extends ConsumerWidget {
  const _PosCatalogPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final PosSearchState search = ref.watch(posSearchProvider);
    final bool isSearching = search.isNotEmpty;

    final String? branchId = ref.watch(
      companyContextProvider.select((CompanyContextState s) => s.currentBranch?.id),
    );
    final Map<String, double> stockMap = branchId == null
        ? const <String, double>{}
        : (ref.watch(posStockMapProvider(branchId)).valueOrNull ?? const <String, double>{});

    final Map<String, String> unitNames = ref.watch(unitsProvider).maybeWhen(
          data: (List<Unit> units) => <String, String>{for (final Unit u in units) u.id: u.name},
          orElse: () => const <String, String>{},
        );

    final String? categoryId = ref.watch(posSelectedCategoryProvider);
    final PosCatalogView view =
        ref.watch(posCatalogViewProvider).valueOrNull ?? PosCatalogView.grid;

    final List<Product> products;
    if (isSearching) {
      products = ref.watch(posSearchResultsProvider).valueOrNull ?? const <Product>[];
    } else {
      final List<Product> all = ref.watch(productsProvider).valueOrNull ?? const <Product>[];
      products = all
          .where((Product p) => p.isActive)
          .where((Product p) => categoryId == null || p.categoryId == categoryId)
          .toList(growable: false);
    }

    return DesktopPanel(
      title: isSearching ? 'نتائج البحث' : 'الأصناف',
      subtitle: '${DeskFormat.count(products.length)} صنف',
      actions: <Widget>[
        _ViewToggle(view: view),
        const SizedBox(width: AppSpacing.s6),
        SizedBox(width: 280, child: const PosSearchField()),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const _CategoryChipsRow(),
          Expanded(
            child: products.isEmpty
                ? DeskEmpty(
                    icon: isSearching ? Icons.search_off_outlined : Icons.inventory_2_outlined,
                    message: isSearching
                        ? L10n.current.noMatchingProductFound
                        : L10n.current.searchForAProductOrScanItsBarcodeToAddIt,
                  )
                : view == PosCatalogView.grid
                    ? GridView.builder(
                        padding: const EdgeInsets.all(AppSpacing.s8),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 116,
                          mainAxisExtent: 102,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                        ),
                        itemCount: products.length,
                        itemBuilder: (BuildContext context, int index) {
                          final Product product = products[index];
                          return _ProductCard(
                            product: product,
                            unitName: unitNames[product.defaultUnitId],
                            stock: stockMap[product.id],
                            onAdd: () => posAddProductFlow(context, ref, product),
                          );
                        },
                      )
                    : _ProductTable(
                        products: products,
                        unitNames: unitNames,
                        stockMap: stockMap,
                      ),
          ),
          Container(
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
            decoration: BoxDecoration(
              color: DeskColors.headerBg,
              border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6))),
            ),
            child: Row(
              children: <Widget>[
                Text(
                  'اضغط على الكارت أو + لإضافته للسلة',
                  style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant),
                ),
                const Spacer(),
                Text(
                  '${DeskFormat.count(products.length)} صنف',
                  style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant, tabular: true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact catalogue card: name, price, unit and the available stock in the
/// colour of its state, with a quick add button. Sized for 5–6 cards per row
/// at 1366 and more at 1920.
class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.unitName,
    required this.stock,
    required this.onAdd,
  });

  final Product product;
  final String? unitName;
  final double? stock;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool outOfStock = stock != null && stock! <= 0;
    final (Color stockFg, Color stockBg) = stock == null
        ? (DeskColors.neutral, DeskColors.neutralBg)
        : stock! <= 0
            ? (DeskColors.danger, DeskColors.dangerBg)
            : stock! <= 3
                ? (DeskColors.warning, DeskColors.warningBg)
                : (DeskColors.success, DeskColors.successBg);

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: outOfStock ? null : onAdd,
        child: Container(
          padding: const EdgeInsets.fromLTRB(AppSpacing.s8, AppSpacing.s6, AppSpacing.s8, AppSpacing.s6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: outOfStock
                  ? scheme.outlineVariant.withValues(alpha: 0.5)
                  : scheme.outlineVariant.withValues(alpha: 0.9),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      product.name,
                      style: deskText(size: 11, weight: FontWeight.w700),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s4),
                  InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: outOfStock ? null : onAdd,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: outOfStock
                            ? scheme.surfaceContainerHighest
                            : scheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Icon(
                        Icons.add,
                        size: 13,
                        color: outOfStock ? scheme.onSurfaceVariant : scheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              if (unitName != null && unitName!.isNotEmpty)
                Text(
                  unitName!,
                  style: deskText(size: 10, color: scheme.onSurfaceVariant),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: AppSpacing.s2),
              Row(
                children: <Widget>[
                  // الكارت بيقصر لما لوحة الأرقام تفتح (الكتالوج بيدّي ٣٠٠ من
                  // عرضه)، فالسعر بيتقصّر بـ«...» بدل ما الصف يطفح.
                  Flexible(
                    child: Text(
                      DeskFormat.amount(product.sellingPrice),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: deskText(size: 12.5, weight: FontWeight.w800, color: scheme.primary, tabular: true),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s4),
                  Container(
                    height: 17,
                    constraints: const BoxConstraints(maxWidth: 42),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(color: stockBg, borderRadius: BorderRadius.circular(4)),
                    child: Center(
                      child: Text(
                        stock == null ? '—' : posFormatQuantity(stock!),
                        style: deskText(size: 10, weight: FontWeight.w700, color: stockFg, tabular: true),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grid/list switch for the catalogue. The choice is persisted, so the
/// cashier gets the same view next time.
class _ViewToggle extends ConsumerWidget {
  const _ViewToggle({required this.view});

  final PosCatalogView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    Widget button(IconData icon, PosCatalogView target, String tooltip) {
      final bool selected = view == target;
      return Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => ref.read(posCatalogViewProvider.notifier).set(target),
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: selected ? scheme.primary.withValues(alpha: 0.12) : AppColors.transparent,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: selected ? scheme.primary.withValues(alpha: 0.5) : scheme.outlineVariant,
              ),
            ),
            child: Icon(
              icon,
              size: 15,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        button(Icons.grid_view_outlined, PosCatalogView.grid, 'عرض كروت'),
        const SizedBox(width: AppSpacing.s3),
        button(Icons.view_list_outlined, PosCatalogView.table, 'عرض جدول'),
      ],
    );
  }
}

/// The dense table variant of the catalogue — same rows the desktop design
/// uses for invoices, at 30px per row.
class _ProductTable extends ConsumerWidget {
  const _ProductTable({
    required this.products,
    required this.unitNames,
    required this.stockMap,
  });

  final List<Product> products;
  final Map<String, String> unitNames;
  final Map<String, double> stockMap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const DesktopTableHeader(
          trailingWidth: 34,
          columns: <DesktopColumn>[
            DesktopColumn('الصنف', flex: 5),
            DesktopColumn('الباركود', width: 132),
            DesktopColumn('الوحدة', width: 70),
            DesktopColumn('السعر', width: 96, align: TextAlign.end),
            DesktopColumn('المتاح', width: 92, align: TextAlign.end),
          ],
        ),
        Expanded(
          child: ListView.builder(
            itemExtent: Desk.rowHeight,
            itemCount: products.length,
            itemBuilder: (BuildContext context, int index) {
              final Product product = products[index];
              final double? stock = stockMap[product.id];
              final (Color stockFg, Color stockBg) = stock == null
                  ? (DeskColors.neutral, DeskColors.neutralBg)
                  : stock <= 0
                      ? (DeskColors.danger, DeskColors.dangerBg)
                      : stock <= 3
                          ? (DeskColors.warning, DeskColors.warningBg)
                          : (DeskColors.success, DeskColors.successBg);
              return DesktopTableRow(
                leadingWidth: 34,
                leading: InkWell(
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => posAddProductFlow(context, ref, product),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(Icons.add, size: 14, color: scheme.primary),
                  ),
                ),
                onTap: () => posAddProductFlow(context, ref, product),
                cells: <Widget>[
                  DeskCell(
                    Text(
                      product.name,
                      style: deskText(weight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    flex: 5,
                  ),
                  DeskCell(
                    Text(
                      (product.barcode?.isNotEmpty ?? false) ? product.barcode! : (product.sku ?? '—'),
                      style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant, tabular: true),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    width: 132,
                  ),
                  DeskCell(
                    Text(
                      unitNames[product.defaultUnitId] ?? '—',
                      style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    width: 70,
                  ),
                  DeskCell(
                    Text(
                      DeskFormat.amount(product.sellingPrice),
                      style: deskText(weight: FontWeight.w600, tabular: true),
                    ),
                    width: 96,
                    align: TextAlign.end,
                  ),
                  DeskCell(
                    Container(
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6),
                      decoration: BoxDecoration(color: stockBg, borderRadius: BorderRadius.circular(5)),
                      child: Center(
                        child: Text(
                          stock == null ? '—' : posFormatQuantity(stock),
                          style: deskText(size: 11, weight: FontWeight.w700, color: stockFg, tabular: true),
                        ),
                      ),
                    ),
                    width: 92,
                    align: TextAlign.end,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CategoryChipsRow extends ConsumerWidget {
  const _CategoryChipsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ProductCategory>> categoriesAsync = ref.watch(categoriesProvider);
    final String? selected = ref.watch(posSelectedCategoryProvider);
    final List<ProductCategory> categories = categoriesAsync.valueOrNull ?? const <ProductCategory>[];

    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s4),
        children: <Widget>[
          DeskChip(
            label: L10n.current.all,
            selected: selected == null,
            onTap: () => ref.read(posSelectedCategoryProvider.notifier).state = null,
          ),
          for (final ProductCategory category in categories) ...<Widget>[
            const SizedBox(width: AppSpacing.s4),
            DeskChip(
              label: category.name,
              selected: selected == category.id,
              onTap: () => ref.read(posSelectedCategoryProvider.notifier).state = category.id,
            ),
          ],
        ],
      ),
    );
  }
}



// ============================================================================
// Cart column
// ============================================================================

class _PosCartPanel extends ConsumerWidget {
  const _PosCartPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final PosCart cart = ref.watch(posCartProvider);
    final String preferredMethod = ref.watch(posPreferredPaymentMethodProvider);

    return DesktopPanel(
      title: L10n.current.shoppingCart,
      subtitle: cart.isEmpty
          ? null
          : '${DeskFormat.count(cart.lines.length)} أصناف · ${DeskFormat.quantity(cart.totalQuantity)} قطعة',
      actions: <Widget>[
        if (cart.isNotEmpty)
          DeskIconButton(
            icon: Icons.delete_sweep_outlined,
            tooltip: 'تفريغ السلة',
            onPressed: () => ref.read(posCartProvider.notifier).clearLines(),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const PosCustomerBar(),
          Expanded(
            child: cart.isEmpty
                ? DeskEmpty(
                    icon: Icons.shopping_cart_outlined,
                    message: L10n.current.theCartIsEmpty,
                  )
                : const PosCartList(),
          ),
          const PosTotalsBar(),
          Container(
            padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s4, AppSpacing.s12, AppSpacing.s6),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6))),
            ),
            // Wrap مش Row: عمود السلة عرضه محدود، و5 طرق دفع بأسمائها
            // العربية مش بتدخل في سطر واحد. الـRow كان بيعمل Expanded لكل
            // شيب فيطفح النص (خطوط حمرا في الرندر)؛ الـWrap بينزلهم سطرين
            // والأسماء تفضل كاملة.
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final String method in PosPaymentMethod.all)
                  DeskChip(
                    label: PosPaymentMethod.label(method),
                    icon: PosPaymentMethod.icon(method),
                    selected: preferredMethod == method,
                    dense: false,
                    height: 44,
                    onTap: () =>
                        ref.read(posPreferredPaymentMethodProvider.notifier).state = method,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s2, AppSpacing.s12, AppSpacing.s12),
            child: Row(
              children: <Widget>[
                // على الديسكتوب في مساحة للاسم، فالزر بيظهر مكتوب.
                const PosDrawerButton(),
                const Expanded(
                  // ٦٠ بدل ٤٤: الزر الأساسي على جهاز الكاشير التاتش.
                  child: SizedBox(height: 60, child: PosPayButton()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
