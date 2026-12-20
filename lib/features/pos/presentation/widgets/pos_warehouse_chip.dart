// lib/features/pos/presentation/widgets/pos_warehouse_bar.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../warehouse_transfer/domain/entities/warehouse_option.dart';
import '../../../warehouses/presentation/providers/pos_warehouse_provider.dart';
import '../../../warehouses/presentation/widgets/pos_warehouse_picker.dart';
import '../../../../app/theme/app_colors.dart';

/// شريط رفيع بيقول الكاشير بيبيع من أنهي مخزن، ويسمح له يغيّره.
///
/// كل مخزن رصيده لوحده، فالشريط مش زينة: هو اللي بيحدد الرصيد اللي الشاشة
/// بتعرضه واللي البيعة بتخصمه. فرع بمخزن رئيسي واحد مش بيشوف الشريط خالص.
class PosWarehouseChip extends ConsumerWidget {
  const PosWarehouseChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    final String? branchId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentBranch?.id,
      ),
    );

    if (companyId == null || branchId == null) {
      return const SizedBox.shrink();
    }

    final PosWarehouseScope scope =
        PosWarehouseScope(companyId: companyId, branchId: branchId);
    final AsyncValue<PosWarehouseState> state =
        ref.watch(posWarehouseProvider(scope));

    final PosWarehouseState? value = state.valueOrNull;
    if (value == null || !value.showSelector || value.selected == null) {
      return const SizedBox.shrink();
    }

    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final WarehouseOption selected = value.selected!;

    // شريحة صغيرة جانب اختيار العميل: أيقونة + اسم المخزن + سهم. عرضها
    // بحجم الاسم لحد حد أقصى، والاسم الطويل بيتقصّر من آخره (…) — والاسم
    // الكامل موجود دايمًا في ورقة الاختيار.
    // حقل مستقل: نفس لون وحدود حقل العميل، بارتفاعه، وعرضه بحجم الاسم.
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 172),
      child: Material(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openPicker(context, ref, scope, value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.warehouse_outlined,
                  size: 18,
                  color: scheme.primary,
                ),
                const SizedBox(width: AppSpacing.s6),
                Flexible(
                  child: Text(
                    selected.name,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.s2),
                Icon(
                  Icons.unfold_more,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openPicker(
    BuildContext context,
    WidgetRef ref,
    PosWarehouseScope scope,
    PosWarehouseState state,
  ) async {
    final WarehouseOption? picked = await showPosWarehousePicker(
      context,
      warehouses: state.warehouses,
      selected: state.selected,
    );
    if (picked == null) return;
    await ref.read(posWarehouseProvider(scope).notifier).select(picked);
  }
}
