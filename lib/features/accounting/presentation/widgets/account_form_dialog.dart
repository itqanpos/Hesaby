// lib/features/accounting/presentation/widgets/account_form_dialog.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../domain/entities/gl_account.dart';
import '../providers/accounting_providers.dart';

/// Opens the add/edit form. With [account] the form edits that account: its
/// name and whether it is still in use. Without it, a new account is added.
Future<void> showAccountFormDialog(
  BuildContext context,
  WidgetRef ref, {
  GlAccount? account,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext context) =>
        _AccountFormDialog(account: account),
  );
}

class _AccountFormDialog extends ConsumerStatefulWidget {
  const _AccountFormDialog({this.account});

  final GlAccount? account;

  @override
  ConsumerState<_AccountFormDialog> createState() => _AccountFormDialogState();
}

class _AccountFormDialogState extends ConsumerState<_AccountFormDialog> {
  late final TextEditingController _code =
      TextEditingController(text: widget.account?.code ?? '');
  late final TextEditingController _name =
      TextEditingController(text: widget.account?.name ?? '');
  late GlAccountKind _kind = widget.account?.kind ?? GlAccountKind.asset;
  late GlNormalSide _side =
      widget.account?.normalSide ?? GlNormalSide.debit;
  late bool _active = widget.account?.isActive ?? true;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.account?.id != null;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final String? companyId = ref.read(activeCompanyIdProvider);
    if (companyId == null) {
      setState(() => _error = 'مفيش شركة مختارة.');
      return;
    }
    if (_name.text.trim().isEmpty ||
        (!_isEdit && _code.text.trim().isEmpty)) {
      setState(() => _error = 'الكود والاسم مطلوبين.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final AccountingActions actions = AccountingActions(ref);
      if (_isEdit) {
        await actions.updateAccount(
          accountId: widget.account!.id!,
          name: _name.text.trim(),
          isActive: _active,
        );
      } else {
        await actions.createAccount(
          companyId: companyId,
          code: _code.text.trim(),
          name: _name.text.trim(),
          kind: _kind,
          normalSide: _side,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'تعديل حساب' : 'حساب جديد'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (!_isEdit)
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'الكود',
                  helperText: 'الكود مبيتغيرش بعد الإنشاء',
                ),
              ),
            if (!_isEdit) const SizedBox(height: AppSpacing.s12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'اسم الحساب'),
            ),
            if (!_isEdit) ...<Widget>[
              const SizedBox(height: AppSpacing.s12),
              DropdownButtonFormField<GlAccountKind>(
                value: _kind,
                decoration: const InputDecoration(labelText: 'النوع'),
                items: <DropdownMenuItem<GlAccountKind>>[
                  for (final GlAccountKind kind in GlAccountKind.values)
                    DropdownMenuItem<GlAccountKind>(
                      value: kind,
                      child: Text(glKindLabel(kind)),
                    ),
                ],
                onChanged: (GlAccountKind? value) {
                  if (value != null) {
                    setState(() => _kind = value);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.s12),
              DropdownButtonFormField<GlNormalSide>(
                value: _side,
                decoration: const InputDecoration(
                  labelText: 'طبيعة الحساب',
                  helperText: 'الحساب المقابل (زي خصم مسموح به) مدين',
                ),
                items: const <DropdownMenuItem<GlNormalSide>>[
                  DropdownMenuItem<GlNormalSide>(
                    value: GlNormalSide.debit,
                    child: Text('مدين'),
                  ),
                  DropdownMenuItem<GlNormalSide>(
                    value: GlNormalSide.credit,
                    child: Text('دائن'),
                  ),
                ],
                onChanged: (GlNormalSide? value) {
                  if (value != null) {
                    setState(() => _side = value);
                  }
                },
              ),
            ] else
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('الحساب مستخدم'),
                value: _active,
                onChanged: (bool value) => setState(() => _active = value),
              ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: AppSpacing.s12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '...' : 'حفظ'),
        ),
      ],
    );
  }
}
