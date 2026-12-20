// lib/features/accounting/presentation/pages/posting_errors_desktop_layout.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/desktop/desktop_table.dart';
import '../../domain/entities/journal_entry.dart';
import '../../domain/entities/posting_error.dart';

/// أخطاء الترحيل على الديسكتوب: جدول كثيف + لوحة تفاصيل فيها إعادة المحاولة.
///
/// نفس بيانات شاشة الموبايل. القايمة الطويلة بقت جدول، والرسالة والتاريخ
/// والزرار في لوحة على الجنب بدل سطر تحت كل مستند.
class PostingErrorsDesktopLayout extends StatefulWidget {
  const PostingErrorsDesktopLayout({
    super.key,
    required this.errors,
    required this.onRetry,
    required this.onRefresh,
  });

  final List<PostingError> errors;
  final Future<void> Function(PostingError error) onRetry;
  final Future<void> Function() onRefresh;

  @override
  State<PostingErrorsDesktopLayout> createState() =>
      _PostingErrorsDesktopLayoutState();
}

class _PostingErrorsDesktopLayoutState
    extends State<PostingErrorsDesktopLayout> {
  String? _selectedKey;

  static String _keyOf(PostingError error, int index) =>
      error.sourceId ?? '${error.sourceType}-$index';

  PostingError? get _selected {
    if (widget.errors.isEmpty) return null;
    for (int i = 0; i < widget.errors.length; i++) {
      if (_keyOf(widget.errors[i], i) == _selectedKey) return widget.errors[i];
    }
    return widget.errors.first;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DateFormat dateFormat = DateFormat('yyyy-MM-dd HH:mm');

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DeskPageBar(
            title: 'أخطاء الترحيل',
            subtitle: 'مستندات اتحفظت من غير قيد',
            chips: <Widget>[
              DeskChip(
                label: '${widget.errors.length} مستند',
                color: scheme.error,
              ),
            ],
            actions: <Widget>[
              IconButton(
                tooltip: 'تحديث',
                onPressed: () => widget.onRefresh(),
                icon: const Icon(Icons.refresh, size: 18),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s10),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      border: Border.all(color: scheme.outlineVariant),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: widget.errors.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'مفيش مستندات من غير قيد. كل حاجة مرحّلة.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                          )
                        : DesktopTable(
                            columns: const <DesktopTableColumn>[
                              DesktopTableColumn(label: 'المصدر', flex: 3),
                              DesktopTableColumn(label: 'الرسالة', flex: 7),
                              DesktopTableColumn(label: 'التاريخ', flex: 3),
                            ],
                            rows: <List<String>>[
                              for (int i = 0; i < widget.errors.length; i++)
                                <String>[
                                  glSourceLabel(widget.errors[i].sourceType),
                                  widget.errors[i].message,
                                  '\u202A${dateFormat.format(widget.errors[i].createdAt)}\u202C',
                                ],
                            ],
                            rowHeight: 34,
                            fillHeight: true,
                            onRowTap: (int index) => setState(
                              () => _selectedKey = _keyOf(
                                widget.errors[index],
                                index,
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s10),
                SizedBox(
                  width: 320,
                  child: Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      border: Border.all(color: scheme.outlineVariant),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: _DetailPanel(
                      error: _selected,
                      dateFormat: dateFormat,
                      onRetry: widget.onRetry,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailPanel extends StatelessWidget {
  const _DetailPanel({
    required this.error,
    required this.dateFormat,
    required this.onRetry,
  });

  final PostingError? error;
  final DateFormat dateFormat;
  final Future<void> Function(PostingError error) onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PostingError? item = error;

    if (item == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Text(
            'اختار مستند من الجدول تشوف تفاصيله.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.error_outline, size: 18, color: scheme.error),
              const SizedBox(width: AppSpacing.s6),
              Expanded(
                child: Text(
                  glSourceLabel(item.sourceType),
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.errorContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              item.message,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
            ),
          ),
          const SizedBox(height: AppSpacing.s10),
          Row(
            children: <Widget>[
              Text('وقت الحفظ',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant)),
              const Spacer(),
              Text(
                dateFormat.format(item.createdAt),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const Spacer(),
          if (item.sourceId != null)
            SizedBox(
              height: 36,
              child: FilledButton.icon(
                onPressed: () => onRetry(item),
                icon: const Icon(Icons.refresh, size: 17),
                label: const Text('إعادة المحاولة'),
              ),
            ),
        ],
      ),
    );
  }
}
