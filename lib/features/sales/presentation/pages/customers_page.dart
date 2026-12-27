// lib/features/sales/presentation/pages/customers_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';

import '../../../../core/utils/validators.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../core/services/device_location.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../widgets/customer_location_fields.dart';
import '../widgets/customer_credit_filter_chips.dart';
import '../../../../shared/widgets/customer_balance_chip.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/repositories/sales_repository.dart';
import '../providers/sales_providers.dart';
import 'customers_desktop_view.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/row_actions.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/utils/server_error_message.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../../shared/widgets/role_gate.dart';

/// Customer management page.
class CustomersPage extends ConsumerStatefulWidget {
  const CustomersPage({super.key});

  @override
  ConsumerState<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends ConsumerState<CustomersPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  /// فلتر الائتمان في قايمة العملاء. مالوش لازمة لو مفيش عميل واحد
  /// ليه حد ائتمان، عشان ما نضيفش زحمة على اللي مش بيستخدم الميزة.
  CustomerCreditFilter _creditFilter = CustomerCreditFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Customer>> customersAsync =
        ref.watch(customersProvider);

    final bool desktop = isDeskLayout(context);
    // توزيع العملاء على المناديب لنفس جمهور صفحة الفريق — الكاشير ما يشوفهاش.
    final CompanyMember? member =
        ref.watch(currentMemberProvider).valueOrNull;
    final bool canAssign =
        member != null && teamPageRoles.contains(member.role);

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor: desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: const Text('العملاء'),
      ),
      pageActions: <PageAction>[
        if (canAssign)
          PageAction(
            icon: Icons.person_add_alt,
            label: 'توزيع على مندوب',
            onSelected: () =>
                context.goNamed(AppRouter.customerAssignmentName),
          ),
      ],
      body: PullToRefresh(
        onRefresh: () async {
          ref.invalidate(customersProvider);
          await ref.read(customersProvider.future);
        },
        child: customersAsync.when(
        loading: () => const AppLoader(),
        error: (Object error, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل العملاء',
          message: _errorMessage(error),
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.invalidate(customersProvider),
        ),
        data: (List<Customer> customers) {
          final List<Customer> filtered =
              _filter(customers, _searchQuery, _creditFilter);

          // الديسكتوب: نفس البحث ونفس الأزرار، بس جدول كثيف ولوحة تفاصيل.
          if (desktop) {
            return CustomersDesktopView(
              customers: filtered,
              allCount: customers.length,
              creditFilter: _creditFilter,
              creditFilterCustomers: customers,
              onCreditFilterChanged: (CustomerCreditFilter value) =>
                  setState(() => _creditFilter = value),
              searchController: _searchController,
              onSearchChanged: (String value) =>
                  setState(() => _searchQuery = value),
              onRefresh: () async {
                ref.invalidate(customersProvider);
                await ref.read(customersProvider.future);
              },
              onAssign: canAssign
                  ? () => context.goNamed(AppRouter.customerAssignmentName)
                  : null,
              onAdd: () => _openCustomerForm(context),
              onEdit: (Customer customer) =>
                  _openCustomerForm(context, existing: customer),
              onStatement: (Customer customer) =>
                  _openStatement(context, customer),
              onToggleActive: (Customer customer) =>
                  _toggleActive(context, customer),
              onDelete: (Customer customer) => _confirmDelete(context, customer),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s8, bottom: AppSpacing.s12),
                child: AppTextField(
                  controller: _searchController,
                  hint: 'ابحث بالاسم أو الكود أو الهاتف',
                  prefixIcon: Icons.search,
                  onChanged: (String value) {
                    setState(() => _searchQuery = value);
                  },
                ),
              ),
              // فلتر الائتمان: بيظهر بس لو فيه عميل واحد على الأقل ليه حد.
              if (hasAnyCreditLimit(customers))
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s12),
                  child: CustomerCreditFilterChips(
                    selected: _creditFilter,
                    customers: customers,
                    onSelect: (CustomerCreditFilter value) =>
                        setState(() => _creditFilter = value),
                  ),
                ),
              // صف الفلتر: الإضافة الأساسية فوق القايمة. بتختفي لما القايمة
              // تفضى — الحالة الفاضية عندها زرارها.
              if (customers.isNotEmpty)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppButton(
                    label: 'إضافة عميل',
                    icon: Icons.add,
                    onPressed: () => _openCustomerForm(context),
                  ),
                ),
              Expanded(
                child: customers.isEmpty
                    ? AppEmptyView(
                        icon: Icons.people_outline,
                        title: 'لا يوجد عملاء',
                        message:
                            'ابدأ بإضافة أول عميل للشركة (مَن نبيع له).',
                        action: AppButton(
                          label: 'إضافة عميل',
                          icon: Icons.add,
                          onPressed: () => _openCustomerForm(context),
                        ),
                      )
                    : filtered.isEmpty
                        ? const AppEmptyView(
                            icon: Icons.search_off_outlined,
                            title: 'لا نتائج',
                            message: 'لم يُطابق أي عميل كلمة البحث.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: AppSpacing.s24),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: AppSpacing.s8),
                            itemBuilder:
                                (BuildContext context, int index) {
                              final Customer customer = filtered[index];
                              return CustomerCard(
                                customer: customer,
                                onStatement: () =>
                                    _openStatement(context, customer),
                                onEdit: () => _openCustomerForm(
                                  context,
                                  existing: customer,
                                ),
                                onToggleActive: () =>
                                    _toggleActive(context, customer),
                                onDelete: () =>
                                    _confirmDelete(context, customer),
                              );
                            },
                          ),
              ),
            ],
          );
        },
      ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Search
  // ---------------------------------------------------------------------------

  List<Customer> _filter(
    List<Customer> customers,
    String query, [
    CustomerCreditFilter creditFilter = CustomerCreditFilter.all,
  ]) {
    final String trimmed = query.trim().toLowerCase();
    return customers.where((Customer customer) {
      if (!creditFilter.matches(customer)) {
        return false;
      }
      if (trimmed.isEmpty) {
        return true;
      }
      final String name = customer.name.toLowerCase();
      final String code = (customer.code ?? '').toLowerCase();
      final String phone = (customer.phone ?? '').toLowerCase();
      return name.contains(trimmed) ||
          code.contains(trimmed) ||
          phone.contains(trimmed);
    }).toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _openStatement(
    BuildContext context,
    Customer customer,
  ) async {
    // كشف الحساب راوت حقيقي: المسار بيتغيّر والتحديث بيفضل على نفس العميل.
    context.goNamed(
      AppRouter.customerStatementName,
      pathParameters: <String, String>{'id': customer.id},
    );
  }

  Future<void> _openCustomerForm(
    BuildContext context, {
    Customer? existing,
  }) async {
    final bool? saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => _CustomerFormDialog(
        existing: existing,
        resolveCurrentLocation: currentDeviceLocation,
      ),
    );

    if (!context.mounted || saved != true) {
      return;
    }

    showAppMessage(context, existing == null ? 'تم إضافة العميل' : 'تم تحديث العميل');
  }

  Future<void> _toggleActive(
    BuildContext context,
    Customer customer,
  ) async {
    try {
      final bool newState = !customer.isActive;
      await ref.read(customersProvider.notifier).updateCustomer(
            customerId: customer.id,
            isActive: newState,
          );
    } on CustomerException catch (error) {
      if (!context.mounted) return;
      _showError(context, error);
      return;
    }
    // التعديل اتسجل: الرسالة بره الـtry.
    if (!context.mounted) return;
    showAppMessage(context, newState ? 'تم تفعيل العميل' : 'تم تعطيل العميل');
  }

  Future<void> _confirmDelete(
    BuildContext context,
    Customer customer,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('حذف العميل'),
        content: Text(
          'هل تريد حذف "${customer.name}"؟ لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: <Widget>[
          AppButton(
            label: 'إلغاء',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'حذف',
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    try {
      await ref.read(customersProvider.notifier).deleteCustomer(customer.id);
    } on CustomerException catch (error) {
      if (!context.mounted) {
        return;
      }
      _showError(context, error);
      return;
    }
    // العميل اتحذف: الرسالة بره الـtry.
    if (!context.mounted) return;
    showAppMessage(context, 'تم حذف العميل');
  }
}

// -----------------------------------------------------------------------------
// Customer card
// -----------------------------------------------------------------------------

class CustomerCard extends StatelessWidget {
  const CustomerCard({
    required this.customer,
    required this.onStatement,
    required this.onEdit,
    required this.onToggleActive,
    required this.onDelete,
  });

  final Customer customer;
  final VoidCallback onStatement;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isActive = customer.isActive;
    final String? code = customer.code;
    final String? phone = customer.phone;
    final String? email = customer.email;

    final List<String> meta = <String>[];
    if (code != null && code.isNotEmpty) {
      meta.add('كود: $code');
    }
    if (phone != null && phone.isNotEmpty) {
      meta.add(phone);
    } else if (email != null && email.isNotEmpty) {
      meta.add(email);
    }

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onStatement,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s12),
          child: Row(
            children: <Widget>[
              CircleAvatar(
                backgroundColor: isActive
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerHighest,
                foregroundColor: isActive
                    ? scheme.onPrimaryContainer
                    : scheme.onSurfaceVariant,
                child: const Icon(Icons.person_outline),
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            customer.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: isActive ? null : scheme.onSurfaceVariant,
                              decoration: isActive
                                  ? null
                                  : TextDecoration.lineThrough,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!isActive)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.s8,
                              vertical: AppSpacing.s2,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.errorContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'معطّل',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onErrorContainer,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      meta.isEmpty ? 'لا توجد بيانات اتصال' : meta.join(' · '),
                      style: theme.textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                    // ✅ عرض الرصيد هنا
                    const SizedBox(height: AppSpacing.s6),
                    CustomerBalanceChip(
                      balance: customer.balance,
                      creditLimit: customer.creditLimit,
                      dense: true,
                    ),
                  ],
                ),
              ),
              
              RowActionsButton(
                actions: <PageAction>[
                  PageAction(
                    icon: Icons.receipt_long_outlined,
                    label: 'كشف حساب',
                    onSelected: onStatement,
                  ),
                  PageAction(
                    icon: Icons.edit_outlined,
                    label: 'تعديل',
                    onSelected: onEdit,
                  ),
                  PageAction(
                    icon: isActive ? Icons.block : Icons.check_circle_outline,
                    label: isActive ? 'تعطيل' : 'تفعيل',
                    onSelected: onToggleActive,
                  ),
                  PageAction(
                    icon: Icons.delete_outline,
                    label: 'حذف',
                    isDestructive: true,
                    onSelected: onDelete,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Form dialog
// -----------------------------------------------------------------------------

class _CustomerFormDialog extends ConsumerStatefulWidget {
  const _CustomerFormDialog({this.existing, this.resolveCurrentLocation});

  final Customer? existing;

  /// مصدر الموقع — بيتحدد من برّه (الجهاز/المتصفح)، وقابل للاستبدال في التست.
  final LocationResolver? resolveCurrentLocation;

  @override
  ConsumerState<_CustomerFormDialog> createState() =>
      _CustomerFormDialogState();
}

class _CustomerFormDialogState extends ConsumerState<_CustomerFormDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _codeController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _addressController;
  late final TextEditingController _notesController;
  late final TextEditingController _creditLimitController;
  late final TextEditingController _latitudeController;
  late final TextEditingController _longitudeController;

  bool _isSubmitting = false;
  CustomerFailureType? _failureType;

  bool get _isEditMode => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final Customer? existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _codeController = TextEditingController(text: existing?.code ?? '');
    _phoneController = TextEditingController(text: existing?.phone ?? '');
    _emailController = TextEditingController(text: existing?.email ?? '');
    _addressController = TextEditingController(text: existing?.address ?? '');
    _notesController = TextEditingController(text: existing?.notes ?? '');
    // فاضي = مفيش حد. مش صفر.
    _creditLimitController = TextEditingController(
      text: existing?.creditLimit == null
          ? ''
          : AppFormatters.moneyPlain(existing!.creditLimit!),
    );
    _latitudeController = TextEditingController();
    _longitudeController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _notesController.dispose();
    _creditLimitController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    super.dispose();
  }

  static String? _emptyToNull(String value) {
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (_failureType != null) {
      setState(() => _failureType = null);
    }

    final bool isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) {
      return;
    }

    setState(() => _isSubmitting = true);

    final CustomersNotifier notifier = ref.read(customersProvider.notifier);
    final String name = _nameController.text.trim();
    final String? code = _emptyToNull(_codeController.text);
    final String? phone = _emptyToNull(_phoneController.text);
    final String? email = _emptyToNull(_emailController.text);
    final String? address = _emptyToNull(_addressController.text);
    final String? notes = _emptyToNull(_notesController.text);
    // حد الائتمان: فاضي = مفيش حد (null)، مش صفر.
    final double? creditLimit =
        double.tryParse(_creditLimitController.text.replaceAll(',', '').trim());
    // الإحداثيات لازم تبقى زوج: واحد لوحده مش موقع. وفاضي = مسح الموقع.
    final double? latitude = double.tryParse(_latitudeController.text.trim());
    final double? longitude = double.tryParse(_longitudeController.text.trim());
    final bool hasLocation = latitude != null && longitude != null;

    try {
      if (widget.existing == null) {
        await notifier.createCustomer(
          name: name,
          code: code,
          phone: phone,
          email: email,
          address: address,
          notes: notes,
          latitude: hasLocation ? latitude : null,
          longitude: hasLocation ? longitude : null,
          creditLimit: creditLimit,
        );
      } else {
        await notifier.updateCustomer(
          customerId: widget.existing!.id,
          name: name,
          code: code,
          clearCode: code == null,
          phone: phone,
          clearPhone: phone == null,
          email: email,
          clearEmail: email == null,
          address: address,
          clearAddress: address == null,
          notes: notes,
          clearNotes: notes == null,
          latitude: hasLocation ? latitude : null,
          longitude: hasLocation ? longitude : null,
          clearLocation: !hasLocation,
          creditLimit: creditLimit,
          clearCreditLimit: creditLimit == null,
        );
      }

      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on CustomerException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSubmitting = false;
        _failureType = error.type;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSubmitting = false;
        _failureType = CustomerFailureType.unknown;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final CustomerFailureType? failure = _failureType;

    return AlertDialog(
      title: Text(_isEditMode ? 'تعديل عميل' : 'إضافة عميل'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AppTextField(
                  controller: _nameController,
                  label: 'اسم العميل',
                  hint: 'مثال: أحمد محمد',
                  enabled: !_isSubmitting,
                  autofocus: true,
                  validator: _validateName,
                ),
                const SizedBox(height: AppSpacing.s12),
                AppTextField(
                  controller: _codeController,
                  label: 'الكود — اختياري',
                  hint: 'مثال: CUST-001',
                  enabled: !_isSubmitting,
                  validator: _validateCode,
                ),
                const SizedBox(height: AppSpacing.s12),
                AppTextField(
                  controller: _phoneController,
                  label: 'الهاتف — اختياري',
                  hint: 'مثال: 01012345678',
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.phone,
                  validator: _validatePhone,
                ),
                const SizedBox(height: AppSpacing.s12),
                AppTextField(
                  controller: _emailController,
                  label: 'البريد الإلكتروني — اختياري',
                  hint: 'example@domain.com',
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.emailAddress,
                  validator: _validateEmail,
                ),
                const SizedBox(height: AppSpacing.s12),
                AppTextField(
                  controller: _addressController,
                  label: 'العنوان — اختياري',
                  enabled: !_isSubmitting,
                  maxLines: 2,
                  validator: _validateAddress,
                ),
                const SizedBox(height: AppSpacing.s12),
                AppTextField(
                  controller: _notesController,
                  label: 'ملاحظات — اختياري',
                  enabled: !_isSubmitting,
                  maxLines: 3,
                  validator: _validateNotes,
                ),
                const SizedBox(height: AppSpacing.s12),
                AppTextField(
                  controller: _creditLimitController,
                  label: 'حد الائتمان — اختياري',
                  hint: 'سيبه فاضي = مفيش حد',
                  enabled: !_isSubmitting,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  validator: _validateCreditLimit,
                ),
                const SizedBox(height: AppSpacing.s4),
                const Text(
                  'لو الرصيد عدّى الحد، الكاشير بياخد تحذير في نقطة البيع — '
                  'البيع مش بيتقفل.',
                  style: TextStyle(
                    fontSize: AppFontSize.f11,
                    height: 1.5,
                    color: AppColors.meta,
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),
                CustomerLocationFields(
                  latitudeController: _latitudeController,
                  longitudeController: _longitudeController,
                  enabled: !_isSubmitting,
                  resolveCurrentLocation: widget.resolveCurrentLocation,
                ),
                if (failure != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.s12),
                  _FailureBanner(message: _failureMessage(failure)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed:
              _isSubmitting ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          label: _isEditMode ? 'حفظ' : 'إضافة',
          isLoading: _isSubmitting,
          onPressed: _isSubmitting ? null : _submit,
        ),
      ],
      backgroundColor: theme.colorScheme.surface,
      scrollable: false,
    );
  }

  // ---------------------------------------------------------------------------
  // Validators
  // ---------------------------------------------------------------------------

  String? _validateName(String? value) {
    final ValidationError? error = Validators.firstError(<ValidationError?>[
      Validators.required(value),
      Validators.minLength(value, 1),
      Validators.maxLength(value, 200),
    ]);
    return error == null ? null : _validationMessage(error);
  }

  String? _validateCode(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.length > 64) {
      return 'الكود طويل جدًا (الحد الأقصى 64 حرفًا)';
    }
    return null;
  }

  String? _validatePhone(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.length > 30) {
      return 'رقم الهاتف طويل جدًا (الحد الأقصى 30 حرفًا)';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    final ValidationError? error = Validators.email(trimmed);
    return error == null ? null : _validationMessage(error);
  }

  String? _validateAddress(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.length > 500) {
      return 'العنوان طويل جدًا (الحد الأقصى 500 حرف)';
    }
    return null;
  }

  /// فاضي مسموح (مفيش حد). لو فيه رقم لازم يبقى رقم صحيح موجب.
  String? _validateCreditLimit(String? value) {
    final String raw = (value ?? '').replaceAll(',', '').trim();
    if (raw.isEmpty) return null;
    final double? parsed = double.tryParse(raw);
    if (parsed == null) return 'اكتب رقم صح';
    if (parsed <= 0) return 'الحد لازم يكون أكبر من صفر — أو سيبه فاضي';
    if (parsed > 999999999) return 'الرقم كبير جدًا';
    return null;
  }

  String? _validateNotes(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.length > 2000) {
      return 'الملاحظات طويلة جدًا (الحد الأقصى 2000 حرف)';
    }
    return null;
  }
}

// -----------------------------------------------------------------------------
// Inline error banner
// -----------------------------------------------------------------------------

class _FailureBanner extends StatelessWidget {
  const _FailureBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.error.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14, vertical: AppSpacing.s12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.error_outline,
              color: scheme.onErrorContainer,
              size: 20,
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Localization helpers
// -----------------------------------------------------------------------------

void _showError(BuildContext context, CustomerException error) {
  showAppError(context, _failureMessage(error.type));
}

String _errorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is CustomerException) {
    return _failureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String _failureMessage(CustomerFailureType type) {
  switch (type) {
    case CustomerFailureType.network:
      return 'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.';
    case CustomerFailureType.unauthorized:
      return 'انتهت صلاحية الجلسة أو لا تملك صلاحية. يرجى تسجيل الدخول مجددًا.';
    case CustomerFailureType.notFound:
      return 'العميل المطلوب غير موجود أو تم حذفه.';
    case CustomerFailureType.nameConflict:
      return 'يوجد عميل آخر بنفس الاسم في هذه الشركة.';
    case CustomerFailureType.codeConflict:
      return 'يوجد عميل آخر بنفس الكود في هذه الشركة.';
    case CustomerFailureType.phoneConflict:
      return 'يوجد عميل آخر بنفس رقم الهاتف في هذه الشركة.';
    case CustomerFailureType.inUse:
      return 'لا يمكن حذف العميل لوجود فواتير مرتبطة به. يمكنك تعطيله بدلًا من ذلك.';
    case CustomerFailureType.invalidAmount:
      return 'المبلغ غير صالح. يجب أن يكون أكبر من صفر.';
    case CustomerFailureType.insufficientBalance:
      return 'الرصيد غير كافٍ لإتمام العملية.';
    case CustomerFailureType.invalidResponse:
      return 'تعذّر قراءة بيانات العملاء. يرجى المحاولة لاحقًا.';
    case CustomerFailureType.serverBusy:
      return 'الخادم مشغول الآن. انتظر لحظة ثم أعد المحاولة.';
    case CustomerFailureType.shiftRequired:
      return 'لا يمكن تسجيل الحركة بدون وردية مفتوحة. افتح وردية ثم أعد المحاولة.';
    case CustomerFailureType.unknown:
      return 'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.';
  }
}

String _validationMessage(ValidationError error) => switch (error) {
      ValidationError.required => 'هذا الحقل مطلوب',
      ValidationError.invalidEmail => 'صيغة البريد الإلكتروني غير صحيحة',
      ValidationError.invalidPhone => 'صيغة رقم الهاتف غير صحيحة',
      ValidationError.tooShort => 'القيمة قصيرة جدًا',
      ValidationError.tooLong => 'القيمة طويلة جدًا',
      ValidationError.invalidNumber => 'يجب إدخال رقم صحيح',
      ValidationError.mustBePositive => 'يجب أن تكون القيمة موجبة',
    };
