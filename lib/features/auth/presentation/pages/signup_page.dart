// lib/features/auth/presentation/pages/signup_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../domain/repositories/auth_repository.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_scaffold.dart';

/// صفحة إنشاء حساب جديد — بمسارين.
///
/// **شركة جديدة** (الافتراضي): بحساب جوجل بس. قرار محمد 18 ديسمبر: تسجيل
/// شركة جديدة بحساب جوجل، والموظفين والكاشير والمناديب يدخلوا بطريقتهم زي
/// ما هي. الطبقة التانية للحماية في الداتابيز (`create_my_company` بترفض
/// أي مزوّد مش جوجل) — إخفاء الزرار مش حماية.
///
/// **انضمام لشركة**: نفس الفورم القديم (إيميل + باسورد) بدون أي تغيير.
///
/// تستخدم [AuthRepository] — نفس المسار اللي بيستخدمه تسجيل الدخول،
/// فالأخطاء بتيجي مصنّفة ومسجّلة بدل ما الصفحة تكلّم Supabase بنفسها.
///
/// الإطار (الخلفية والكارت وهيدر البراند) جاي من [AuthScaffold]، وهو نفسه
/// اللي شاشة الدخول بتستخدمه — عشان الشاشتين يبقوا شكل واحد.
///
/// عند النجاح:
/// - إن كانت الجلسة جاهزة (تأكيد البريد معطّل) → ينتقل للرئيسية مباشرة.
/// - إن كان التأكيد مطلوباً → يعود لتسجيل الدخول مع رسالة توضيحية.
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
  String? _error;

  /// `true` = تسجيل شركة جديدة (جوجل بس)، `false` = انضمام لشركة (زي ما هو).
  bool _newCompany = true;

  Future<void> _continueWithGoogle() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final AuthFailureType? failure =
        await ref.read(authProvider.notifier).signInWithGoogle();
    if (!mounted) return;
    if (failure == null) {
      // على الموبايل المتصفح بيتفتح برة التطبيق والجلسة بترجع من الـdeep
      // link، فالراوتر هو اللي هيكمّل. على الويب الصفحة بتتحوّل.
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = false;
      _error = failure == AuthFailureType.network
          ? 'تعذّر الاتصال. تحقّق من الإنترنت وحاول مرة أخرى.'
          : 'تعذّر بدء تسجيل الدخول بجوجل. حاول مرة أخرى.';
    });
  }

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
        // تأكيد البريد مطلوب
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'تم إنشاء الحساب. يرجى تأكيد بريدك الإلكتروني ثم تسجيل الدخول.',
              ),
              duration: Duration(seconds: 5),
            ),
          );
        context.goNamed(AppRouter.loginName);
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

  /// Arabic message for a typed auth failure.
  ///
  /// The repository classifies the failure, so the page no longer matches
  /// on English strings from the provider.
  String _mapAuthError(AuthException e) {
    return switch (e.type) {
      AuthFailureType.emailAlreadyInUse =>
        'هذا البريد مسجل بالفعل. جرّب تسجيل الدخول.',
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
      child: Form(
        key: _formKey,
        child: AuthCard(
          children: <Widget>[
            const AuthScreenHeader(
              title: 'إنشاء حساب جديد',
              subtitle: 'ابدأ بإدارة أعمالك من مكان واحد',
            ),
            const SizedBox(height: 18),

            // ── المسار: شركة جديدة (جوجل) أو انضمام لشركة (إيميل) ──
            SegmentedButton<bool>(
              segments: const <ButtonSegment<bool>>[
                ButtonSegment<bool>(
                  value: true,
                  label: Text('شركة جديدة'),
                  icon: Icon(Icons.storefront_outlined),
                ),
                ButtonSegment<bool>(
                  value: false,
                  label: Text('انضمام لشركة'),
                  icon: Icon(Icons.group_add_outlined),
                ),
              ],
              selected: <bool>{_newCompany},
              onSelectionChanged: _loading
                  ? null
                  : (Set<bool> selection) {
                      setState(() {
                        _newCompany = selection.first;
                        _error = null;
                      });
                    },
            ),
            const SizedBox(height: 20),

            if (_newCompany) ...<Widget>[
              Text(
                'تسجيل شركة جديدة بيتم بحساب جوجل. الحساب ده بيبقى صاحب '
                'الشركة، وبعد الدخول بتكتب اسم الشركة وتكمّل.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              AppButton(
                label: 'كمّل بحساب جوجل',
                icon: Icons.login,
                expanded: true,
                size: AppButtonSize.large,
                isLoading: _loading,
                onPressed: _loading ? null : _continueWithGoogle,
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 16),
                AuthErrorBanner(message: _error!),
              ],
              const SizedBox(height: 22),
              AuthFooterLink(
                question: 'لديك حساب بالفعل؟',
                actionLabel: 'تسجيل الدخول',
                onPressed: _loading
                    ? null
                    : () => context.goNamed(AppRouter.loginName),
              ),
            ] else ...<Widget>[
            // ── الاسم ──
            AppTextField(
              controller: _nameCtrl,
              label: 'الاسم الكامل',
              enabled: !_loading,
              autofocus: true,
              textInputAction: TextInputAction.next,
              prefixIcon: Icons.person_outline,
              validator: (String? v) {
                final String t = (v ?? '').trim();
                if (t.isEmpty) return 'الرجاء إدخال الاسم';
                if (t.length < 2) return 'الاسم قصير جداً';
                return null;
              },
            ),
            const SizedBox(height: 14),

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
            const SizedBox(height: 14),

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
            const SizedBox(height: 14),

            // ── تأكيد كلمة المرور ──
            AppTextField(
              controller: _confirmCtrl,
              label: 'تأكيد كلمة المرور',
              enabled: !_loading,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              prefixIcon: Icons.lock_outline,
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
              const SizedBox(height: 16),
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
          ],
        ),
      ),
    );
  }
}
