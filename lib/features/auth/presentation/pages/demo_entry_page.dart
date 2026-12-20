// lib/features/auth/presentation/pages/demo_entry_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../data/demo_account.dart';
import '../../domain/repositories/auth_repository.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_scaffold.dart';

/// مدخل الديمو: لينك واحد يفتح التطبيق على محل تجريبي جاهز.
///
/// مفيش شاشة دخول ومفيش تسجيل: الصفحة بتدخل بحساب الديمو المشترك، وبعد كده
/// بتودّي الزائر على الرئيسية. لو الجهاز داخل بحساب تاني (صاحب المحل نفسه
/// مثلًا)، بنخرج من الحساب الأول، عشان الديمو يبقى ديمو فعلًا ومش بيانات حد.
class DemoEntryPage extends ConsumerStatefulWidget {
  const DemoEntryPage({super.key});

  @override
  ConsumerState<DemoEntryPage> createState() => _DemoEntryPageState();
}

class _DemoEntryPageState extends ConsumerState<DemoEntryPage> {
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    // بعد أول إطار: الـrouter لازم يكون جاهز قبل ما نغيّر حالة الدخول.
    WidgetsBinding.instance.addPostFrameCallback((_) => _enterDemo());
  }

  Future<void> _enterDemo() async {
    if (!mounted) return;
    setState(() => _failed = false);

    final AuthNotifier auth = ref.read(authProvider.notifier);

    if (ref.read(authProvider).isAuthenticated) {
      await auth.logout();
    }

    final AuthFailureType? failure = await auth.login(
      email: DemoAccount.email,
      password: DemoAccount.password,
    );

    if (!mounted) return;

    if (failure == null) {
      context.go(AppRouter.homePath);
      return;
    }

    setState(() => _failed = true);
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: AuthCard(
        children: <Widget>[
          const AuthScreenHeader(
            title: 'المحل التجريبي',
            subtitle: 'بنفتح لك محل جاهز ببيانات كاملة تجرب فيه براحتك، من غير تسجيل',
          ),
          const SizedBox(height: AppSpacing.s28),
          if (_failed) ...<Widget>[
            const AuthErrorBanner(
              message: 'مش قادرين نفتح المحل التجريبي دلوقتي. جرّب تاني بعد شوية.',
            ),
            const SizedBox(height: AppSpacing.s20),
            AppButton(
              label: 'جرّب تاني',
              icon: Icons.refresh,
              expanded: true,
              size: AppButtonSize.large,
              onPressed: _enterDemo,
            ),
          ] else ...<Widget>[
            const Center(
              child: SizedBox(
                width: 36,
                height: 36,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            Text(
              'بنجهّز المحل...',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          const SizedBox(height: AppSpacing.s16),
          AuthFooterLink(
            question: 'عندك حساب؟',
            actionLabel: 'تسجيل الدخول',
            onPressed: () => context.go(AppRouter.loginPath),
          ),
        ],
      ),
    );
  }
}
