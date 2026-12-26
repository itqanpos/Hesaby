// lib/features/pos/presentation/widgets/pos_customer_bar.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/phone_copy.dart';
import '../../../../shared/widgets/customer_balance_chip.dart';
import '../../../sales/domain/entities/sale_entities.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../domain/entities/pos_cart.dart';
import '../state/pos_providers.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../app/theme/app_colors.dart';
import 'pos_warehouse_chip.dart';

/// Compact bar showing the customer attached to the POS cart.
///
/// Behaviour:
/// * Default: L10n.current.cashCustomer + a L10n.current.change button that opens a picker.
/// * With a customer attached: name (and outstanding balance when > 0)
///   plus a small clear button that reverts to a cash sale.
///
/// The bar is deliberately thin — the POS is a selling tool, not a
/// customer-management screen, so the customer strip never grows beyond a
/// single line.
class PosCustomerBar extends ConsumerWidget {
  const PosCustomerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PosCart cart = ref.watch(posCartProvider);

    // A balance moves while the cart is open — a payment taken at the shop, a
    // return, another cashier's invoice. Follow the live customers list and
    // push the fresh number into the cart, so the bar and the payment dialog
    // both use it without a reload.
    _syncLiveBalance(ref, cart);

    final bool hasCustomer = cart.hasCustomer;

    // حقلين منفصلين جنب بعض: العميل (بياخد المساحة) والمخزن (بحجم اسمه).
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s4, AppSpacing.s12, AppSpacing.s4),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: Material(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openCustomerPicker(context, ref),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s12,
              vertical: AppSpacing.s10,
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  hasCustomer
                      ? Icons.person
                      : Icons.person_outline,
                  color: scheme.primary,
                  size: 22,
                ),
                const SizedBox(width: AppSpacing.s10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        hasCustomer
                            ? (cart.customerName ?? L10n.current.customer)
                            : L10n.current.cashCustomer,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (hasCustomer)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.s2),
                          child: CustomerBalanceChip(
                            balance: cart.customerBalance,
                            dense: true,
                          ),
                        ),
                    ],
                  ),
                ),
                if (hasCustomer)
                  IconButton(
                    tooltip: L10n.current.removeCustomer,
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () =>
                        ref.read(posCartProvider.notifier).clearCustomer(),
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        L10n.current.change,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s2),
                      Icon(
                        Icons.chevron_left,
                        color: scheme.primary,
                        size: 18,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
              ),
            ),
            // مخزن البيع: حقل تاني لوحده جانب اختيار العميل.
            const SizedBox(width: AppSpacing.s8),
            const PosWarehouseChip(),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Customer picker
  // ---------------------------------------------------------------------------

  Future<void> _openCustomerPicker(
    BuildContext context,
    WidgetRef ref,
  ) =>
      showPosCustomerPicker(context, ref);
}

/// Opens the customer picker and puts the choice in the cart. Shared with the
/// desktop layout so F3 lands on the same sheet as tapping the bar.
Future<void> showPosCustomerPicker(BuildContext context, WidgetRef ref) async {
  final Customer? selected = await showModalBottomSheet<Customer>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) => const _CustomerPickerSheet(),
  );

  if (selected == null) {
    return;
  }

  ref.read(posCartProvider.notifier).setCustomer(
        customerId: selected.id,
        customerName: selected.name,
        customerBalance: selected.balance,
      );
}

// ============================================================================
// Customer picker sheet
// ============================================================================

class _CustomerPickerSheet extends ConsumerStatefulWidget {
  const _CustomerPickerSheet();

  @override
  ConsumerState<_CustomerPickerSheet> createState() =>
      _CustomerPickerSheetState();
}

class _CustomerPickerSheetState extends ConsumerState<_CustomerPickerSheet> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<Customer> _filter(List<Customer> customers) {
    final String trimmed = _query.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return customers;
    }
    return customers.where((Customer customer) {
      final String name = customer.name.toLowerCase();
      final String phone = (customer.phone ?? '').toLowerCase();
      final String code = (customer.code ?? '').toLowerCase();
      return name.contains(trimmed) ||
          phone.contains(trimmed) ||
          code.contains(trimmed);
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AsyncValue<List<Customer>> customersAsync =
        ref.watch(customersProvider);

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (BuildContext context, ScrollController scrollController) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s4, AppSpacing.s16, AppSpacing.s8),
              child: Row(
                children: <Widget>[
                  Text(
                    L10n.current.chooseACustomer,
                    style: theme.textTheme.titleLarge,
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              child: TextField(
                controller: _controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: L10n.current.searchByNamePhoneOrCode,
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onChanged: (String value) =>
                    setState(() => _query = value),
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Expanded(
              child: customersAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (_, __) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.s24),
                    child: Text(
                      L10n.current.couldNotLoadTheCustomersTryAgain,
                      style: theme.textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                data: (List<Customer> customers) {
                  final List<Customer> filtered = _filter(customers);
                  if (filtered.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.s24),
                        child: Text(
                          _query.trim().isEmpty
                              ? L10n.current.noCustomersYet
                              : L10n.current.noCustomerMatchesThatSearch,
                          style: theme.textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    controller: scrollController,
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (BuildContext context, int index) {
                      final Customer customer = filtered[index];
                      return ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.person_outline),
                        ),
                        title: Text(
                          customer.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: customer.hasPhone
                            ? Text(phoneForDisplay(customer.phone))
                            : null,
                        trailing: CustomerBalanceChip(
                          balance: customer.balance,
                          dense: true,
                          withCurrency: false,
                        ),
                        onTap: () =>
                            Navigator.of(context).pop(customer),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}


/// Pushes the live balance of the attached customer into the cart.
///
/// The cart keeps a snapshot (`PosCart.customerBalance`) because the payment
/// dialog needs a number even when the customers list has not loaded. That
/// snapshot is refreshed here whenever the live list disagrees with it, which
/// is how a payment recorded somewhere else reaches an open POS.
void _syncLiveBalance(WidgetRef ref, PosCart cart) {
  final String? customerId = cart.customerId;
  if (customerId == null) {
    return;
  }

  final List<Customer>? customers = ref.watch(
    customersProvider.select(
      (AsyncValue<List<Customer>> value) => value.valueOrNull,
    ),
  );
  if (customers == null) {
    return;
  }

  for (final Customer customer in customers) {
    if (customer.id != customerId) {
      continue;
    }
    if ((customer.balance - cart.customerBalance).abs() <= 0.005) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(posCartProvider.notifier).updateCustomerBalance(customer.balance);
    });
    return;
  }
}
