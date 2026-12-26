// لوحة مفاتيح لمس للويندوز على الجنب (اتجاه «ب» اللي محمد اختاره).
//
// ٣٠٠ بكسل من العرض، والسلة تفضل ٤ صفوف وبيان الدفع كامل. بتفتح لما الكاشير
// يدوس على خانة رقمية، وبتقفل لما التركيز يخرج منها أو بزرار الإغلاق. أزرار
// كبيرة (٥٦ بكسل وأكثر) لأن الإصبع على شاشة لمس مش ماوس.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';

/// اللوحة مفتوحة ولا مقفولة. الديسكتوب بس اللي بيستخدمها.
final StateProvider<bool> posTouchKeypadOpenProvider =
    StateProvider<bool>((ref) => false);

/// بتكتب في الخانة اللي ليها التركيز دلوقتي.
///
/// مش بنمسك controller لكل خانة: الخانة المركزة هي الهدف، والكتابة بتروح
/// لـ[EditableTextState] بتاعها. لو مفيش خانة مركزة، النداء مابيعملش حاجة.
void posKeypadType({bool backspace = false, String digit = ''}) {
  final BuildContext? context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return;
  final EditableTextState? state =
      context.findAncestorStateOfType<EditableTextState>();
  if (state == null) return;

  final TextEditingValue value = state.widget.controller.value;
  final TextSelection selection = value.selection;
  final int start = selection.start < 0 ? value.text.length : selection.start;
  final int end = selection.end < 0 ? value.text.length : selection.end;
  final String text = value.text;

  if (backspace) {
    if (start == end && start > 0) {
      final String next = text.substring(0, start - 1) + text.substring(end);
      state.updateEditingValue(TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: start - 1),
      ));
    } else if (start != end) {
      final String next = text.substring(0, start) + text.substring(end);
      state.updateEditingValue(TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: start),
      ));
    }
    return;
  }

  final String next = text.substring(0, start) + digit + text.substring(end);
  state.updateEditingValue(TextEditingValue(
    text: next,
    selection: TextSelection.collapsed(offset: start + digit.length),
  ));
}

class PosTouchKeypad extends ConsumerWidget {
  const PosTouchKeypad({super.key, this.width = 300});

  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.s8, AppSpacing.s6, AppSpacing.s8, AppSpacing.s0),
            child: Row(
              children: <Widget>[
                IconButton(
                  onPressed: () =>
                      ref.read(posTouchKeypadOpenProvider.notifier).state = false,
                  icon: const Icon(Icons.keyboard_hide_outlined),
                  tooltip: 'إغلاق',
                ),
                const Spacer(),
                Text('لوحة الأرقام',
                    style: TextStyle(fontSize: AppFontSize.f13, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          Expanded(child: _Grid()),
        ],
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  Widget _key(BuildContext context, String label,
      {VoidCallback? onTap, IconData? icon}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s3),
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Center(
              child: icon != null
                  ? Icon(icon, size: 26)
                  : Text(label,
                      style: const TextStyle(
                          fontSize: AppFontSize.f21,
                          fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    void digit(String d) => posKeypadType(digit: d);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s6),
      child: Column(
        children: <Widget>[
          for (final List<String> row in <List<String>>[
            <String>['7', '8', '9'],
            <String>['4', '5', '6'],
            <String>['1', '2', '3'],
            <String>['0', '.', '⌫'],
          ])
            Expanded(
              child: Row(
                children: <Widget>[
                  for (final String k in row)
                    k == '⌫'
                        ? _key(context, k,
                            icon: Icons.backspace_outlined,
                            onTap: () => posKeypadType(backspace: true))
                        : _key(context, k, onTap: () => digit(k)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// بيفتح اللوحة لما التركيز يدخل على خانة نص، ويقفلها لما يخرج منها.
class PosTouchKeypadAutoOpen extends ConsumerStatefulWidget {
  const PosTouchKeypadAutoOpen({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<PosTouchKeypadAutoOpen> createState() =>
      _PosTouchKeypadAutoOpenState();
}

class _PosTouchKeypadAutoOpenState extends ConsumerState<PosTouchKeypadAutoOpen> {
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    final FocusNode? node = FocusManager.instance.primaryFocus;
    // الـFocusNode بتاع TextField جوه EditableText، فبنشوف لو ليه
    // EditableTextState فوقه بدل ما نختبر نوع الودجت اللي ماسك النود.
    final bool onTextField =
        node?.context?.findAncestorStateOfType<EditableTextState>() != null;
    if (ref.read(posTouchKeypadOpenProvider) != onTextField) {
      ref.read(posTouchKeypadOpenProvider.notifier).state = onTextField;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// خدمة صغيرة عشان نقدر نستخدمها في التست من غير FocusManager.
@visibleForTesting
void posKeypadTypeInto(TextEditingController controller, String digit) {
  final TextSelection s = controller.selection;
  final int start = s.start < 0 ? controller.text.length : s.start;
  final int end = s.end < 0 ? controller.text.length : s.end;
  controller.value = TextEditingValue(
    text: controller.text.substring(0, start) + digit + controller.text.substring(end),
    selection: TextSelection.collapsed(offset: start + digit.length),
  );
}
