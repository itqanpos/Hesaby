// lib/features/pos/presentation/widgets/pos_cart_line_tile.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/pos_cart_line.dart';
import '../../domain/pos_available_label.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../dialogs/pos_unit_quick_add_sheet.dart';
import '../services/pos_product_add_flow.dart';
import '../state/pos_input_issues.dart';
import '../state/pos_providers.dart';

import 'package:flutter/foundation.dart' show mapEquals;

import '../../../../core/money/number_input_formatter.dart';
import '../../../../core/money/pasted_number.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/app_feedback.dart';

/// الملاحظة اللي بتتحفظ على بند الفاتورة لما الكاشير يأكد سعر صفر.
const String kZeroPriceConfirmedNote = 'سعر صفر — تأكيد الكاشير';

/// ارتفاع خانة الكمية/السعر (30) ونصف قطر حوافها (6) — منقولين من تطبيق
/// المندوب زي ما هم. ثابت محلي هنا مش توكن عام: الشكل ده لسطر السلة في نقطة
/// البيع بس. الـ30 حد أدنى مش ارتفاع مقفول: مع حجم خط المستخدم 1.5 الخانة
/// بتطول بدل ما النص يتقص.
const double _kFieldHeight = 30;
const double _kFieldRadius = 6;

OutlineInputBorder _fieldBorder(Color color, {double width = 1}) =>
    OutlineInputBorder(
      borderRadius: BorderRadius.circular(_kFieldRadius),
      borderSide: BorderSide(color: color, width: width),
    );

/// فل الخانة. في الوضع الفاتح لون المندوب نفسه؛ في الغامق لون سطحي من الثيم.
/// قبل كده كان الفل الفاتح ثابت في الحالتين، والنص في الغامق أبيض — يعني
/// رقم الكمية والسعر كانوا أبيض على أبيض ومش باينين.
Color _fieldFillColor(ThemeData theme) => theme.brightness == Brightness.dark
    ? theme.colorScheme.surfaceContainerHighest
    : AppColors.line;

/// إطار الخانة والفاصل بين السطور — من الثيم في الغامق.
Color _fieldBorderColor(ThemeData theme) => theme.brightness == Brightness.dark
    ? theme.colorScheme.outlineVariant
    : AppColors.cardBorder;

/// إطار الخانة وقت الكتابة.
Color _fieldFocusColor(ThemeData theme) => theme.brightness == Brightness.dark
    ? theme.colorScheme.primary
    : AppColors.navy;

/// A single line in the POS cart — **single row layout**.
class PosCartLineTile extends ConsumerStatefulWidget {
  const PosCartLineTile({
    super.key,
    required this.line,
    required this.onSetQuantity,
    required this.onSetPrice,
    required this.onRemove,
  });

  final PosCartLine line;
  final bool Function(double quantity) onSetQuantity;
  final bool Function(double price) onSetPrice;
  final VoidCallback onRemove;

  @override
  ConsumerState<PosCartLineTile> createState() => _PosCartLineTileState();
}

class _PosCartLineTileState extends ConsumerState<PosCartLineTile> {
  static NumberFormat get _money => NumberFormat.currency(
        locale: 'en_US',
        symbol: AppFormatters.amountPrefix,
        decimalDigits: 2,
      );

  late final TextEditingController _quantityController;
  late final TextEditingController _priceController;
  late final FocusNode _quantityFocus;
  late final FocusNode _priceFocus;

  String? _quantityError;
  String? _priceError;

  /// دايلوج «السعر صفر» مفتوح دلوقتي. الحاجز بيمنع دايلوجين فوق بعض لما
  /// الـcommit يتنادى مرتين لنفس القيمة (زر «تم» + فقدان التركيز).
  bool _zeroPricePromptOpen = false;

  // آخر قيمة وصلت للسلة فعلًا. الضغط على «تم» بيسيب الخانة، وساعتها بيتنادى
  // الـcommit تاني بنفس الرقم — من غير الحاجز ده السلة بتستقبل نفس القيمة
  // مرتين.
  late double _lastCommittedQuantity;
  late double _lastCommittedPrice;

  // Kept as a field because `ref` is not usable from dispose(), and a line that
  // goes away must not leave its issue behind for the pay gate to trip over.
  late final StateController<Map<String, String>> _inputIssues;

  @override
  void initState() {
    super.initState();
    _quantityController = TextEditingController(
      text: _formatQuantity(widget.line.quantity),
    );
    _priceController = TextEditingController(
      text: _formatNumber(widget.line.unitPrice),
    );
    _inputIssues = ref.read(posLineInputIssuesProvider.notifier);
    _quantityController.addListener(_publishIssues);
    _priceController.addListener(_publishIssues);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _publishIssues();
    });
    _lastCommittedQuantity = widget.line.quantity;
    _lastCommittedPrice = widget.line.unitPrice;
    _quantityFocus = FocusNode(debugLabel: 'pos-cart-input-quantity')
      ..addListener(_onQuantityFocusChange);
    _priceFocus = FocusNode(debugLabel: 'pos-cart-input-price')
      ..addListener(_onPriceFocusChange);

    // ⬇️ إذا كان هذا السطر تمت إضافته للتو، اطلب التركيز على حقل الكمية
    //    في أول إطار. هذا يغطي الحالة التي يكون فيها
    //    `focusedCartLineProvider` قد ضُبط **قبل** بناء هذا الـ tile.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(focusedCartLineProvider) == widget.line.key) {
        _focusQuantitySelectAll();
        ref.read(focusedCartLineProvider.notifier).state = null;
      }
    });
  }

  /// Publishes this line's unreadable fields so the pay button can refuse to
  /// start while the screen shows a value the cart never accepted.
  void _publishIssues() {
    final String? priceIssue = readPastedNumber(
      _priceController.text,
      allowNegative: true,
    ).message;
    final String? quantityIssue =
        readPastedNumber(_quantityController.text).message;
    final String? issue = priceIssue ?? quantityIssue;

    final Map<String, String> current = _inputIssues.state;
    final Map<String, String> next = Map<String, String>.of(current);
    if (issue == null) {
      next.remove(widget.line.key);
    } else {
      next[widget.line.key] = issue;
    }
    if (mapEquals(current, next)) return;
    _inputIssues.state = next;
  }

  @override
  void dispose() {
    _quantityController.removeListener(_publishIssues);
    _priceController.removeListener(_publishIssues);
    _quantityFocus.removeListener(_onQuantityFocusChange);
    _priceFocus.removeListener(_onPriceFocusChange);
    final Map<String, String> current = _inputIssues.state;
    if (current.containsKey(widget.line.key)) {
      _inputIssues.state = Map<String, String>.of(current)
        ..remove(widget.line.key);
    }
    _quantityFocus.dispose();
    _priceFocus.dispose();
    _quantityController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PosCartLineTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.line.quantity != widget.line.quantity &&
        !_quantityFocus.hasFocus) {
      _quantityController.text = _formatQuantity(widget.line.quantity);
    }
    if (oldWidget.line.unitPrice != widget.line.unitPrice &&
        !_priceFocus.hasFocus) {
      _priceController.text = _formatNumber(widget.line.unitPrice);
    }
  }

  /// Requests focus on the quantity field, selects the whole text so typing
  /// immediately replaces it, and **forces the soft keyboard to appear**.
  ///
  /// `FocusNode.requestFocus()` alone is not enough on Android/iOS when it
  /// is invoked programmatically (from a post-frame callback or a provider
  /// listener): the field gets focus and the text is selected, but the
  /// keyboard does not pop up. Explicitly invoking `TextInput.show` on the
  /// platform channel fixes this.
  void _focusQuantitySelectAll() {
    _quantityFocus.requestFocus();
    _quantityController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _quantityController.text.length,
    );

    // Defer the keyboard show to the next frame so the focus request has
    // been processed by the framework first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_quantityFocus.hasFocus) return;
      SystemChannels.textInput.invokeMethod<void>('TextInput.show').ignore();
    });
  }

  void _onQuantityFocusChange() {
    if (mounted) setState(() {});
    if (!_quantityFocus.hasFocus) _commitQuantity();
  }

  void _onPriceFocusChange() {
    if (mounted) setState(() {});
    if (!_priceFocus.hasFocus) _commitPrice();
  }

  /// تغيير وحدة السطر من السطر نفسه: اسم الوحدة بقى زرار بيفتح نفس شيت
  /// الوحدات اللي كان بيفتح وقت الإضافة — بس بيغيّر وحدة السطر بدل ما يضيف.
  ///
  /// ده اللي خلّى الإضافة ضغطة واحدة: الضغط على نتيجة البحث بيضيف بالوحدة
  /// الأساسية، واللي عايز كرتونة بيدوس على اسم الوحدة.
  Future<void> _changeUnit() async {
    final Product? product = ref
        .read(productsProvider)
        .valueOrNull
        ?.cast<Product?>()
        .firstWhere((Product? p) => p?.id == widget.line.productId,
            orElse: () => null);
    if (product == null) return;

    final PosUnitChoice? choice = await showPosLineUnitPicker(
      context: context,
      product: product,
    );
    if (choice == null || !mounted) return;

    final double baseCost = widget.line.conversionFactor > 0
        ? (widget.line.unitCost ?? 0) / widget.line.conversionFactor
        : (widget.line.unitCost ?? 0);

    final bool changed = ref.read(posCartProvider.notifier).changeLineUnit(
          lineKey: widget.line.key,
          unitId: choice.unitId,
          unitName: choice.unitName,
          conversionFactor: choice.conversionFactor,
          unitPrice: choice.unitPrice,
          minSellingPrice: choice.minSellingPrice,
          maxSellingPrice: choice.maxSellingPrice,
          unitCost: widget.line.unitCost == null
              ? null
              : baseCost * choice.conversionFactor,
          cataloguePrice: product.sellingPrice * choice.conversionFactor,
          availableStock: widget.line.availableStock,
        );
    if (!changed && mounted) {
      showAppError(context, L10n.current.couldNotChangeTheUnit);
    }
  }

  void _commitQuantity() {
    final String raw = _quantityController.text.trim();
    if (raw.isEmpty) {
      _resetQuantity();
      return;
    }

    // نص مش مقروء كرقم واحد واضح بيترفض هنا، والسبب بيتقال. الخانة بتفضل زي
    // ما المستخدم كتبها عشان يصلّحها، والسطر بيفضل على قيمته هو — يعني مفيش
    // رقم قديم بيترجع في صمت ولا صفر بيتحسب مكان النص الغامض.
    final PastedNumber read = readPastedNumber(raw);
    if (read.isAmbiguous) {
      _refuseQuantity(read.message!);
      return;
    }
    final double? parsed = double.tryParse(read.normalized);
    if (parsed == null) {
      _refuseQuantity(L10n.current.invalidNumber);
      return;
    }
    if (parsed <= 0) {
      _refuseQuantity(L10n.current.theQuantityHasToBeMoreThanZero);
      return;
    }

    if (parsed == _lastCommittedQuantity) {
      if (mounted) {
        setState(() {
          _quantityError = null;
          _quantityController.text = _formatQuantity(parsed);
        });
      }
      return;
    }

    final bool accepted = widget.onSetQuantity(parsed);
    if (!accepted) {
      final double? available = widget.line.availableStock;
      // المتاح بالوحدة الأساسية، والسطر ممكن يكون بالكرتونة — الرقم الخام
      // لوحده بيقرأ غلط، فبنقول المتاح بالوحدة اللي قدام الكاشير كمان.
      final String? availableText = available == null
          ? null
          : availableLabel(
              available: available,
              conversionFactor: widget.line.conversionFactor,
              unitName: widget.line.unitName,
            );
      if (mounted) {
        setState(() {
          _quantityError = availableText != null
              ? L10n.current.available(availableText)
              : L10n.current.quantityRejected;
        });

        showAppMessage(
          context,
          availableText != null
              ? L10n.current.onlyIsAvailable(availableText)
              : L10n.current.thatQuantityIsNotAvailable,
          kind: AppMessageKind.error,
        );
      }
      _quantityController.text = _formatQuantity(widget.line.quantity);
      return;
    }

    _lastCommittedQuantity = parsed;
    if (mounted) {
      setState(() {
        _quantityError = null;
        _quantityController.text = _formatQuantity(parsed);
      });
    }
  }

  void _commitPrice() {
    final String raw = _priceController.text.trim();
    if (raw.isEmpty) {
      _resetPrice();
      return;
    }

    // Same rule as the quantity field: an ambiguous paste is refused with the
    // reason it was refused, the text stays on screen to be corrected, and the
    // line keeps the value it already had.
    final PastedNumber read = readPastedNumber(raw, allowNegative: true);
    if (read.isAmbiguous) {
      _refusePrice(read.message!);
      return;
    }
    final double? parsed = double.tryParse(read.normalized);
    if (parsed == null) {
      _refusePrice(L10n.current.enterAValidPrice);
      return;
    }
    if (parsed < 0) {
      _refusePrice(L10n.current.thePriceCannotBeNegative);
      return;
    }

    if (parsed == _lastCommittedPrice) {
      if (mounted) {
        setState(() {
          _priceError = null;
          _priceController.text = _formatNumber(parsed);
        });
      }
      return;
    }

    // سعر صفر مش ممنوع، بس مش بيدخل بالسكوت: الكاشير بيأكد مرة واحدة على
    // السطر، والتأكيد بيتسجل على بند الفاتورة.
    if (parsed == 0 && widget.line.unitPrice != 0) {
      // ممكن الدالة تتنادى مرتين لنفس الصفر: مرة من زر «تم» ومرة من فقدان
      // التركيز بعدها. من غير الحاجز ده بيطلع دايلوجين فوق بعض.
      if (_zeroPricePromptOpen) return;
      _zeroPricePromptOpen = true;
      _confirmZeroPrice(parsed);
      return;
    }

    // سعر بقى موجب تاني: علامة «تأكيد الصفر» مبقاش لها معنى.
    if (parsed > 0 && widget.line.notes == kZeroPriceConfirmedNote) {
      ref.read(posCartProvider.notifier).setLineNote(
            productId: widget.line.productId,
            unitId: widget.line.unitId,
            note: null,
          );
    }

    final bool accepted = widget.onSetPrice(parsed);
    if (!accepted) {
      // الرسالة بتقول الحد نفسه بدل «خارج النطاق».
      final String rangeMessage = widget.line.priceRangeMessage;
      if (mounted) {
        setState(
          () => _priceError =
              rangeMessage.isEmpty ? L10n.current.outOfRange : rangeMessage,
        );
      }
      _priceController.text = _formatNumber(widget.line.unitPrice);
      return;
    }

    _lastCommittedPrice = parsed;
    if (mounted) {
      setState(() {
        _priceError = null;
        _priceController.text = _formatNumber(parsed);
      });
    }
  }

  /// Shows why a value was refused, and leaves the text where it is.
  void _refuseQuantity(String message) {
    if (!mounted) return;
    setState(() => _quantityError = message);
    _publishIssues();
    showAppMessage(context, message, kind: AppMessageKind.error);
  }

  /// Shows why a value was refused, and leaves the text where it is.
  void _refusePrice(String message) {
    if (!mounted) return;
    setState(() => _priceError = message);
    _publishIssues();
    showAppMessage(context, message, kind: AppMessageKind.error);
  }

  void _resetQuantity() {
    _quantityController.text = _formatQuantity(widget.line.quantity);
    if (_quantityError != null && mounted) {
      setState(() => _quantityError = null);
    }
  }

  /// «السعر صفر، متأكد؟» — بيوقف الحفظ لحد ما الكاشير يقرر.
  Future<void> _confirmZeroPrice(double parsed) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('السعر صفر، متأكد؟'),
        content: Text(
          'السطر «${widget.line.productName}» هيتسجل بسعر صفر. '
          'لو ده مقصود (هدية أو عيّنة) كمّل، ولو مش مقصود اكتب السعر الصح.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('أرجع أكتب السعر'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('متأكد، سعر صفر'),
          ),
        ],
      ),
    );
    _zeroPricePromptOpen = false;
    if (!mounted) return;
    if (ok != true) {
      // رجّع الرقم اللي كان، والسطر يفضل بلا تغيير.
      _priceController.text = _formatNumber(widget.line.unitPrice);
      setState(() => _priceError = null);
      return;
    }
    widget.onSetPrice(parsed);
    // التسجيل: الملاحظة بتتحفظ مع بند الفاتورة (`sale_items.notes`)، فالسجل
    // بيقول إن الصفر كان تأكيد مقصود.
    ref.read(posCartProvider.notifier).setLineNote(
          productId: widget.line.productId,
          unitId: widget.line.unitId,
          note: kZeroPriceConfirmedNote,
        );
    _lastCommittedPrice = parsed;
    setState(() {
      _priceError = null;
      _priceController.text = _formatNumber(parsed);
    });
  }

  void _resetPrice() {
    _priceController.text = _formatNumber(widget.line.unitPrice);
    if (_priceError != null && mounted) {
      setState(() => _priceError = null);
    }
  }

  static String _formatQuantity(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    // اختصارات الديسكتوب: F4 بيودّي على كمية أول سطر، وF6 على سعره.
    ref.listen<String?>(posQuantityFocusProvider, (
      String? previous,
      String? next,
    ) {
      if (next != null && next == widget.line.key) {
        _focusQuantitySelectAll();
        ref.read(posQuantityFocusProvider.notifier).state = null;
      }
    });
    ref.listen<String?>(posPriceFocusProvider, (
      String? previous,
      String? next,
    ) {
      if (next != null && next == widget.line.key) {
        _priceFocus.requestFocus();
        _priceController.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _priceController.text.length,
        );
        ref.read(posPriceFocusProvider.notifier).state = null;
      }
    });

    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PosCartLine line = widget.line;

    // ⬇️ حالة السطر الموجود مسبقًا: عندما يتغيّر provider التركيز
    //    (مثلاً عند زيادة كمية سطر موجود بعد تأكيد المستخدم).
    ref.listen<String?>(focusedCartLineProvider, (previous, next) {
      if (next == line.key) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _focusQuantitySelectAll();
            ref.read(focusedCartLineProvider.notifier).state = null;
          }
        });
      }
    });

    final bool showPriceRangeOverlay =
        line.hasPriceRange && (_priceFocus.hasFocus || _priceError != null);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s8,
        vertical: AppSpacing.s4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (showPriceRangeOverlay)
            Padding(
              padding: const EdgeInsets.only(
                bottom: AppSpacing.s4,
                right: AppSpacing.s8,
                left: AppSpacing.s8,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  Icon(
                    _priceError != null
                        ? Icons.error_outline
                        : Icons.info_outline,
                    size: 12,
                    color: _priceError != null
                        ? scheme.error
                        : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.s4),
                  Text(
                    // الأرضية المعروضة هي الفعلية: أعلى قيمة من حد الصنف
                    // الأدنى والتكلفة (قرار 19 ديسمبر).
                    L10n.current.allowedRange2(
                      '${line.priceFloor <= 0 ? '—' : _money.format(line.priceFloor)} – '
                      '${line.maxSellingPrice == null ? '—' : _money.format(line.maxSellingPrice!)}',
                    ),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: _priceError != null
                          ? scheme.error
                          : scheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

          // رسالة الحد بعرض السطر: «أقل سعر 28 وأعلى سعر 36».
          if (_priceError != null)
            Padding(
              padding: const EdgeInsets.only(
                bottom: AppSpacing.s4,
                right: AppSpacing.s8,
                left: AppSpacing.s8,
              ),
              child: Text(
                _priceError!,
                textAlign: TextAlign.end,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: _fieldBorderColor(theme), width: 0.5),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  flex: 4,
                  // زي المندوب: اسم الصنف سطر واحد + «...»، واسم الوحدة سطر
                  // صغير تحته. الوحدة في عمود لوحدها كانت بتاكل من عرض الاسم
                  // بعد ما الخانتين كبروا لـ46/64.
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        line.productName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: AppFontSize.f12,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      // اسم الوحدة زرار على الديسكتوب بس: بيفتح شيت الوحدات
                      // ويغيّر وحدة السطر. على الموبايل نص عادي زي الأول،
                      // والوحدة بتتختار وقت الإضافة من شيت الوحدات.
                      if (posIsCompactLayout(context))
                        Text(
                          line.unitName,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: AppFontSize.f10,
                            height: 1.1,
                            color: scheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      else
                        InkWell(
                        onTap: _changeUnit,
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(end: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  line.unitName,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: AppFontSize.f10,
                                    height: 1.1,
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w700,
                                    decoration: TextDecoration.underline,
                                    decorationStyle: TextDecorationStyle.dotted,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Icon(Icons.expand_more,
                                  size: 12, color: scheme.primary),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s6),
                SizedBox(
                  width: 46,
                  child: _CompactField(
                    controller: _quantityController,
                    focusNode: _quantityFocus,
                    // ديسكتوب: مفيش كيبورد نظام خالص — الكتابة من لوحة الأرقام
                    // الجانبية أو كيبورد الجهاز، من غير TextInputConnection.
                    keypadOnly: !posIsCompactLayout(context),
                    errorText: _quantityError,
                    fontSize: AppFontSize.f13,
                    fontWeight: FontWeight.w800,
                    onSubmitted: _commitQuantity,
                  ),
                ),
                const SizedBox(width: AppSpacing.s4),
                SizedBox(
                  width: 64,
                  child: _CompactField(
                    controller: _priceController,
                    focusNode: _priceFocus,
                    hasError: _priceError != null,
                    // A typed minus has to reach the parser: filtering it out
                    // turned -5 into a silent 5.00.
                    allowNegative: true,
                    // صنف ملوش حدود سعر مسجّلة: السعر مقفول في نقطة البيع —
                    // بيتعدّل من شاشة الصنف بس (قرار محمد 19 ديسمبر، وأكّده
                    // تاني 21 ديسمبر بعد ما طارق لقى إن الخانة مش بتتحفظ).
                    // مقفول لو الصنف ملوش حدود سعر. على الديسكتوب الخانة
                    // بتتعدّل من اللوحة/كيبورد الجهاز من غير كيبورد نظام.
                    readOnly: !line.hasPriceRange,
                    keypadOnly: !posIsCompactLayout(context),
                    fontSize: AppFontSize.f12_5,
                    fontWeight: FontWeight.w700,
                    onSubmitted: _commitPrice,
                  ),
                ),
                const SizedBox(width: AppSpacing.s6),
                SizedBox(
                  // 88 = عرض «99,999.00 ج.م» بخط Cairo 14/800 مقيس بـTextPainter
                  // (85.7) + هامش. 62 كانت أقل من «330.00 ج.م» نفسها (66.6) فكان
                  // بيقطعها بـ«...». الـFittedBox شبكة أمان لأي رقم أكبر.
                  width: 88,
                  // العمود عرضه ثابت عشان الأرقام تفضل متحاذية، والـFittedBox
                  // بيصغّر النص بدل ما يقطعه بـ«...» لما المبلغ يطول.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      _money.format(line.lineTotal),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                      textAlign: TextAlign.end,
                      maxLines: 1,
                    ),
                  ),
                ),
                _IconTap(
                  tooltip: L10n.current.removeFromCart,
                  icon: Icons.close,
                  onTap: widget.onRemove,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactField extends StatefulWidget {
  const _CompactField({
    required this.controller,
    required this.focusNode,
    required this.onSubmitted,
    this.errorText,
    this.hasError = false,
    this.allowNegative = false,
    this.readOnly = false,
    this.keypadOnly = false,
    this.fontSize = AppFontSize.f13,
    this.fontWeight = FontWeight.w800,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmitted;
  final String? errorText;

  /// خط أحمر تحت الخانة من غير رسالة صغيرة جواها (الرسالة بتتعرض بعرض
  /// السطر تحت، مش في عمود 52 بكسل).
  final bool hasError;
  final bool allowNegative;
  final bool readOnly;

  /// ديسكتوب: الخانة بتتعدّل بلوحة الأرقام الجانبية وبكيبورد الجهاز، من غير
  /// ما تفتح `TextInputConnection` — يعني مفيش كيبورد نظام يطلع على الشاشة.
  final bool keypadOnly;

  /// مقاس ووزن الرقم جوه الخانة — الكمية 13/800 والسعر 12.5/700 زي المندوب.
  final double fontSize;
  final FontWeight fontWeight;

  @override
  State<_CompactField> createState() => _CompactFieldState();
}

class _CompactFieldState extends State<_CompactField> {
  NumberPasteIssue _pasteIssue = NumberPasteIssue.none;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_readPaste);
    _readPaste();
    if (widget.keypadOnly) widget.focusNode.onKeyEvent = _onPhysicalKey;
  }

  @override
  void dispose() {
    if (widget.keypadOnly) widget.focusNode.onKeyEvent = null;
    widget.controller.removeListener(_readPaste);
    super.dispose();
  }

  /// مفاتيح كيبورد الجهاز على الديسكتوب.
  ///
  /// الخانة `readOnly` فمفيش TextInputConnection، يعني الحروف مش بتروح
  /// لفلتر الإدخال. هنا بناخد الأرقام والنقطة والـbackspace بأنفسنا ونكتب
  /// في الـcontroller، وبنرجّع handled عشان ما حدش ياخدها بعدنا.
  KeyEventResult _onPhysicalKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final String ch = event.character ?? '';
    if (ch.length == 1 && RegExp(r'[0-9.]').hasMatch(ch)) {
      _insertText(ch);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _deleteBackward();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      widget.onSubmitted();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _insertText(String chunk) {
    final TextEditingValue value = widget.controller.value;
    final int start = value.selection.start < 0 ? value.text.length : value.selection.start;
    final int end = value.selection.end < 0 ? value.text.length : value.selection.end;
    widget.controller.value = TextEditingValue(
      text: value.text.substring(0, start) + chunk + value.text.substring(end),
      selection: TextSelection.collapsed(offset: start + chunk.length),
    );
  }

  void _deleteBackward() {
    final TextEditingValue value = widget.controller.value;
    final int start = value.selection.start < 0 ? value.text.length : value.selection.start;
    final int end = value.selection.end < 0 ? value.text.length : value.selection.end;
    if (start == end && start == 0) return;
    final String text = start == end
        ? value.text.substring(0, start - 1) + value.text.substring(end)
        : value.text.substring(0, start) + value.text.substring(end);
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start == end ? start - 1 : start),
    );
  }

  /// ما في الخانة اتقرا بنفس القاعدة اللي الفلتر بيلبّغ بيها، فالرسالة
  /// واللي مكتوب مش ممكن يختلفوا.
  void _readPaste() {
    final NumberPasteIssue issue = readPastedNumber(
      widget.controller.text,
      allowNegative: widget.allowNegative,
    ).issue;
    if (issue == _pasteIssue) return;
    if (!mounted) {
      _pasteIssue = issue;
      return;
    }
    setState(() => _pasteIssue = issue);
  }

  /// خانة مقفولة: عرض ثابت مش حقل إدخال — مفيش فوكس، مفيش مؤشر كتابة، مفيش
  /// كيبورد. `AbsorbPointer` جوه `TextField` مامنعش الفوكس، فالحل إننا
  /// مانستخدمش `TextField` خالص. نفس مقاسات ولون الخانة القابلة للتعديل.
  Widget _lockedField(ThemeData theme, bool hasError) {
    final Color borderColor =
        hasError ? theme.colorScheme.error : _fieldBorderColor(theme);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        // اللمس على خانة مقفولة ماياخدش فوكس، وبيشيل الفوكس من الخانة
        // التانية كمان عشان الأرقام ما تتسرّبش لخانة الكمية.
        FocusManager.instance.primaryFocus?.unfocus();
        final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
          context,
        );
        if (messenger != null) {
          showAppMessageWith(
            messenger,
            theme.colorScheme,
            L10n.current.priceLockedEditFromProduct,
            kind: AppMessageKind.warning,
          );
        }
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: _kFieldHeight),
        // نفس محاذاة النص جوه الـTextField: من فوق مع حشو 6، مش في نص
        // الصندوق — غير كده الرقم بينزل 2px والجولدن بيتغيّر.
        alignment: Alignment.topCenter,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s2,
          vertical: AppSpacing.s6,
        ),
        decoration: BoxDecoration(
          color: _fieldFillColor(theme),
          borderRadius: BorderRadius.circular(_kFieldRadius),
          border: Border.all(color: borderColor),
        ),
        // الرقم بيتقرا من الكونترولر نفسه: لو حد غيّر السعر من بره الويدجت
        // من غير rebuild، الخانة ما تفضلش على رقم قديم.
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: widget.controller,
          builder: (BuildContext context, TextEditingValue value, Widget? _) {
            return Text(
              value.text,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: widget.fontSize,
                fontWeight: widget.fontWeight,
                height: 1.15,
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String? message = readPastedNumber(
          widget.controller.text,
          allowNegative: widget.allowNegative,
        ).message ??
        widget.errorText;
    final bool hasError = message != null || widget.hasError;

    // خانة مقفولة (صنف ملوش حدود سعر مسجّلة): اللمس عليها ماياخدش فوكس
    // ولا يوصّل كتابة، وبيشيل الفوكس من أي خانة تانية. قبل كده الكاشير كان
    // يدوس على السعر المقفول ويكتب، فالأرقام تروح لخانة الكمية — يعني يقصد
    // يعدّل السعر فيزوّد الكمية.
    final Widget field = widget.readOnly
        ? _lockedField(theme, hasError)
        : TextField(
            controller: widget.controller,
            focusNode: widget.focusNode,
            // صنف ملوش حدود سعر: الرقم بيتعرض ومش بيتعدّل من هنا.
            // keypadOnly: readOnly بيمنع TextInputConnection (فمفيش كيبورد
            // نظام) ويسيب التركيز والمؤشر والتحديد شغالين، والمفاتيح بتيجي من
            // focus node.
            readOnly: widget.readOnly || widget.keypadOnly,
            canRequestFocus: !widget.readOnly,
            showCursor: !widget.readOnly,
            enableInteractiveSelection: !widget.readOnly,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              // بيحوّل الأرقام العربية، وبيبلّغ عن الفاصل الغامض بدل ما يشيله.
              PasteSafeNumberInputFormatter(
                allowNegative: widget.allowNegative,
              ),
            ],
            textInputAction: TextInputAction.done,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: widget.fontSize,
              fontWeight: widget.fontWeight,
              // ارتفاع السطر مقفول: بوكس الخانة 30px، وخط الثيم الافتراضي كان
              // بيطلّعها 31 فيقطع 1px.
              height: 1.15,
            ),
            onSubmitted: (_) => widget.onSubmitted(),
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
            // صندوق صغير زي المندوب: فل + حواف مدوّرة + إطار رفيع.
            // قبل كده كان مربّع من ثيم الحقول العام (46px) وده كان بياكل من
            // ارتفاع السطر؛ الارتفاع هنا 30 حد أدنى من بره. الألوان من الثيم
            // عشان الوضع الغامق.
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: _fieldFillColor(theme),
              constraints: const BoxConstraints(minHeight: _kFieldHeight),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s2,
                vertical: AppSpacing.s6,
              ),
              border: _fieldBorder(
                hasError ? theme.colorScheme.error : _fieldBorderColor(theme),
              ),
              enabledBorder: _fieldBorder(
                hasError ? theme.colorScheme.error : _fieldBorderColor(theme),
              ),
              focusedBorder: _fieldBorder(
                hasError ? theme.colorScheme.error : _fieldFocusColor(theme),
                width: 1.4,
              ),
            ),
          );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        field,
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s2),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.error,
                fontSize: AppFontSize.f9,
              ),
            ),
          ),
      ],
    );
  }
}

class _IconTap extends StatelessWidget {
  const _IconTap({required this.icon, required this.onTap, this.tooltip});

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Widget button = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s4),
        child: Icon(icon, size: 18, color: scheme.onSurfaceVariant),
      ),
    );

    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}
