// lib/features/pos/presentation/widgets/pos_numeric_keypad.dart
//
// لوحة الأرقام الجانبية على الديسكتوب — اتجاه «ب» المعتمد ٢٦ ديسمبر ٢٠٢٦:
// لوحة بعرض ٣٠٠ على جنب الشاشة، بتظهر لما الكاشير يدوس على خانة رقمية في
// السلة (الكمية أو السعر)، والسلة بتفضل ٤ صفوف وبيان الدفع ظاهر كامل.
//
// اللوحة بتكتب في نفس الكونترولر اللي جوه الخانة، فمفيش رقم بيتكرر في مكانين،
// و«إدخال» بينادي نفس الـcommit اللي الخانة بتناديه لما تفقد التركيز.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../state/pos_keypad_state.dart';

/// حشو شارة اسم الخانة في بطاقة اللوحة: ١ رأسي = نص أصغر توكن مسافات
/// (التصميم المعتمد بيقول ١px، ومفيش توكن بـ١ في المقياس).
const double _kTargetLabelPadV = AppSpacing.s2 / 2;

class PosNumericKeypad extends ConsumerWidget {
  const PosNumericKeypad({super.key});

  /// العرض المعتمد في الموك (٣٠٠ بكسل).
  static const double panelWidth = 300;

  static const List<List<String>> _rows = <List<String>>[
    <String>['7', '8', '9'],
    <String>['4', '5', '6'],
    <String>['1', '2', '3'],
    <String>['0', '.', '⌫'],
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PosKeypadTarget? target = ref.watch(posKeypadProvider);
    if (target == null) return const SizedBox.shrink();

    return Container(
      width: panelWidth,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.fromLTRB(AppSpacing.s10, AppSpacing.s10, AppSpacing.s10, AppSpacing.s10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _header(context, scheme, target),
          const SizedBox(height: AppSpacing.s8),
          _targetCard(context, scheme, target),
          const SizedBox(height: AppSpacing.s10),
          Expanded(child: _keys(context, scheme, target)),
          const SizedBox(height: AppSpacing.s10),
          SizedBox(
            height: 56,
            child: Material(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(9),
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () {
                  target.onCommit();
                  target.onClose();
                },
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        'إدخال',
                        style: deskText(
                          size: 16,
                          weight: FontWeight.w800,
                          color: scheme.onPrimary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      Icon(Icons.keyboard_return, size: 20, color: scheme.onPrimary),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s6),
          Text(
            'الرقم بيتكتب في الخانة المحددة في السلة',
            textAlign: TextAlign.center,
            style: deskText(size: 10.5, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, ColorScheme scheme, PosKeypadTarget target) {
    return Row(
      children: <Widget>[
        Icon(Icons.dialpad, size: 17, color: scheme.primary),
        const SizedBox(width: AppSpacing.s6),
        Text(
          'إدخال رقم',
          style: deskText(size: 13, weight: FontWeight.w800),
        ),
        const Spacer(),
        SizedBox(
          width: 30,
          height: 30,
          child: InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: target.onClose,
            child: Icon(Icons.close, size: 17, color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  Widget _targetCard(BuildContext context, ColorScheme scheme, PosKeypadTarget target) {
    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s10, AppSpacing.s8, AppSpacing.s10, AppSpacing.s8),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6, vertical: _kTargetLabelPadV),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  target.label,
                  style: deskText(size: 10.5, weight: FontWeight.w800, color: scheme.primary),
                ),
              ),
              const SizedBox(width: AppSpacing.s6),
              Expanded(
                child: Text(
                  target.productName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: deskText(size: 10.5, color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s4),
          // الرقم اللي بيتكتب دلوقتي — نفس الكونترولر بتاع الخانة، مش نسخة.
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: target.controller,
            builder: (BuildContext context, TextEditingValue value, Widget? _) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  Text(
                    value.text.isEmpty ? '0' : value.text,
                    style: deskText(size: 30, weight: FontWeight.w900, color: scheme.onSurface, tabular: true),
                  ),
                  const SizedBox(width: AppSpacing.s6),
                  Flexible(
                    child: Text(
                      target.unitName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: deskText(size: 11, color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _keys(BuildContext context, ColorScheme scheme, PosKeypadTarget target) {
    // الكيبورد بيتقرا من الشمال لليمين زي أي كيبورد أرقام، مهما كانت واجهة
    // البرنامج عربي.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: <Widget>[
          for (int r = 0; r < _rows.length; r++) ...<Widget>[
            if (r > 0) const SizedBox(height: AppSpacing.s6),
            Expanded(
              child: Row(
                children: <Widget>[
                  for (int c = 0; c < _rows[r].length; c++) ...<Widget>[
                    if (c > 0) const SizedBox(width: AppSpacing.s6),
                    Expanded(
                      child: _KeyButton(
                        label: _rows[r][c],
                        onTap: () {
                          final String key = _rows[r][c];
                          if (key == '⌫') {
                            _backspace(target);
                          } else {
                            _insert(target, key);
                          }
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// بيكتب في مكان المؤشر، ولو فيه تحديد (زي ما الخانة بتتحدد كلها عند
  /// الفوكس) بيستبدله — عشان «12» تبقى 12 مش 1212.
  void _insert(PosKeypadTarget target, String ch) {
    if (target.replaceOnNextKey) {
      target.replaceOnNextKey = false;
      target.controller.value = TextEditingValue(
        text: ch,
        selection: TextSelection.collapsed(offset: ch.length),
      );
      return;
    }
    final TextEditingValue value = target.controller.value;
    final String text = value.text;
    final TextSelection selection = value.selection;
    if (ch == '.') {
      if (!target.allowDecimal || text.contains('.')) return;
    }
    final int start = selection.isValid ? selection.start : text.length;
    final int end = selection.isValid ? selection.end : text.length;
    final String next = text.replaceRange(start, end, ch);
    target.controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + ch.length),
    );
  }

  void _backspace(PosKeypadTarget target) {
    if (target.replaceOnNextKey) {
      target.replaceOnNextKey = false;
      target.controller.value = const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
      return;
    }
    final TextEditingValue value = target.controller.value;
    final String text = value.text;
    final TextSelection selection = value.selection;
    if (!selection.isValid) return;
    if (!selection.isCollapsed) {
      target.controller.value = TextEditingValue(
        text: text.replaceRange(selection.start, selection.end, ''),
        selection: TextSelection.collapsed(offset: selection.start),
      );
      return;
    }
    if (selection.start <= 0) return;
    final int caret = selection.start;
    target.controller.value = TextEditingValue(
      text: text.replaceRange(caret - 1, caret, ''),
      selection: TextSelection.collapsed(offset: caret - 1),
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isBackspace = label == '⌫';
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outlineVariant),
          ),
          alignment: Alignment.center,
          child: isBackspace
              ? Icon(Icons.backspace_outlined, size: 21, color: scheme.onSurfaceVariant)
              : Text(
                  label,
                  style: deskText(
                    size: 23,
                    weight: FontWeight.w800,
                    color: scheme.onSurface,
                    tabular: true,
                  ),
                ),
        ),
      ),
    );
  }
}
