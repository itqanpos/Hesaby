// lib/features/product_import/presentation/widgets/product_import_section.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_button.dart';

/// قسم «استيراد من ملف» جوّه صفحة النسخ الاحتياطي: أصناف، عملاء، موردين.
///
/// نفس الصفحة اللي فيها النسخة والاسترجاع: محل عنده ملفات جاهزة بيدخلها
/// من هنا بدل ما يكتب كل حاجة بإيده.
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
                  'استيراد من ملف',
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
          Text(
            'أصناف',
            style: theme.textTheme.labelLarge
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          AppButton(
            label: 'استيراد أصناف',
            icon: Icons.inventory_2_outlined,
            expanded: true,
            onPressed: () => context.pushNamed(AppRouter.productImportName),
          ),
          const SizedBox(height: 12),
          Text(
            'عملاء وموردين',
            style: theme.textTheme.labelLarge
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: AppButton(
                  label: 'استيراد عملاء',
                  icon: Icons.people_outline,
                  variant: AppButtonVariant.outline,
                  onPressed: () =>
                      context.pushNamed(AppRouter.customerImportName),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  label: 'استيراد موردين',
                  icon: Icons.local_shipping_outlined,
                  variant: AppButtonVariant.outline,
                  onPressed: () =>
                      context.pushNamed(AppRouter.supplierImportName),
                ),
              ),
            ],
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
