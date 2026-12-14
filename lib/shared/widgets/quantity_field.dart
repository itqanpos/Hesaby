// lib/shared/widgets/quantity_field.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// خانة كمية بتتكتب بالإيد.
///
/// كل شاشة بتحتاج المستخدم يحدد كمية (تسليم عهدة، طلب توريد…) بتستخدم الخانة
/// دي بدل زرار «+ أضف»: الرقم بيتكتب مباشرة، وفاضي أو صفر معناه الصنف مش
/// داخل الحركة.
///
/// - كيبورد أرقام (بكسور) وبس.
/// - أول ما الخانة تتاخد تركيز، النص بيتحدد كله، فلو فيها «1» وكاتبت «5»
///   بتبقى «5» مش «15».
/// - القيمة بتتظبط من برّه (مثلاً لو اتقصّت على المتاح) والخانة بتتبعها
///   طول ما هي مش في التركيز، عشان ما نضيّعش كتابة المستخدم.
class QuantityField extends StatefulWidget {
  const QuantityField({
    super.key,
    required this.value,
    required this.onChanged,
    this.width = 64,
    this.enabled = true,
    this.hintText = '0',
  });

  /// الكمية الحالية (0 أو أقل = فاضي).
  final double value;

  /// بيتنادى بالرقم المكتوب؛ الأب هو اللي بيقصّ ويظهر الرسالة.
  final ValueChanged<double> onChanged;

  final double width;
  final bool enabled;
  final String hintText;

  @override
  State<QuantityField> createState() => _QuantityFieldState();
}

class _QuantityFieldState extends State<QuantityField> {
  late final TextEditingController _ctrl;
  late final FocusNode _focus;

  static String format(double value) =>
      value <= 0 ? '' : (value == value.roundToDouble()
          ? value.toStringAsFixed(0)
          : value.toString());

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: format(widget.value));
    _focus = FocusNode()..addListener(_selectAllOnFocus);
  }

  void _selectAllOnFocus() {
    if (!_focus.hasFocus) return;
    _ctrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _ctrl.text.length,
    );
  }

  @override
  void didUpdateWidget(covariant QuantityField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && format(widget.value) != _ctrl.text) {
      _ctrl.text = format(widget.value);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      child: TextField(
        controller: _ctrl,
        focusNode: _focus,
        enabled: widget.enabled,
        textAlign: TextAlign.center,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
        ],
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.hintText,
          hintStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w400,
            color: Color(0xFF9AA5AE),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
        onChanged: (String v) => widget.onChanged(double.tryParse(v.trim()) ?? 0),
      ),
    );
  }
}
