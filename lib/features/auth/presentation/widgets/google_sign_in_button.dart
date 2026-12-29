// lib/features/auth/presentation/widgets/google_sign_in_button.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../domain/repositories/auth_repository.dart';
import '../providers/auth_provider.dart';
import '../../../../shared/widgets/app_feedback.dart';

/// "Sign in with Google" button.
///
/// Starts the Google flow: the OS account picker on Android and iOS, a browser
/// redirect on web. Either way the session arrives asynchronously through
/// [authProvider]; when it lands, the router redirects automatically — this
/// button only needs to trigger the flow and surface the failures.
///
/// On failure (e.g. Supabase provider not configured, network error) a
/// SnackBar shows a translated message, and the app stays on the current
/// screen.
class GoogleSignInButton extends ConsumerStatefulWidget {
  const GoogleSignInButton({
    super.key,
    this.label = 'الدخول باستخدام Google',
  });

  /// نص الزرار. شاشة الدخول بتستخدم الافتراضي، وشاشة تسجيل الشركة بتقول
  /// «كمّل بحساب جوجل» — نفس الشكل ونفس السلوك.
  final String label;

  @override
  ConsumerState<GoogleSignInButton> createState() =>
      _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends ConsumerState<GoogleSignInButton> {
  bool _isLoading = false;

  Future<void> _handleTap() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    final AuthFailureType? failure =
        await ref.read(authProvider.notifier).signInWithGoogle();

    if (!mounted) return;

    setState(() => _isLoading = false);

    if (failure != null) {
      showAppError(context, _failureMessage(failure));
    }
  }

  static String _failureMessage(AuthFailureType type) => switch (type) {
        AuthFailureType.invalidCredentials =>
          'تعذّر بدء تسجيل الدخول. حاول مرة أخرى.',
        AuthFailureType.emailNotConfirmed =>
          'أكّد بريدك الأول من اللينك اللي بعتناه.',
        AuthFailureType.googleOnlySignup =>
          'الحساب ده بيتعمل بحساب جوجل — سجّل الدخول بجوجل.',
        AuthFailureType.userNotFound => 'الحساب غير موجود.',
        AuthFailureType.tooManyRequests =>
          'محاولات كثيرة. يرجى المحاولة بعد قليل.',
        AuthFailureType.weakPassword => 'كلمة المرور ضعيفة.',
        AuthFailureType.emailAlreadyInUse =>
          'هذا البريد مُستخدم بالفعل.',
        AuthFailureType.network =>
          'تعذّر الاتصال بالخادم. تحقق من اتصالك بالإنترنت.',
        AuthFailureType.serverError =>
            'مش قادرين ندخلك دلوقتي، جرّب تاني أو كلّم الإدارة.',
        AuthFailureType.unknown =>
          'تعذّر بدء تسجيل الدخول بـ Google. حاول مرة أخرى.',
      };

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return OutlinedButton(
      onPressed: _isLoading ? null : _handleTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        side: BorderSide(color: scheme.outline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (_isLoading)
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.primary,
              ),
            )
          else
            const _GoogleGlyph(size: 22),
          const SizedBox(width: AppSpacing.s12),
          Text(
            widget.label,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Google "G" glyph — a stylized letter rendered with the brand blue.
// Avoids bundling a raster asset while keeping the button recognizable.
// ============================================================================

class _GoogleGlyph extends StatelessWidget {
  const _GoogleGlyph({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Text(
          'G',
          style: TextStyle(
            fontSize: size,
            height: 1,
            fontWeight: FontWeight.w900,
            color: const Color(0xFF4285F4),
          ),
        ),
      ),
    );
  }
}
