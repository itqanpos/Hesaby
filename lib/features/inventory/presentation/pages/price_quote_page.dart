// lib/features/inventory/presentation/pages/price_quote_page.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../../reports/presentation/widgets/report_print_action.dart';
import '../../domain/entities/price_quote.dart';
import '../../../../core/money/latin_digits_formatter.dart';

/// عرض أسعار — a printable / shareable quote of the catalog.
///
/// Every active product is on the sheet with its selling price. The price can
/// be edited per line, but only inside the product's own minimum and maximum
/// (`products.min_selling_price` / `max_selling_price`); the range is shown
/// under each price field and a price outside it blocks printing instead of
/// silently producing a quote the shop is not allowed to send.
///
/// The edited price belongs to the quote only: nothing here writes to the
/// product.
class PriceQuotePage extends ConsumerStatefulWidget {
  const PriceQuotePage({super.key});

  @override
  ConsumerState<PriceQuotePage> createState() => _PriceQuotePageState();
}

class _PriceQuotePageState extends ConsumerState<PriceQuotePage> {
  final Map<String, TextEditingController> _priceControllers =
      <String, TextEditingController>{};
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _customerController = TextEditingController();

  String _search = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final List<Product>? products = ref.read(productsProvider).valueOrNull;
      if (products != null) _seed(products);
    });
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _customerController.dispose();
    for (final TextEditingController controller in _priceControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onSearchChanged() {
    final String next = _searchController.text.trim();
    if (next == _search) return;
    setState(() => _search = next);
  }

  /// Creates one price field per active product that does not have one yet.
  /// Prices start at the catalog selling price, so the sheet opens as a
  /// complete price list, and a product added in another tab gets its field the
  /// next time the catalog reloads.
  void _seed(List<Product> products) {
    bool added = false;
    for (final Product product in products) {
      if (!product.isActive) continue;
      if (_priceControllers.containsKey(product.id)) continue;
      _priceControllers[product.id] =
          TextEditingController(text: _moneyText(product.sellingPrice));
      added = true;
    }
    if (!added || !mounted) return;
    setState(() {});
  }

  void _resetPrices(List<Product> products) {
    for (final Product product in products) {
      _priceControllers[product.id]?.text = _moneyText(product.sellingPrice);
    }
    setState(() {});
  }

  PriceQuote _buildQuote(
    List<Product> products,
    Map<String, String> unitNames,
  ) {
    final List<PriceQuoteLine> lines = <PriceQuoteLine>[];
    for (final Product product in products) {
      // A product without a field yet (catalog still loading) stays off the
      // quote instead of appearing at a price of zero.
      if (!_priceControllers.containsKey(product.id)) continue;
      lines.add(
        PriceQuoteLine(
          productId: product.id,
          name: product.name,
          unitName: unitNames[product.defaultUnitId] ?? '',
          // The quote is a price list: one line per product, no quantity.
          quantity: 1,
          price: Money.tryParse(_priceControllers[product.id]?.text) ??
              Money.zero,
          minPrice: _moneyOrNull(product.minSellingPrice),
          maxPrice: _moneyOrNull(product.maxSellingPrice),
        ),
      );
    }
    return PriceQuote(
      lines: lines,
      customerName: _customerController.text.trim(),
    );
  }

  /// The printable document. `null` while the quote is not printable, which is
  /// what disables the print / share action.
  ReportDocument? _buildDocument(PriceQuote quote) {
    if (!quote.isValid) return null;

    final CompanyContextState context = ref.read(companyContextProvider);
    final List<PriceQuoteLine> lines = quote.includedLines;

    return ReportDocument(
      title: 'عرض أسعار',
      companyName: context.currentCompany?.name ?? '—',
      generatedAt: DateTime.now(),
      // The quote is the product list with its prices under the company name:
      // no branch, no period, no department count, no customer block, and no
      // quantities or line totals, so the price columns carry it on their own.
      headerStyle: ReportHeaderStyle.companyAndTitle,
      sections: <ReportSection>[
        ReportSection(
          table: ReportTable(
            headers: <String>['السعر', 'الوحدة', 'الصنف'],
            flex: <double>[1.0, 0.9, 2.6],
            thermalLabelColumn: 2,
            thermalValueColumn: 0,
            thermalDetailColumn: 1,
            // اسم الصنف بيبدأ من يمين خليته — زي الشاشة — في A4 وفي 80 مم.
            // كان مضبوط «شمال» فالسطر العربي كان بيبدأ من نص الخانة.
            rightAlignedColumns: const <int>[2],
            // والجدول هو المستند نفسه على 80 مم: بيتطبع كجدول زي A4 (رؤوس
            // وخطوط ومحاذاة)، ومقسّم على صفحات لو الأصناف كتير.
            thermalTable: true,
            // عرض الأعمدة على 80 مم: السعر 18 مم والوحدة 13 مم (الأرقام ما
            // تتقطّعش سطر)، والباقي لاسم الصنف.
            thermalColumnWidths: const <double>[18, 13, 0],
            rows: <List<String>>[
              for (final PriceQuoteLine line in lines)
                <String>[
                  AppFormatters.money(line.price.toDouble()),
                  line.unitName,
                  line.name,
                ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Product>> productsAsync =
        ref.watch(productsProvider);
    final AsyncValue<List<Unit>> unitsAsync = ref.watch(unitsProvider);

    ref.listen<AsyncValue<List<Product>>>(productsProvider,
        (AsyncValue<List<Product>>? previous, AsyncValue<List<Product>> next) {
      final List<Product>? products = next.valueOrNull;
      if (products == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _seed(products);
      });
    });

    final Map<String, String> unitNames = <String, String>{
      for (final Unit unit in unitsAsync.valueOrNull ?? const <Unit>[])
        unit.id: unit.name,
    };

    final List<Product> activeProducts = <Product>[
      for (final Product product in productsAsync.valueOrNull ?? const <Product>[])
        if (product.isActive) product,
    ];

    final PriceQuote quote = _buildQuote(activeProducts, unitNames);
    final List<PriceQuoteLine> invalid = quote.invalidLines;
    final Map<String, PriceQuoteLine> linesById = <String, PriceQuoteLine>{
      for (final PriceQuoteLine line in quote.lines) line.productId: line,
    };

    final String needle = _search.toLowerCase();
    final List<Product> visibleProducts = needle.isEmpty
        ? activeProducts
        : activeProducts.where((Product product) {
            if (product.name.toLowerCase().contains(needle)) return true;
            final String sku = product.sku?.toLowerCase() ?? '';
            return sku.contains(needle);
          }).toList(growable: false);

    return AppShell(
      appBar: AppBar(
        title: const Text('عرض أسعار'),
      ),
      // الهيدر: رجوع + إشعارات + ⋮ بس. الإجراءين بقوا بنود جوه المنيو.
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.restart_alt,
          label: 'إعادة الأسعار للقائمة',
          isEnabled: activeProducts.isNotEmpty,
          onSelected: () => _resetPrices(activeProducts),
        ),
        PageAction(
          icon: Icons.ios_share,
          label: 'طباعة / مشاركة',
          onSelected: () =>
              printReportDocument(context, ref, _buildDocument(quote)),
        ),
      ],
      body: productsAsync.when(
        loading: () => const AppLoader(),
        error: (Object error, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل الأصناف',
          message: 'حدث خطأ: $error',
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.invalidate(productsProvider),
        ),
        data: (List<Product> _) {
          if (activeProducts.isEmpty) {
            return const AppEmptyView(
              icon: Icons.inventory_2_outlined,
              title: 'لا توجد أصناف',
              message: 'أضف أصنافًا من صفحة المنتجات لتظهر في عرض الأسعار.',
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _QuoteHeader(
                customerController: _customerController,
                searchController: _searchController,
                itemCount: quote.includedCount,
                total: quote.total,
                invalidCount: invalid.length,
              ),
              if (invalid.isNotEmpty)
                _InvalidBanner(count: invalid.length, first: invalid.first),
              const _QuoteTableHeader(),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: visibleProducts.length,
                  separatorBuilder: (BuildContext _, int __) =>
                      const SizedBox(height: AppSpacing.s8),
                  itemBuilder: (BuildContext context, int index) {
                    final Product product = visibleProducts[index];
                    return _QuoteRow(
                      product: product,
                      line: linesById[product.id],
                      priceController: _priceControllers[product.id],
                      onChanged: () => setState(() {}),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static Money? _moneyOrNull(double? value) =>
      value == null ? null : Money.fromDouble(value);

  static String _moneyText(double value) =>
      Money.fromDouble(value).toString();
}

// ============================================================================
// Header
// ============================================================================

class _QuoteHeader extends StatelessWidget {
  const _QuoteHeader({
    required this.customerController,
    required this.searchController,
    required this.itemCount,
    required this.total,
    required this.invalidCount,
  });

  final TextEditingController customerController;
  final TextEditingController searchController;
  final int itemCount;
  final Money total;
  final int invalidCount;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: AppTextField(
                  controller: customerController,
                  label: 'اسم العميل (اختياري)',
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          AppTextField(
            controller: searchController,
            label: 'بحث بالصنف أو الكود',
          ),
          const SizedBox(height: AppSpacing.s10),
          Row(
            children: <Widget>[
              _Stat(
                label: 'الأصناف',
                value: AppFormatters.integer(itemCount),
              ),
              const SizedBox(width: AppSpacing.s12),
              _Stat(
                label: 'الإجمالي',
                value: AppFormatters.money(total.toDouble()),
                emphasized: true,
              ),
              const Spacer(),
              if (invalidCount == 0)
                Icon(Icons.check_circle_outline,
                    color: scheme.primary, size: 20),
            ],
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            'الأسعار تتحرك بين الحد الأدنى والأقصى المسجّلين لكل صنف.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: (emphasized
                  ? theme.textTheme.titleMedium
                  : theme.textTheme.titleSmall)
              ?.copyWith(
            fontWeight: FontWeight.w800,
            color: emphasized ? scheme.primary : null,
          ),
        ),
      ],
    );
  }
}

/// Column labels for the quote list, so the screen reads as the same three
/// columns as the printed quote: الصنف، الوحدة، السعر.
class _QuoteTableHeader extends StatelessWidget {
  const _QuoteTableHeader();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextStyle? style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w700,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 6, 28, 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text('الصنف', textAlign: TextAlign.start, style: style),
          ),
          const SizedBox(width: AppSpacing.s12),
          SizedBox(
            width: 110,
            child: Text('الوحدة', textAlign: TextAlign.center, style: style),
          ),
          const SizedBox(width: AppSpacing.s12),
          SizedBox(
            width: 130,
            child: Text('السعر', textAlign: TextAlign.center, style: style),
          ),
        ],
      ),
    );
  }
}

class _InvalidBanner extends StatelessWidget {
  const _InvalidBanner({required this.count, required this.first});

  final int count;
  final PriceQuoteLine first;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline, color: scheme.onErrorContainer, size: 20),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Text(
              '$count صنف بسعر خارج الحد المسموح — عدّل السعر قبل الطباعة. '
              'أول صنف: ${first.name}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Row
// ============================================================================

class _QuoteRow extends StatelessWidget {
  const _QuoteRow({
    required this.product,
    required this.line,
    required this.priceController,
    required this.onChanged,
  });

  final Product product;
  final PriceQuoteLine? line;
  final TextEditingController? priceController;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PriceQuoteLine? current = line;
    final String? error = current == null
        ? null
        : _violationText(current.priceViolation);

    final Widget title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          product.name,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (product.hasSku)
          Text(
            product.sku!,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );

    final Widget priceField = _NumberField(
      controller: priceController,
      label: 'السعر',
      errorText: error,
      onChanged: onChanged,
    );

    final Widget unit = Text(
      current?.unitName.isNotEmpty == true ? current!.unitName : '—',
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium,
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: error == null ? scheme.outlineVariant : scheme.error,
          width: error == null ? 0.6 : 1.2,
        ),
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool narrow = constraints.maxWidth < 520;

          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                title,
                if (current?.rangeLabel != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'المسموح: ${current!.rangeLabel!}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.s8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Expanded(child: unit),
                    const SizedBox(width: AppSpacing.s8),
                    SizedBox(width: 120, child: priceField),
                  ],
                ),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    title,
                    if (current?.rangeLabel != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'المسموح: ${current!.rangeLabel!}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s12),
              SizedBox(width: 110, child: unit),
              const SizedBox(width: AppSpacing.s12),
              SizedBox(width: 130, child: priceField),
            ],
          );
        },
      ),
    );
  }

  static String? _violationText(QuotePriceViolation? violation) {
    switch (violation) {
      case null:
        return null;
      case QuotePriceViolation.negative:
        return 'سعر سالب';
      case QuotePriceViolation.belowMinimum:
        return 'أقل من الحد الأدنى';
      case QuotePriceViolation.aboveMaximum:
        return 'أعلى من الحد الأقصى';
    }
  }
}

/// A small numeric field used for the price and the quantity.
class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.controller,
    required this.label,
    required this.onChanged,
    this.errorText,
  });

  final TextEditingController? controller;
  final String label;
  final VoidCallback onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: (String _) => onChanged(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: <TextInputFormatter>[
        const LatinDigitsFormatter(),
      ],
      textAlign: TextAlign.center,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        errorText: errorText,
        errorMaxLines: 2,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      ),
    );
  }
}
