// lib/features/auth/presentation/pages/signup_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../domain/repositories/auth_repository.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/google_sign_in_button.dart';

/// صفحة إنشاء حساب جديد لصاحب شركة جديدة — مسارين على نفس الكارت.
///
/// قرار محمد 18 ديسمبر: التسجيل بحساب جوجل **أو** بإيميل وباسورد، والدخول
/// للموظفين والكاشير والمناديب زي ما هو. مسار الإيميل بيبعت رسالة تأكيد
/// (Supabase confirm email) ولازم المستخدم يفتحها قبل أول دخول؛ ومسار جوجل
/// بنفس البريد بيربط على نفس الحساب (Automatic identity linking في Supabase)
/// — مش حساب تاني.
///
/// الشاشة من غير أي شرح: زرار جوجل، فاصل، الاسم والبريد والباسورد، وزرار
/// إنشاء الحساب. (محمد: «بدون شرح».)
///
/// الطبقة التانية للحماية في الداتابيز: `create_my_company` بترفض إنشاء
/// شركة من مستخدم بريده مش متأكد — إخفاء أو إظهار زرار مش حماية.
///
/// الإطار (الخلفية والكارت وهيدر البراند) جاي من [AuthScaffold]، وهو نفسه
/// اللي شاشة الدخول بتستخدمه — عشان الشاشتين يبقوا شكل واحد.
///
/// عند النجاح:
/// - إن كانت الجلسة جاهزة (تأكيد البريد معطّل) → ينتقل للرئيسية مباشرة.
/// - إن كان التأكيد مطلوباً → شاشة «اتأكد من بريدك» مع إعادة إرسال.
class SignUpPage extends ConsumerStatefulWidget {
  const SignUpPage({super.key});

  @override
  ConsumerState<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends ConsumerState<SignUpPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _obscure = true;
  bool _loading = false;
  bool _resending = false;
  String? _error;

  /// البريد اللي اتبعتتله رسالة التأكيد. لما يبقى مش null الشاشة بتبدّل
  /// لصفحة «اتأكد من بريدك» بدل ما ترجّع المستخدم للدخول في حيطة سد.
  String? _pendingEmail;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_error != null) setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _loading = true);

    try {
      final session = await ref.read(authRepositoryProvider).signUp(
            email: _emailCtrl.text.trim(),
            password: _passwordCtrl.text,
            fullName: _nameCtrl.text.trim(),
          );

      if (!mounted) return;

      if (session != null) {
        // تأكيد البريد معطّل — المستخدم مسجّل الدخول فوراً
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('تم إنشاء الحساب بنجاح. مرحباً بك!'),
              backgroundColor: Color(0xFF2E7D32),
            ),
          );
        context.goNamed(AppRouter.homeName);
      } else {
        // تأكيد البريد مطلوب: مفيش جلسة قبل ما يفتح الرسالة.
        setState(() {
          _pendingEmail = _emailCtrl.text.trim();
          _loading = false;
        });
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _mapAuthError(e);
        _loading = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _error = 'حدث خطأ غير متوقع. حاول مرة أخرى.';
        _loading = false;
      });
    }
  }

  Future<void> _resendConfirmation() async {
    final String? email = _pendingEmail;
    if (email == null || _resending) return;
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .resendConfirmationEmail(email: email);
      if (!mounted) return;
      setState(() => _resending = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('بعتنالك رسالة تأكيد تانية على $email')),
        );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _mapAuthError(e);
        _resending = false;
      });
    }
  }

  /// Arabic message for a typed auth failure.
  ///
  /// The repository classifies the failure, so the page no longer matches
  /// on English strings from the provider.
  String _mapAuthError(AuthException e) {
    return switch (e.type) {
      AuthFailureType.emailAlreadyInUse =>
        'هذا البريد مسجل بالفعل. جرّب تسجيل الدخول أو استخدم زرار جوجل.',
      AuthFailureType.weakPassword =>
        'كلمة المرور ضعيفة. استخدم 8 أحرف على الأقل.',
      AuthFailureType.tooManyRequests =>
        'محاولات كثيرة. يرجى الانتظار دقيقة والمحاولة مجدداً.',
      AuthFailureType.emailNotConfirmed =>
        'أكّد بريدك الأول من اللينك اللي بعتناه.',
      AuthFailureType.googleOnlySignup =>
        'الحساب ده بيتعمل بحساب جوجل — سجّل الدخول بجوجل.',
      AuthFailureType.network =>
        'تعذّر الاتصال. تحقّق من الإنترنت وحاول مرة أخرى.',
      AuthFailureType.invalidCredentials ||
      AuthFailureType.userNotFound ||
      AuthFailureType.serverError =>
        'مش قادرين ننشئ الحساب دلوقتي، جرّب تاني أو كلّم الإدارة.',
      AuthFailureType.unknown =>
        'تعذّر إنشاء الحساب. تحقّق من البيانات وحاول مرة أخرى.',
    };
  }

  void _togglePasswordVisibility() {
    setState(() => _obscure = !_obscure);
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: _pendingEmail == null ? _buildForm() : _buildPendingCard(),
    );
  }

  /// الشاشة اللي بتظهر بعد التسجيل لما التأكيد مطلوب.
  Widget _buildPendingCard() {
    final ThemeData theme = Theme.of(context);
    return AuthCard(
      children: <Widget>[
        const AuthScreenHeader(
          title: 'اتأكد من بريدك',
          subtitle: 'افتح الرسالة واضغط اللينك عشان تقدر تدخل.',
        ),
        const SizedBox(height: AppSpacing.s16),
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.mark_email_unread_outlined,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.s10),
                Expanded(
                  child: Text(
                    _pendingEmail!,
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.s16),
          AuthErrorBanner(message: _error!),
        ],
        const SizedBox(height: AppSpacing.s20),
        AppButton(
          label: 'أعد إرسال رسالة التأكيد',
          icon: Icons.refresh,
          variant: AppButtonVariant.outline,
          expanded: true,
          size: AppButtonSize.large,
          isLoading: _resending,
          onPressed: _resending ? null : _resendConfirmation,
        ),
        AuthFooterLink(
          question: 'فعّلت البريد بالفعل؟',
          actionLabel: 'تسجيل الدخول',
          onPressed: () => context.goNamed(AppRouter.loginName),
        ),
      ],
    );
  }

  Widget _buildForm() {
    final ThemeData theme = Theme.of(context);
    return Form(
      key: _formKey,
      child: AuthCard(
        children: <Widget>[
          const AuthScreenHeader(
            title: 'إنشاء حساب جديد',
            subtitle: 'ابدأ بإدارة أعمالك من مكان واحد',
          ),
          const SizedBox(height: AppSpacing.s20),

          // ── جوجل ──
          const GoogleSignInButton(label: 'كمّل بحساب جوجل'),
          const SizedBox(height: AppSpacing.s18),
          Divider(
            height: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.8),
          ),
          const SizedBox(height: AppSpacing.s18),

          // ── الاسم ──
          AppTextField(
            controller: _nameCtrl,
            label: 'الاسم الكامل',
            enabled: !_loading,
            textInputAction: TextInputAction.next,
            prefixIcon: Icons.person_outline,
            validator: (String? v) {
              final String t = (v ?? '').trim();
              if (t.isEmpty) return 'الرجاء إدخال الاسم';
              if (t.length < 2) return 'الاسم قصير جداً';
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.s14),

          // ── البريد ──
          AppTextField(
            controller: _emailCtrl,
            label: 'البريد الإلكتروني',
            hint: 'example@domain.com',
            enabled: !_loading,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            prefixIcon: Icons.email_outlined,
            validator: (String? v) {
              final String t = (v ?? '').trim();
              if (t.isEmpty) return 'الرجاء إدخال البريد';
              final RegExp re = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
              if (!re.hasMatch(t)) return 'بريد غير صحيح';
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.s14),

          // ── كلمة المرور ──
          AppTextField(
            controller: _passwordCtrl,
            label: 'كلمة المرور',
            hint: '8 أحرف على الأقل',
            enabled: !_loading,
            obscureText: _obscure,
            textInputAction: TextInputAction.next,
            prefixIcon: Icons.lock_outline,
            suffixIcon: IconButton(
              onPressed: _loading ? null : _togglePasswordVisibility,
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              tooltip: _obscure ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
            ),
            validator: (String? v) {
              final String t = v ?? '';
              if (t.length < 8) {
                return 'كلمة المرور 8 أحرف على الأقل';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.s14),

          // ── تأكيد كلمة المرور ──
          AppTextField(
            controller: _confirmCtrl,
            label: 'تأكيد كلمة المرور',
            enabled: !_loading,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            prefixIcon: Icons.lock_outline,
            suffixIcon: IconButton(
              onPressed: _loading ? null : _togglePasswordVisibility,
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              tooltip: _obscure ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
            ),
            validator: (String? v) {
              if (v != _passwordCtrl.text) {
                return 'كلمتا المرور غير متطابقتين';
              }
              return null;
            },
            onSubmitted: (_) => _loading ? null : _submit(),
          ),

          // ── خطأ ──
          if (_error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.s16),
            AuthErrorBanner(message: _error!),
          ],

          const SizedBox(height: 22),

          // ── زر الإرسال ──
          AppButton(
            label: 'إنشاء الحساب',
            icon: Icons.check_circle_outline,
            expanded: true,
            size: AppButtonSize.large,
            isLoading: _loading,
            onPressed: _loading ? null : _submit,
          ),

          // ── رابط تسجيل الدخول ──
          AuthFooterLink(
            question: 'لديك حساب بالفعل؟',
            actionLabel: 'تسجيل الدخول',
            onPressed:
                _loading ? null : () => context.goNamed(AppRouter.loginName),
          ),
        ],
      ),
    );
  }
}
