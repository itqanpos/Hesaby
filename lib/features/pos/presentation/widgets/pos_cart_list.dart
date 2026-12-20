// lib/features/pos/presentation/widgets/pos_cart_list.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/dialogs/app_confirm_dialog.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../domain/entities/pos_cart.dart';
import '../../domain/entities/pos_cart_line.dart';
import '../services/pos_product_add_flow.dart' show posFormatQuantity;
import '../state/pos_providers.dart';
import 'pos_cart_line_tile.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../app/theme/app_colors.dart';

/// The list of lines currently in the POS cart.
///
/// Behaviour:
/// * When the cart is empty, an [AppEmptyView] is shown with a short hint.
/// * Otherwise, one [PosCartLineTile] is rendered per line, separated by a
///   thin divider.
///
/// Quantity and price are edited **by typing** inside each tile. The tile
/// commits a new value by calling [PosCartNotifier.setLineQuantity] /
/// [PosCartNotifier.setLinePrice], which enforce the available-stock cap
/// and the price bounds respectively. When a value is rejected, the tile
/// resets its field and shows a small inline hint — no snack bar is
/// involved.
class PosCartList extends ConsumerStatefulWidget {
  const PosCartList({super.key});

  @override
  ConsumerState<PosCartList> createState() => _PosCartListState();
}

class _PosCartListState extends ConsumerState<PosCartList> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// السلة بقت تتحرك لوحدها لآخر صف لما يتضاف صنف: الصنف الجديد كان
  /// بيتضاف تحت الشاشة (وتحت الكيبور)، فالكاشير ما كانش شايف اللي ضافه.
  void _scrollToLastLine() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final PosCart cart = ref.watch(posCartProvider);

    // عدد السطور زاد = صنف جديد اتضاف. تعديل كمية سطر موجود مش بيعمل سكرول
    // عشان ما يزقّش الشاشة وانت بتكتب.
    ref.listen<PosCart>(posCartProvider, (PosCart? previous, PosCart next) {
      final int before = previous?.lines.length ?? 0;
      if (next.lines.length > before) {
        _scrollToLastLine();
      }
    });

    if (cart.isEmpty) {
      return AppEmptyView(
        icon: Icons.shopping_cart_outlined,
        title: L10n.current.theCartIsEmpty,
        message: L10n.current.searchForAProductOrScanItsBarcodeToAddIt,
      );
    }

    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
      itemCount: cart.lines.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final PosCartLine line = cart.lines[index];

        return PosCartLineTile(
          line: line,
          onSetQuantity: (double quantity) {
            return ref.read(posCartProvider.notifier).setLineQuantity(
                  productId: line.productId,
                  unitId: line.unitId,
                  quantity: quantity,
                );
          },
          onSetPrice: (double price) {
            return ref.read(posCartProvider.notifier).setLinePrice(
                  productId: line.productId,
                  unitId: line.unitId,
                  unitPrice: price,
                );
          },
          onRemove: () async {
            // زر X جنب خانة السعر، وضغطة غلط بتشيل السطر كله من غير ما حد
            // ياخد باله غير لما الإجمالي يطلع غلط. بنسأل الأول، والدايلوج
            // بيقول اسم الصنف وكميته عشان الكاشير يتأكد إنه بيمسح السطر الصح.
            final bool confirmed = await AppConfirmDialog.show(
              context,
              title: 'حذف الصنف من الفاتورة؟',
              message: '«${line.productName}» هيتشال من الفاتورة '
                  '(${posFormatQuantity(line.quantity)} ${line.unitName}).',
              confirmLabel: 'حذف',
              cancelLabel: 'رجوع',
              isDestructive: true,
            );
            if (!confirmed || !context.mounted) return;
            ref.read(posCartProvider.notifier).removeLine(
                  productId: line.productId,
                  unitId: line.unitId,
                );
          },
        );
      },
    );
  }
}
