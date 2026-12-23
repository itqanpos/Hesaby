// lib/features/sales/presentation/widgets/customer_credit_filter_chips.dart
//
// فلتر الائتمان في قايمة العملاء — بيستخدمه الموبايل والديسكتوب عشان
// الشكل والسلوك يبقوا واحد في النسختين.

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/sale_entities.dart';

/// فلتر الائتمان — نفس الترتيب اللي في المعاينة المعتمدة.
enum CustomerCreditFilter {
  all('الكل'),
  over('عدّوا الحد'),
  near('قرّبوا من الحد');

  const CustomerCreditFilter(this.arabicLabel);

  final String arabicLabel;

  /// هل العميل داخل الفلتر ده؟
  bool matches(Customer customer) {
    switch (this) {
      case CustomerCreditFilter.all:
        return true;
      case CustomerCreditFilter.over:
        return customer.isOverCreditLimit;
      case CustomerCreditFilter.near:
        return customer.isNearCreditLimit;
    }
  }
}

/// عدد العملاء في كل فلتر، للعرض جنب الاسم.
Map<CustomerCreditFilter, int> customerCreditFilterCounts(
  List<Customer> customers,
) {
  return <CustomerCreditFilter, int>{
    for (final CustomerCreditFilter filter in CustomerCreditFilter.values)
      filter: customers.where(filter.matches).length,
  };
}

/// هل فيه عميل واحد على الأقل ليه حد ائتمان؟ لو لأ، الفلتر مالوش لازمة.
bool hasAnyCreditLimit(List<Customer> customers) =>
    customers.any((Customer c) => c.hasCreditLimit);

class CustomerCreditFilterChips extends StatelessWidget {
  const CustomerCreditFilterChips({
    required this.selected,
    required this.customers,
    required this.onSelect,
    super.key,
  });

  final CustomerCreditFilter selected;

  /// القايمة قبل فلتر الائتمان — منها بتتحسب الأعداد.
  final List<Customer> customers;

  final void Function(CustomerCreditFilter) onSelect;

  @override
  Widget build(BuildContext context) {
    final Map<CustomerCreditFilter, int> counts =
        customerCreditFilterCounts(customers);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (final CustomerCreditFilter value in CustomerCreditFilter.values)
            ...<Widget>[
              FilterChip(
                label: Text('${value.arabicLabel} (${counts[value] ?? 0})'),
                selected: selected == value,
                showCheckmark: false,
                onSelected: (_) => onSelect(value),
              ),
              if (value != CustomerCreditFilter.values.last)
                const SizedBox(width: AppSpacing.s6),
            ],
        ],
      ),
    );
  }
}
