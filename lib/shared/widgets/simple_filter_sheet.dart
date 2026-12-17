// lib/shared/widgets/simple_filter_sheet.dart

import 'package:flutter/material.dart';

import 'app_button.dart';

/// نتيجة شيت الفلتر البسيط.
///
/// `null` من [showSimpleFilterSheet] معناها إن المستخدم قفل الشيت؛ لكن
/// `(null,)` معناها إنه اختار «الكل». عشان كده النتيجة ملفوفة في record:
/// الفرق بين «مفيش اختيار» و«اختيار الكل» مهم.
typedef SimpleFilterResult<T> = (T?,);

/// شيت فلتر بخيار واحد (راديو): بيستخدم في الشاشات اللي كان فيها صف chips
/// للفلترة، بعد ما بقى الفلتر زرار واحد جنب البحث.
Future<SimpleFilterResult<T>?> showSimpleFilterSheet<T>({
  required BuildContext context,
  required String sectionTitle,
  required List<(T?, String)> options,
  required T? current,
}) {
  return showModalBottomSheet<SimpleFilterResult<T>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) => _SimpleFilterSheet<T>(
      sectionTitle: sectionTitle,
      options: options,
      current: current,
    ),
  );
}

class _SimpleFilterSheet<T> extends StatelessWidget {
  const _SimpleFilterSheet({
    required this.sectionTitle,
    required this.options,
    required this.current,
  });

  final String sectionTitle;
  final List<(T?, String)> options;
  final T? current;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.filter_alt_outlined, color: scheme.primary),
              const SizedBox(width: 8),
              Text(
                'الفلاتر',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              sectionTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final (T? value, String label) in options)
                ChoiceChip(
                  label: Text(label),
                  selected: current == value,
                  onSelected: (_) =>
                      Navigator.of(context).pop<SimpleFilterResult<T>>(
                    (value,),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              Expanded(
                child: AppButton(
                  label: 'إلغاء',
                  variant: AppButtonVariant.text,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: AppButton(
                  label: 'مسح الفلتر',
                  icon: Icons.filter_alt_off_outlined,
                  variant: AppButtonVariant.secondary,
                  onPressed: () => Navigator.of(context).pop<SimpleFilterResult<T>>(
                    (null,),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
