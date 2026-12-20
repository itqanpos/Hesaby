// lib/shared/widgets/simple_filter_sheet.dart

import 'package:flutter/material.dart';

import 'app_button.dart';
import '../../../app/theme/app_colors.dart';

/// قسم واحد في شيت الفلاتر: عنوان + خيارات (راديو) + القيمة الحالية.
///
/// [value] فاضية ('') معناها «الكل».
class FilterSection {
  const FilterSection({
    required this.key,
    required this.title,
    required this.options,
    required this.value,
  });

  /// مفتاح القسم في النتيجة اللي بترجع من [showFilterSheet].
  final String key;

  final String title;

  /// (قيمة, نص معروض). القيمة الفاضية = «الكل».
  final List<(String, String)> options;

  final String value;
}

/// نتيجة [showSimpleFilterSheet]: `null` = المستخدم قفل الشيت، و`(null,)` =
/// اختار «الكل».
typedef SimpleFilterResult<T> = (T?,);

/// شيت الفلاتر الموحّد: أي عدد من الأقسام، كل قسم خيار واحد.
///
/// ده المكوّن الوحيد لأي فلتر في التطبيق — بدل ما كل شاشة تبني شيتها.
/// بيرجّع خريطة `مفتاح القسم → القيمة المختارة` ('' = الكل)، أو `null` لو
/// المستخدم قفل الشيت من غير تطبيق.
Future<Map<String, String>?> showFilterSheet({
  required BuildContext context,
  required List<FilterSection> sections,
}) {
  return showModalBottomSheet<Map<String, String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) =>
        _FilterSheet(sections: sections),
  );
}

/// اختصار للفلتر اللي فيه قسم واحد (زي «نوع الحركة» أو «الفترة»).
Future<SimpleFilterResult<T>?> showSimpleFilterSheet<T>({
  required BuildContext context,
  required String sectionTitle,
  required List<(T?, String)> options,
  required T? current,
}) async {
  // القيم بتتحوّل لنصوص بمفتاح الفهرس، وبنرجّع القيمة الأصلية بعدين.
  final List<(String, String)> encoded = <(String, String)>[
    for (int i = 0; i < options.length; i++)
      ('$i', options[i].$2),
  ];
  final int currentIndex = options.indexWhere(
    ((T?, String) o) => o.$1 == current,
  );

  final Map<String, String>? picked = await showFilterSheet(
    context: context,
    sections: <FilterSection>[
      FilterSection(
        key: 'value',
        title: sectionTitle,
        options: encoded,
        value: currentIndex < 0 ? '0' : '$currentIndex',
      ),
    ],
  );
  if (picked == null) return null;
  final int index = int.tryParse(picked['value'] ?? '') ?? 0;
  if (index < 0 || index >= options.length) return (null,);
  return (options[index].$1,);
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.sections});

  final List<FilterSection> sections;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final Map<String, String> _draft = <String, String>{
    for (final FilterSection section in widget.sections)
      section.key: section.value,
  };

  bool get _hasAny => _draft.values.any((String v) => v.isNotEmpty);

  void _clearAll() {
    setState(() {
      for (final FilterSection section in widget.sections) {
        _draft[section.key] = '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.filter_alt_outlined, color: scheme.primary),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  'الفلاتر',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (_hasAny)
                  TextButton.icon(
                    onPressed: _clearAll,
                    icon: const Icon(Icons.clear_all, size: 18),
                    label: const Text('مسح الكل'),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            for (final FilterSection section in widget.sections) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  section.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final (String value, String label) in section.options)
                    ChoiceChip(
                      label: Text(label),
                      selected: _draft[section.key] == value,
                      onSelected: (_) => setState(
                        () => _draft[section.key] = value,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.s18),
            ],
            Row(
              children: <Widget>[
                Expanded(
                  child: AppButton(
                    label: 'إلغاء',
                    variant: AppButtonVariant.text,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  flex: 2,
                  child: AppButton(
                    label: 'تطبيق',
                    icon: Icons.check,
                    onPressed: () =>
                        Navigator.of(context).pop(Map<String, String>.of(_draft)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
