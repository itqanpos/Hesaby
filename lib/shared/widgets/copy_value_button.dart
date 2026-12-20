// lib/shared/widgets/copy_value_button.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../core/utils/phone_copy.dart';

/// زرار صغير ينسخ قيمة ظاهرة على الشاشة، وبيختفي خالص لو مفيش قيمة.
///
/// النسخ بيتحط في الحافظة كنص عادي، ورسالة قصيرة بتأكد إنه اتنسخ.
class CopyValueButton extends StatelessWidget {
  const CopyValueButton({
    required this.value,
    required this.copiedMessage,
    this.label = 'نسخ الرقم',
    this.toClipboard,
    super.key,
  });

  /// القيمة المعروضة على الشاشة. فاضية أو null = مفيش زرار.
  final String? value;

  /// نص التأكيد بعد النسخ.
  final String copiedMessage;

  final String label;

  /// اللي بيتحط في الحافظة. الافتراضي: الرقم بأرقام لاتينية من غير مسافات
  /// ولا شرطات. بيتغيّر في الاختبارات.
  final String Function(String raw)? toClipboard;

  @override
  Widget build(BuildContext context) {
    final String raw = value?.trim() ?? '';
    if (raw.isEmpty) return const SizedBox.shrink();

    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return OutlinedButton.icon(
      onPressed: () => _copy(context, raw),
      icon: const Icon(Icons.content_copy_outlined, size: 13),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.primary,
        side: BorderSide(color: scheme.primary),
        backgroundColor: scheme.surface,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        // من ثيم التطبيق عشان الخط (عربي) يفضل هو هو، مش خط افتراضي.
        textStyle: theme.textTheme.labelSmall?.copyWith(
          fontSize: AppFontSize.f11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Future<void> _copy(BuildContext context, String raw) async {
    final String text = (toClipboard ?? phoneForClipboard)(raw);
    if (text.isEmpty) return;

    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(copiedMessage),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
