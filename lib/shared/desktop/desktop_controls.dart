// lib/shared/desktop/desktop_controls.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'desktop_tokens.dart';

/// شريط الفلتر الواحد: بحث + فلاتر + تحديث/تصدير في صف واحد فوق الجدول.
class DeskFilterBar extends StatelessWidget {
  const DeskFilterBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: DeskTokens.topBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: DeskTokens.card(),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 6),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// بحث مضغوط بارتفاع 28px — بيفضل شغال من F2.
class DeskSearchField extends StatelessWidget {
  const DeskSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.focusNode,
    this.width = 240,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: DeskTokens.controlHeight,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        onChanged: onChanged,
        style: DeskTokens.cell,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: DeskTokens.small,
          prefixIcon: const Icon(Icons.search, size: 15),
          prefixIconConstraints: const BoxConstraints(minWidth: 26),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  splashRadius: 12,
                  iconSize: 14,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 22,
                    minHeight: 22,
                  ),
                  tooltip: 'مسح البحث',
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                  icon: const Icon(Icons.close, size: 14),
                ),
          suffixIconConstraints: const BoxConstraints(minWidth: 24),
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(7),
            borderSide: const BorderSide(color: DeskTokens.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(7),
            borderSide: const BorderSide(color: DeskTokens.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(7),
            borderSide: const BorderSide(color: DeskTokens.brand),
          ),
        ),
      ),
    );
  }
}

/// خيار في قايمة منسدلة مضغوطة.
@immutable
class DeskOption<T> {
  const DeskOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// زر قايمة منسدلة في شريط الفلتر: «الحالة: الكل».
class DeskDropdown<T> extends StatelessWidget {
  const DeskDropdown({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.options,
    required this.onSelected,
    this.icon,
  });

  final String label;
  final String valueLabel;
  final List<DeskOption<T>> options;
  final ValueChanged<T> onSelected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      tooltip: label,
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      onSelected: onSelected,
      itemBuilder: (BuildContext context) => <PopupMenuEntry<T>>[
        for (final DeskOption<T> option in options)
          PopupMenuItem<T>(
            value: option.value,
            height: 32,
            child: Text(option.label, style: DeskTokens.cell),
          ),
      ],
      child: Container(
        height: DeskTokens.controlHeight,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: DeskTokens.surface,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: DeskTokens.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 14, color: DeskTokens.muted),
              const SizedBox(width: 4),
            ],
            Text(label, style: DeskTokens.small),
            const SizedBox(width: 4),
            Text(valueLabel, style: DeskTokens.smallStrong),
            const Icon(Icons.expand_more, size: 14, color: DeskTokens.mutedSoft),
          ],
        ),
      ),
    );
  }
}

/// مجموعة أزرار حالة (الكل / نواقص / نفد) في شريط الفلتر.
class DeskSegmented<T> extends StatelessWidget {
  const DeskSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onSelected,
  });

  final List<DeskOption<T>> options;
  final T value;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: DeskTokens.controlHeight,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F6F5),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: DeskTokens.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final DeskOption<T> option in options)
            GestureDetector(
              onTap: () => onSelected(option.value),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: option.value == value
                      ? DeskTokens.surface
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(5),
                  boxShadow: option.value == value
                      ? const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x11000000),
                            blurRadius: 2,
                            offset: Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  option.label,
                  style: option.value == value
                      ? DeskTokens.smallStrong
                      : DeskTokens.small,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// زر أيقونة مضغوط بارتفاع 28px.
class DeskIconAction extends StatelessWidget {
  const DeskIconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.label,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final String? label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final Color color = onPressed == null
        ? DeskTokens.mutedSoft
        : (active ? DeskTokens.brand : DeskTokens.muted);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          height: DeskTokens.controlHeight,
          padding: EdgeInsets.symmetric(horizontal: label == null ? 6 : 8),
          decoration: BoxDecoration(
            color: active ? DeskTokens.brandSoft : DeskTokens.surface,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: active ? DeskTokens.brand : DeskTokens.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 15, color: color),
              if (label != null) ...<Widget>[
                const SizedBox(width: 4),
                Text(
                  label!,
                  style: DeskTokens.smallStrong.copyWith(color: color),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// زر أساسي مضغوط (مثل «فاتورة شراء جديدة»).
class DeskPrimaryButton extends StatelessWidget {
  const DeskPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null;
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        height: DeskTokens.controlHeight,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: enabled ? DeskTokens.brand : DeskTokens.border,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 15, color: Colors.white),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: DeskTokens.smallStrong.copyWith(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

/// شارة حالة ملوّنة صغيرة (متاح / نواقص / نفد ...).
class DeskBadge extends StatelessWidget {
  const DeskBadge({
    super.key,
    required this.label,
    required this.color,
    required this.background,
    this.icon,
  });

  final String label;
  final Color color;
  final Color background;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 10, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: DeskTokens.small.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// اختصار في الشريط السفلي: مفتاح + وصف.
@immutable
class DeskKeyHint {
  const DeskKeyHint(this.key, this.label);

  final String key;
  final String label;
}

/// شريط الاختصارات الثابت تحت الشاشة.
class DeskKeyBar extends StatelessWidget {
  const DeskKeyBar({super.key, required this.hints});

  final List<DeskKeyHint> hints;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: DeskTokens.keyBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: <Widget>[
          for (final DeskKeyHint hint in hints) ...<Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: DeskTokens.surface,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: DeskTokens.border),
              ),
              child: Text(
                hint.key,
                style: DeskTokens.small.copyWith(
                  fontWeight: FontWeight.w700,
                  color: DeskTokens.muted,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Text(hint.label, style: DeskTokens.small),
            const SizedBox(width: 12),
          ],
          const Spacer(),
          Text(
            'كل حاجة من الكيبورد — الماوس اختياري',
            style: DeskTokens.small.copyWith(color: DeskTokens.mutedSoft),
          ),
        ],
      ),
    );
  }
}

/// اختصارات لوحة المفاتيح للشاشة: F2 بحث، F3 فلتر، F5 تحديث، Enter فتح،
/// Esc رجوع. بترجّع FocusNode للبحث عشان الشاشة تقدر تركّز عليه.
class DeskShortcuts extends StatelessWidget {
  const DeskShortcuts({
    super.key,
    required this.child,
    required this.onSearch,
    required this.onFilter,
    required this.onRefresh,
    this.onOpen,
    this.onEscape,
    this.extra = const <LogicalKeyboardKey, VoidCallback>{},
  });

  final Widget child;
  final VoidCallback onSearch;
  final VoidCallback onFilter;
  final VoidCallback onRefresh;
  final VoidCallback? onOpen;
  final VoidCallback? onEscape;
  final Map<LogicalKeyboardKey, VoidCallback> extra;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.f2): onSearch,
        const SingleActivator(LogicalKeyboardKey.f3): onFilter,
        const SingleActivator(LogicalKeyboardKey.f5): onRefresh,
        if (onOpen != null)
          const SingleActivator(LogicalKeyboardKey.f4): onOpen!,
        if (onEscape != null)
          const SingleActivator(LogicalKeyboardKey.escape): onEscape!,
        for (final MapEntry<LogicalKeyboardKey, VoidCallback> entry
            in extra.entries)
          SingleActivator(entry.key): entry.value,
      },
      child: Focus(autofocus: true, child: child),
    );
  }
}
