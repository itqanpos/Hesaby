// lib/features/product_import/presentation/widgets/product_import_section.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_button.dart';

/// قسم «استيراد أصناف من ملف» جوّه صفحة النسخ الاحتياطي.
///
/// نفس الصفحة اللي فيها النسخة والاسترجاع: محل عنده ملف أصناف جاهز بيدخل
/// من هنا بدل ما يكتب الأصناف واحدة واحدة.
class ProductImportSection extends StatelessWidget {
  const ProductImportSection({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.upload_file_outlined, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'استيراد أصناف من ملف',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              _Tag(text: 'Excel'),
              const SizedBox(width: 6),
              _Tag(text: 'CSV'),
            ],
          ),
          const SizedBox(height: 12),
          AppButton(
            label: 'اختيار ملف',
            icon: Icons.file_open_outlined,
            onPressed: () => context.pushNamed(AppRouter.productImportName),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.tealActionSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: AppColors.tealAction,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
