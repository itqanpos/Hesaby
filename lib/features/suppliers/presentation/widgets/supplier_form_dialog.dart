// lib/features/suppliers/presentation/widgets/supplier_form_dialog.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../domain/entities/supplier.dart';
import '../../domain/repositories/supplier_repository.dart';
import '../providers/supplier_providers.dart';
import '../../../../app/theme/app_colors.dart';
import 'supplier_card_widgets.dart';
import 'supplier_support.dart';

// ============================================================================
// Supplier form dialog
// ============================================================================

class SupplierFormDialog extends ConsumerStatefulWidget {
  const SupplierFormDialog({this.existing});

  final Supplier? existing;

  @override
  ConsumerState<SupplierFormDialog> createState() =>
      SupplierFormDialogState();
}

class SupplierFormDialogState extends ConsumerState<SupplierFormDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _codeController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _addressController;
  late final TextEditingController _notesController;

  bool _isSubmitting = false;
  SupplierFailureType? _failureType;

  bool get _isEditMode => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final Supplier? existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _codeController = TextEditingController(text: existing?.code ?? '');
    _phoneController = TextEditingController(text: existing?.phone ?? '');
    _emailController = TextEditingController(text: existing?.email ?? '');
    _addressController = TextEditingController(text: existing?.address ?? '');
    _notesController = TextEditingController(text: existing?.notes ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _notesController.dispose();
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
    if (!isValid) return;

    setState(() => _isSubmitting = true);

    final SuppliersNotifier notifier = ref.read(suppliersProvider.notifier);
    final String name = _nameController.text.trim();
    final String? code = _emptyToNull(_codeController.text);
    final String? phone = _emptyToNull(_phoneController.text);
    final String? email = _emptyToNull(_emailController.text);
    final String? address = _emptyToNull(_addressController.text);
    final String? notes = _emptyToNull(_notesController.text);

    try {
      if (widget.existing == null) {
        await notifier.createSupplier(
          name: name,
          code: code,
          phone: phone,
          email: email,
          address: address,
          notes: notes,
        );
      } else {
        await notifier.updateSupplier(
          supplierId: widget.existing!.id,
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
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on SupplierException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failureType = error.type;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failureType = SupplierFailureType.unknown;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final SupplierFailureType? failure = _failureType;

    return AlertDialog(
      title: Text(_isEditMode ? 'تعديل مورد' : 'إضافة مورد'),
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
                  label: 'اسم المورد',
                  hint: 'مثال: شركة الأمل للتوريدات',
                  enabled: !_isSubmitting,
                  autofocus: true,
                  validator: _validateName,
                ),
                const SizedBox(height: AppSpacing.s12),
                AppTextField(
                  controller: _codeController,
                  label: 'الكود — اختياري',
                  hint: 'مثال: SUP-001',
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
                if (failure != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.s12),
                  SupplierFailureBanner(message: supplierFailureMessage(failure)),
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
    return error == null ? null : supplierValidationMessage(error);
  }

  String? _validateCode(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 64) {
      return 'الكود طويل جدًا (الحد الأقصى 64 حرفًا)';
    }
    return null;
  }

  String? _validatePhone(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 30) {
      return 'رقم الهاتف طويل جدًا (الحد الأقصى 30 حرفًا)';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final ValidationError? error = Validators.email(trimmed);
    return error == null ? null : supplierValidationMessage(error);
  }

  String? _validateAddress(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 500) {
      return 'العنوان طويل جدًا (الحد الأقصى 500 حرف)';
    }
    return null;
  }

  String? _validateNotes(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 2000) {
      return 'الملاحظات طويلة جدًا (الحد الأقصى 2000 حرف)';
    }
    return null;
  }
}
