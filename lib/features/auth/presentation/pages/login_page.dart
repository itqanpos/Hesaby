// lib/features/auth/presentation/pages/login_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../widgets/auth_scaffold.dart';
import '../widgets/login_form.dart';

/// Arabic RTL sign-in page.
///
/// The frame (background, card, brand header) lives in [AuthScaffold] and is
/// shared with the sign-up screen, so the two read as one pair. This page only
/// decides what goes inside the card.
class LoginPage extends ConsumerWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AuthScaffold(
      child: AuthCard(
        children: <Widget>[
          const AuthScreenHeader(
            title: 'تسجيل الدخول',
            subtitle: 'أدخل بريدك الإلكتروني أو كود الدخول للمتابعة',
          ),
          const SizedBox(height: 24),
          const LoginForm(),
          AuthFooterLink(
            question: 'ليس لديك حساب؟',
            actionLabel: 'إنشاء حساب جديد',
            onPressed: () => context.go('/signup'),
          ),
        ],
      ),
    );
  }
}
