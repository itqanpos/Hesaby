import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../core/errors/app_exception.dart';

import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../companies/domain/entities/company.dart';

import '../../data/models/admin_company_directory.dart';
import '../providers/admin_companies_directory_providers.dart';
import '../../../../core/utils/formatters.dart';

// ============================================================================
// Dialog
// ============================================================================

Future<void> showAdminCompanyPaymentsDialog({
  required BuildContext context,
  required Company company,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) =>
        _AdminCompanyPaymentsDialog(company: company),
  );
}

class _AdminCompanyPaymentsDialog extends ConsumerStatefulWidget {
  const _AdminCompanyPaymentsDialog({required this.company});

  final Company company;

  @override
  ConsumerState<_AdminCompanyPaymentsDialog> createState() =>
      _AdminCompanyPaymentsDialogState();
}

class _AdminCompanyPaymentsDialogState
    extends ConsumerState<_AdminCompanyPaymentsDialog> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  String _paymentMethod = 'cash';
  bool _isSaving = false;

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _addPayment() async {
    final double? amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء إدخال مبلغ صحيح.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      await ref
          .read(adminCompaniesDirectoryRepositoryProvider)
          .addPayment(
            companyId: widget.company.id,
            amount: amount,
            method: _paymentMethod,
            notes: _notesController.text.trim().isEmpty
                ? null
                : _notesController.text.trim(),
          );

      if (!mounted) return;
      _amountController.clear();
      _notesController.clear();

      // Refresh the list
      ref.invalidate(adminCompanyPaymentsProvider(widget.company.id));

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تسجيل الدفعة بنجاح.')),
      );
    } on AppException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AsyncValue<List<AdminCompanyPayment>> paymentsAsync =
        ref.watch(adminCompanyPaymentsProvider(widget.company.id));

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 700),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Header
              Row(
                children: <Widget>[
                  Icon(Icons.receipt_long, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'سجل المدفوعات - ${widget.company.name}',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(),

              // Add Payment Form
              Text(
                'تسجيل دفعة جديدة',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: AppTextField(
                      controller: _amountController,
                      label: 'المبلغ',
                      hint: '0.00',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _paymentMethod,
                      decoration: const InputDecoration(
                        labelText: 'طريقة الدفع',
                        border: OutlineInputBorder(),
                      ),
                      items: const <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(
                          value: 'cash',
                          child: Text('نقدي'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'card',
                          child: Text('بطاقة'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'bank',
                          child: Text('تحويل بنكي'),
                        ),
                      ],
                      onChanged: (String? v) =>
                          setState(() => _paymentMethod = v ?? 'cash'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AppTextField(
                controller: _notesController,
                label: 'ملاحظات (اختياري)',
                hint: 'مثال: تجديد سنوي',
              ),
              const SizedBox(height: 8),
              AppButton(
                label: 'إضافة الدفعة',
                icon: Icons.add,
                expanded: true,
                isLoading: _isSaving,
                onPressed: _isSaving ? null : _addPayment,
              ),

              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),

              // History List
              Text(
                'الدفعات السابقة',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: paymentsAsync.when(
                  loading: () => const AppLoader(),
                  error: (Object error, StackTrace _) => Center(
                    child: Text(
                      error is AppException
                          ? error.message
                          : 'تعذّر تحميل سجل المدفوعات.',
                    ),
                  ),
                  data: (List<AdminCompanyPayment> payments) {
                    if (payments.isEmpty) {
                      return const Center(child: Text('لا توجد دفعات سابقة.'));
                    }
                    return ListView.separated(
                      itemCount: payments.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (BuildContext context, int index) {
                        final AdminCompanyPayment payment = payments[index];
                        final String? notes = payment.notes;

                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: scheme.primaryContainer,
                            child: Icon(
                              Icons.attach_money,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          title: Text(
                            NumberFormat.currency(
                              locale: 'ar_EG',
                              symbol: '${AppFormatters.currencySymbol}',
                              decimalDigits: 2,
                            ).format(payment.amount),
                            style:
                                const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${DateFormat('yyyy/MM/dd - hh:mm a').format(payment.createdAt)}\n'
                            'طريقة الدفع: ${payment.methodLabel}'
                            '${notes != null ? '\n$notes' : ''}',
                          ),
                          isThreeLine: true,
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}
