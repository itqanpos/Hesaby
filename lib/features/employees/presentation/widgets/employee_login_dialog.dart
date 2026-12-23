// lib/features/employees/presentation/widgets/employee_login_dialog.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/employee.dart';
import '../../domain/repositories/employee_repository.dart';
import '../providers/employee_providers.dart';
import 'employee_support.dart';

// ============================================================================
// Create login dialog
// ============================================================================

Future<bool?> showCreateLoginDialog({
  required BuildContext context,
  required Employee employee,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext _) => EmployeeLoginDialog(employee: employee),
  );
}

class EmployeeLoginDialog extends ConsumerStatefulWidget {
  const EmployeeLoginDialog({required this.employee});

  final Employee employee;

  @override
  ConsumerState<EmployeeLoginDialog> createState() =>
      EmployeeLoginDialogState();
}

class EmployeeLoginDialogState extends ConsumerState<EmployeeLoginDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  String _role = 'cashier';
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  EmployeeFailureType? _failure;

  @override
  void initState() {
    super.initState();
    final String suggested = widget.employee.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .first
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (suggested.length >= 3) {
      _codeController.text = suggested;
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_failure != null) setState(() => _failure = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);

    try {
      await ref.read(employeesProvider.notifier).createLogin(
            employeeId: widget.employee.id,
            loginCode: _codeController.text.trim(),
            password: _passwordController.text,
            role: _role,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on EmployeeException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failure = e.type;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failure = EmployeeFailureType.unknown;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(Icons.vpn_key_outlined, color: scheme.primary),
          const SizedBox(width: AppSpacing.s8),
          const Expanded(child: Text('إنشاء حساب دخول')),
        ],
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                widget.employee.fullName,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: AppSpacing.s16),
              TextFormField(
                controller: _codeController,
                enabled: !_isSubmitting,
                textInputAction: TextInputAction.next,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'كود الدخول',
                  hintText: 'ahmed01',
                  helperText:
                      '3-30 حرف (a-z، 0-9، _، -). سيُخزَّن بحروف صغيرة.',
                  border: OutlineInputBorder(),
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(
                    RegExp(r'[a-zA-Z0-9_-]'),
                  ),
                ],
                validator: (String? v) {
                  final String t = (v ?? '').trim();
                  if (t.isEmpty) return 'الرجاء إدخال كود';
                  if (t.length < 3 || t.length > 30) {
                    return '3-30 حرف';
                  }
                  final RegExp pattern = RegExp(r'^[a-zA-Z0-9_-]+$');
                  if (!pattern.hasMatch(t)) return 'حروف وأرقام فقط';
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.s12),
              TextFormField(
                controller: _passwordController,
                enabled: !_isSubmitting,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'كلمة السر',
                  hintText: '6 أحرف على الأقل',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: _isSubmitting
                        ? null
                        : () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (String? v) {
                  final String t = v ?? '';
                  if (t.length < 6) return '6 أحرف على الأقل';
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.s16),
              Text(
                'الدور',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: 'cashier',
                    label: Text('كاشير'),
                  ),
                  ButtonSegment<String>(
                    value: 'admin',
                    label: Text('مدير عام'),
                  ),
                  ButtonSegment<String>(
                    value: 'inventory_clerk',
                    label: Text('أمين مخزن'),
                  ),
                  ButtonSegment<String>(
                    value: 'manager',
                    label: Text('مدير'),
                  ),
                ],
                selected: <String>{_role},
                onSelectionChanged: _isSubmitting
                    ? null
                    : (Set<String> s) => setState(() => _role = s.first),
              ),
              if (_failure != null) ...<Widget>[
                const SizedBox(height: AppSpacing.s12),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.error_outline,
                          color: scheme.onErrorContainer,
                        ),
                        const SizedBox(width: AppSpacing.s8),
                        Expanded(
                          child: Text(
                            employeeFailureMessage(_failure!),
                            style: TextStyle(
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed:
              _isSubmitting ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: 'إنشاء',
          icon: Icons.check_circle_outline,
          isLoading: _isSubmitting,
          onPressed: _isSubmitting ? null : _submit,
        ),
      ],
    );
  }
}
