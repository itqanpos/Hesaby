// lib/features/visits/presentation/widgets/add_to_plan_sheet.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/customer_balance_chip.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../sales/domain/entities/sale_entities.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../data/repositories/visits_repository.dart';
import '../providers/visits_providers.dart';

/// شيت اختيار عميل لإضافته لخطة مندوب في يوم.
Future<void> showAddToPlanSheet(
  BuildContext context, {
  required String salesRepId,
  required String salesRepName,
  required DateTime day,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext sheetContext) => _AddToPlanSheet(
      salesRepId: salesRepId,
      salesRepName: salesRepName,
      day: day,
    ),
  );
}

class _AddToPlanSheet extends ConsumerStatefulWidget {
  const _AddToPlanSheet({
    required this.salesRepId,
    required this.salesRepName,
    required this.day,
  });

  final String salesRepId;
  final String salesRepName;
  final DateTime day;

  @override
  ConsumerState<_AddToPlanSheet> createState() => _AddToPlanSheetState();
}

class _AddToPlanSheetState extends ConsumerState<_AddToPlanSheet>
    with SheetErrorHost<_AddToPlanSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  String? _busyCustomerId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _add(Customer customer) async {
    final String? companyId = ref.read(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    if (companyId == null) return;

    setState(() => _busyCustomerId = customer.id);
    try {
      await ref.read(visitsRepositoryProvider).addToPlan(
            companyId: companyId,
            salesRepId: widget.salesRepId,
            customerId: customer.id,
            day: widget.day,
          );
      if (!mounted) return;
      ref.invalidate(visitsPlanProvider);
      ref.invalidate(visitsWeekProvider);
      ref.invalidate(visitsWeekPlanProvider);
      ref.invalidate(visitsFollowupsProvider);
      // البانر بيتعرض على الصفحة اللي تحت الشيت، والشيت بيقفل.
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      final ColorScheme scheme = Theme.of(context).colorScheme;
      Navigator.of(context).pop();
      showAppMessageWith(
        messenger,
        scheme,
        '${customer.name} اتضاف لخطة ${widget.salesRepName}',
      );
    } on VisitsException catch (error) {
      if (!mounted) return;
      setState(() => _busyCustomerId = null);
      // الشيت لسه مفتوح (الاختيار فشل): البانر بتاع الصفحة بيبقى وراه.
      showSheetError(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AsyncValue<List<Customer>> customersAsync =
        ref.watch(customersProvider);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.4,
      builder: (BuildContext context, ScrollController controller) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: AppSpacing.s8),
              buildSheetError(),
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
              Text(
                'أضف عميل لخطة ${widget.salesRepName}',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.s8),
              AppTextField(
                controller: _search,
                hint: 'ابحث باسم العميل أو الهاتف',
                prefixIcon: Icons.search,
                onChanged: (String value) => setState(() => _query = value),
              ),
              const SizedBox(height: AppSpacing.s8),
              Expanded(
                child: customersAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (Object error, StackTrace _) => Center(
                    child: Text(
                      'تعذّر تحميل العملاء',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  data: (List<Customer> customers) {
                    final String query = _query.trim().toLowerCase();
                    final List<Customer> filtered = customers.where((Customer c) {
                      if (!c.isActive) return false;
                      if (query.isEmpty) return true;
                      return c.name.toLowerCase().contains(query) ||
                          (c.phone ?? '').toLowerCase().contains(query);
                    }).toList();

                    if (filtered.isEmpty) {
                      return const Center(child: Text('لا نتائج'));
                    }

                    return ListView.separated(
                      controller: controller,
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: AppSpacing.s12),
                      itemBuilder: (BuildContext context, int index) {
                        final Customer customer = filtered[index];
                        final bool busy = _busyCustomerId == customer.id;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(customer.name),
                          subtitle: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: CustomerBalanceChip(
                              balance: customer.balance,
                              dense: true,
                            ),
                          ),
                          trailing: busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.add_circle_outline),
                          onTap: busy ? null : () => _add(customer),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
