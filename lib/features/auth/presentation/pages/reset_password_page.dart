// lib/features/auth/presentation/pages/reset_password_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../domain/repositories/auth_repository.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_scaffold.dart';

/// شاشة «كلمة مرور جديدة».
///
/// بتتفتح لما المستخدم يفتح لينك إعادة التعيين اللي وصله على الإيميل: اللينك
/// بيعمل جلسة استرجاع، والراوتر بيوديه هنا قبل أي شاشة تانية. بعد ما يحفظ،
/// بيفضل داخل عادي ويكمّل على الرئيسية.
class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key});

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();

  bool _obscure = true;
  bool _isSubmitting = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    final AuthFailureType? failure = await ref
        .read(authProvider.notifier)
        .completePasswordReset(newPassword: _passwordController.text);

    if (!mounted) return;

    if (failure == null) {
      context.go(AppRouter.homePath);
      return;
    }

    setState(() {
      _isSubmitting = false;
      _error = _failureMessage(failure);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: AuthCard(
        children: <Widget>[
          const AuthScreenHeader(
            title: 'كلمة مرور جديدة',
            subtitle: 'اكتب كلمة المرور الجديدة مرتين لحفظها.',
          ),
          const SizedBox(height: AppSpacing.s24),
          Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AppTextField(
                  controller: _passwordController,
                  label: 'كلمة المرور الجديدة',
                  hint: '••••••••',
                  obscureText: _obscure,
                  textInputAction: TextInputAction.next,
                  prefixIcon: Icons.lock_outline,
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    tooltip:
                        _obscure ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                  ),
                  enabled: !_isSubmitting,
                  validator: _validatePassword,
                ),
                const SizedBox(height: AppSpacing.s16),
                AppTextField(
                  controller: _confirmController,
                  label: 'تأكيد كلمة المرور',
                  hint: '••••••••',
                  obscureText: _obscure,
                  textInputAction: TextInputAction.done,
                  prefixIcon: Icons.lock_reset,
                  enabled: !_isSubmitting,
                  validator: _validateConfirm,
                  onSubmitted: (_) => _isSubmitting ? null : _submit(),
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.s16),
                  AuthErrorBanner(message: _error!),
                ],
                const SizedBox(height: AppSpacing.s28),
                AppButton(
                  label: 'حفظ كلمة المرور',
                  icon: Icons.check,
                  expanded: true,
                  size: AppButtonSize.large,
                  isLoading: _isSubmitting,
                  onPressed: _isSubmitting ? null : _submit,
                ),
                const SizedBox(height: AppSpacing.s12),
                AuthFooterLink(
                  question: 'مش عايز تغيّرها دلوقتي؟',
                  actionLabel: 'رجوع لتسجيل الدخول',
                  onPressed: () => context.go(AppRouter.loginPath),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String? _validatePassword(String? value) {
    final String password = value ?? '';
    if (password.isEmpty) return 'هذا الحقل مطلوب';
    if (password.length < 6) return 'كلمة المرور 6 أحرف على الأقل';
    return null;
  }

  String? _validateConfirm(String? value) {
    if ((value ?? '').isEmpty) return 'هذا الحقل مطلوب';
    if (value != _passwordController.text) return 'كلمتين المرور مش زي بعض';
    return null;
  }
}

String _failureMessage(AuthFailureType type) => switch (type) {
      AuthFailureType.weakPassword =>
        'كلمة المرور ضعيفة. جرّب كلمة أطول وفيها أرقام.',
      AuthFailureType.tooManyRequests =>
        'محاولات كثيرة. جرّب بعد شوية.',
      AuthFailureType.network =>
        'تعذّر الاتصال بالخادم. اتأكد من الإنترنت وجرّب تاني.',
      AuthFailureType.serverError =>
        'مش قادرين نحفظ كلمة المرور دلوقتي. جرّب تاني.',
      _ => 'تعذّر حفظ كلمة المرور. افتح لينك الإيميل تاني وجرّب.',
    };
