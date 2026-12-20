// lib/features/auth/presentation/pages/login_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/version/app_version_text.dart';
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
          const SizedBox(height: AppSpacing.s24),
          const LoginForm(),
          AuthFooterLink(
            question: 'ليس لديك حساب؟',
            actionLabel: 'إنشاء حساب جديد',
            onPressed: () => context.go('/signup'),
          ),
          const SizedBox(height: AppSpacing.s12),
          // Which build this is: the number people quote when they report a bug.
          AppVersionText(
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
