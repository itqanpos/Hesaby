// lib/features/purchases/presentation/widgets/purchase_cart_line_tile.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/purchase_cart_line.dart';
import '../state/purchase_providers.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/money/latin_digits_formatter.dart';

/// Column widths shared by the cart rows and their header, so the numbers
/// stay in one column down the list.
abstract final class CartRowMetrics {
  static const double quantity = 60;
  static const double cost = 84;
  static const double total = 76;
  static const double remove = 30;
  static const double gap = 6;
  static const double horizontalPadding = 12;

  /// `3,720.00` — plain figure, the currency stays in the totals panel.
  static final NumberFormat amount = NumberFormat('#,##0.00', 'en_US');
}

/// A single line in the purchase cart — single-row layout.
///
/// Quantity and unit cost are edited **by typing** in each field. Every valid
/// keystroke commits straight to the cart, and submit / focus-loss still
/// normalise the text. When the corresponding line is added via
/// [PurchaseResultsList], [focusedCartLineProvider] is set to its key, and the
/// tile auto-focuses its quantity field — matching the POS mobile experience.
class PurchaseCartLineTile extends ConsumerStatefulWidget {
  const PurchaseCartLineTile({
    super.key,
    required this.line,
    required this.onSetQuantity,
    required this.onSetCost,
    required this.onRemove,
  });

  final PurchaseCartLine line;
  final bool Function(double quantity) onSetQuantity;
  final bool Function(double cost) onSetCost;
  final VoidCallback onRemove;

  @override
  ConsumerState<PurchaseCartLineTile> createState() =>
      _PurchaseCartLineTileState();
}

class _PurchaseCartLineTileState extends ConsumerState<PurchaseCartLineTile> {
  late final TextEditingController _quantityController;
  late final TextEditingController _costController;
  late final FocusNode _quantityFocus;
  late final FocusNode _costFocus;

  String? _quantityError;
  String? _costError;

  /// Which cell is currently open for typing. Both start as plain numbers;
  /// tapping one turns it into an inline field without a box around it.
  bool _editingQuantity = false;
  bool _editingCost = false;

  @override
  void initState() {
    super.initState();
    _quantityController = TextEditingController(
      text: _formatNumber(widget.line.quantity),
    );
    _costController = TextEditingController(
      text: CartRowMetrics.amount.format(widget.line.unitCost),
    );
    _quantityFocus = FocusNode()..addListener(_onQuantityFocusChange);
    _costFocus = FocusNode()..addListener(_onCostFocusChange);

    // إذا تمت إضافة هذا السطر للتو، اطلب التركيز في أول إطار.
    //
    // الخانة بتبقى `TextField` بس لما `_editingQuantity` تبقى true، وطلب
    // التركيز على `FocusNode` مش مربوط بأي widget مابيعملش حاجة. قبل كده
    // كان الطلب بيتبعت والسطر لسه بيعرض رقمًا، فالطلب يضيع والتركيز يفضل
    // في خانة البحث — فتكتب الكمية فتتحول كلمة بحث. عشان كده بنفتح الخانة
    // الأول (والـ`autofocus` جواها هو اللي بيمسك التركيز)، وبعد الإطار
    // بنحدد النص كله ونظهر الكيبورد.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(focusedCartLineProvider) == widget.line.key) {
        ref.read(focusedCartLineProvider.notifier).state = null;
        setState(() => _editingQuantity = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          // الخانة بقت TextField في الشجرة، فالتركيز بيتطلب دلوقتي. الـ
          // `autofocus` لوحدها مش كفاية: Flutter بيتخطاها لما يكون في
          // عنصر تاني ماسك التركيز (خانة البحث).
          _focusQuantitySelectAll();
        });
      }
    });
  }

  @override
  void dispose() {
    _quantityFocus.removeListener(_onQuantityFocusChange);
    _costFocus.removeListener(_onCostFocusChange);
    _quantityFocus.dispose();
    _costFocus.dispose();
    _quantityController.dispose();
    _costController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PurchaseCartLineTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.line.quantity != widget.line.quantity &&
        !_quantityFocus.hasFocus) {
      _quantityController.text = _formatNumber(widget.line.quantity);
    }
    if (oldWidget.line.unitCost != widget.line.unitCost &&
        !_costFocus.hasFocus) {
      _costController.text = _formatNumber(widget.line.unitCost);
    }
  }

  // ---------------------------------------------------------------------------
  // Focus — rule 29: explicit TextInput.show
  // ---------------------------------------------------------------------------

  void _focusQuantitySelectAll() {
    _quantityFocus.requestFocus();
    _quantityController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _quantityController.text.length,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_quantityFocus.hasFocus) return;
      SystemChannels.textInput.invokeMethod<void>('TextInput.show').ignore();
    });
  }

  // ---------------------------------------------------------------------------
  // Commit helpers
  // ---------------------------------------------------------------------------

  void _onQuantityFocusChange() {
    if (!mounted) return;
    if (_quantityFocus.hasFocus) {
      setState(() => _editingQuantity = true);
    } else {
      _commitQuantity();
      setState(() => _editingQuantity = false);
    }
  }

  void _onCostFocusChange() {
    if (!mounted) return;
    if (_costFocus.hasFocus) {
      setState(() => _editingCost = true);
    } else {
      _commitCost();
      setState(() => _editingCost = false);
    }
  }

  void _startEditingQuantity() {
    setState(() => _editingQuantity = true);
    _focusQuantitySelectAll();
  }

  void _startEditingCost() {
    setState(() => _editingCost = true);
    _costFocus.requestFocus();
    _costController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _costController.text.length,
    );
  }

  // ---------------------------------------------------------------------------
  // Live commit
  // ---------------------------------------------------------------------------
  //
  // The cart is the source of truth when the invoice is saved, and the field
  // used to reach it only through `onSubmitted` (Enter) or a focus loss. A tap
  // on "حفظ وتأكيد" right after typing fired neither in time, so the invoice
  // was saved with the previous cost (typed 25, saved 20). Committing every
  // valid keystroke keeps the cart in step with what the field shows, whatever
  // the user taps next.

  void _onQuantityChanged(String raw) {
    final double? parsed = double.tryParse(raw.trim());
    if (parsed == null || parsed <= 0) return;
    if (widget.onSetQuantity(parsed)) {
      if (_quantityError != null && mounted) {
        setState(() => _quantityError = null);
      }
    }
  }

  void _onCostChanged(String raw) {
    final double? parsed = double.tryParse(raw.trim());
    if (parsed == null || parsed < 0) return;
    if (widget.onSetCost(parsed)) {
      if (_costError != null && mounted) {
        setState(() => _costError = null);
      }
    }
  }

  void _commitQuantity() {
    final String raw = _quantityController.text.trim();
    if (raw.isEmpty) {
      _resetQuantity();
      return;
    }
    final double? parsed = double.tryParse(raw);
    if (parsed == null || parsed <= 0) {
      _resetQuantity();
      if (mounted) setState(() => _quantityError = 'رقم غير صحيح');
      return;
    }

    final bool accepted = widget.onSetQuantity(parsed);
    if (!accepted) {
      if (mounted) setState(() => _quantityError = 'كمية مرفوضة');
      _quantityController.text = _formatNumber(widget.line.quantity);
      return;
    }

    if (mounted) {
      setState(() {
        _quantityError = null;
        _quantityController.text = _formatNumber(parsed);
      });
    }
  }

  void _commitCost() {
    final String raw = _costController.text.trim();
    if (raw.isEmpty) {
      _resetCost();
      return;
    }
    final double? parsed = double.tryParse(raw);
    if (parsed == null || parsed < 0) {
      _resetCost();
      if (mounted) setState(() => _costError = 'رقم غير صحيح');
      return;
    }

    final bool accepted = widget.onSetCost(parsed);
    if (!accepted) {
      if (mounted) setState(() => _costError = 'قيمة مرفوضة');
      _costController.text = _formatNumber(widget.line.unitCost);
      return;
    }

    if (mounted) {
      setState(() {
        _costError = null;
        _costController.text = _formatNumber(parsed);
      });
    }
  }

  void _resetQuantity() {
    _quantityController.text = _formatNumber(widget.line.quantity);
    if (_quantityError != null && mounted) {
      setState(() => _quantityError = null);
    }
  }

  void _resetCost() {
    _costController.text = _formatNumber(widget.line.unitCost);
    if (_costError != null && mounted) {
      setState(() => _costError = null);
    }
  }

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PurchaseCartLine line = widget.line;

    // يلتقط تغييرات provider بعد أن يكون الـ tile موجودًا بالفعل
    // (مثال: زيادة سطر موجود عبر البحث).
    ref.listen<String?>(focusedCartLineProvider, (previous, next) {
      if (next == line.key) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _startEditingQuantity();
            ref.read(focusedCartLineProvider.notifier).state = null;
          }
        });
      }
    });

    return Padding(
      // كثافة الديسكتوب: السطور أقرب لبعضها زي جدول المشتريات.
      padding: const EdgeInsets.symmetric(
        horizontal: CartRowMetrics.horizontalPadding,
        vertical: AppSpacing.s4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  line.productName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  line.unitName,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: CartRowMetrics.gap),
          SizedBox(
            width: CartRowMetrics.quantity,
            child: _CartNumberCell(
              key: const ValueKey<String>('cart-line-quantity'),
              controller: _quantityController,
              focusNode: _quantityFocus,
              editing: _editingQuantity,
              hasError: _quantityError != null,
              onTap: _startEditingQuantity,
              onChanged: _onQuantityChanged,
              onSubmitted: _commitQuantity,
            ),
          ),
          const SizedBox(width: CartRowMetrics.gap),
          SizedBox(
            width: CartRowMetrics.cost,
            child: _CartNumberCell(
              key: const ValueKey<String>('cart-line-cost'),
              controller: _costController,
              focusNode: _costFocus,
              editing: _editingCost,
              hasError: _costError != null,
              onTap: _startEditingCost,
              onChanged: _onCostChanged,
              onSubmitted: _commitCost,
            ),
          ),
          const SizedBox(width: CartRowMetrics.gap),
          SizedBox(
            width: CartRowMetrics.total,
            child: Text(
              CartRowMetrics.amount.format(line.lineTotal),
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            width: CartRowMetrics.remove,
            child: _IconTap(
              tooltip: 'حذف من السلة',
              icon: Icons.delete_outline,
              onTap: widget.onRemove,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Cart number cell — a plain figure until it is tapped
// ============================================================================

/// Quantity / unit cost inside a cart row.
///
/// The value reads as a number with a dotted underline (the affordance that
/// says "tap to edit"); tapping swaps it for a borderless inline field with
/// the same alignment, so the row does not jump while typing.
class _CartNumberCell extends StatelessWidget {
  const _CartNumberCell({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.editing,
    required this.hasError,
    required this.onTap,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool editing;
  final bool hasError;
  final VoidCallback onTap;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color color = hasError ? scheme.error : scheme.primary;
    final TextStyle style = theme.textTheme.titleSmall!.copyWith(
      color: color,
      fontWeight: FontWeight.w800,
    );

    if (editing) {
      return Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: color, width: 1.5)),
        ),
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          autofocus: true,
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: <TextInputFormatter>[
            const LatinDigitsFormatter(),
          ],
          textInputAction: TextInputAction.done,
          style: style,
          onChanged: onChanged,
          onSubmitted: (_) => onSubmitted(),
          onTapOutside: (_) => FocusScope.of(context).unfocus(),
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.zero,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
        child: Text(
          controller.text,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style.copyWith(
            decoration: TextDecoration.underline,
            decorationStyle: TextDecorationStyle.dotted,
            decorationColor: color.withValues(alpha: 0.6),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Small icon tap target
// ============================================================================

class _IconTap extends StatelessWidget {
  const _IconTap({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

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
