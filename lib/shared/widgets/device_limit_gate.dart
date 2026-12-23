// lib/shared/widgets/device_limit_gate.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../features/companies/domain/entities/company_device.dart';
import '../../features/companies/presentation/providers/company_devices_providers.dart';

/// شاشة الحجب لما السيرفر يقول إن الجهاز ده مش مسموح (حد أجهزة الباقة).
///
/// بتتحط **بدل** محتوى `AppShell`، فالصفحة اللي ورا الحجب ما بتتبنيش أصلاً
/// وبيانات الشركة ما بتتحمّلش.
///
/// فيها طريق خروج مقصود: «إدارة الأجهزة» بيفتح شاشة أجهزة الشركة (وهي الشاشة
/// الوحيدة اللي بتتفتح والحجب شغال)، و«حاول تاني» بيعيد الفحص بعد ما يتفضّى
/// مكان — يعني المستخدم بيدخل من غير ما يقفل التطبيق.
///
/// **مفيش زرار تجاهل ومفيش دخول على أي حال** — الحجب بيحصل بس لما السيرفر
/// يرد `allowed: false`؛ أي خطأ شبكة أو استثناء مش بيوصل هنا أصلاً (الشل
/// بيعرض المحتوى عادي).
class DeviceLimitGate extends ConsumerWidget {
  const DeviceLimitGate({super.key, required this.result});

  final DeviceRegistrationResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.s24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Icon(Icons.lock_outline, size: 56, color: scheme.error),
                  const SizedBox(height: AppSpacing.s16),
                  Text(
                    'مش هينفع تكمل من الجهاز ده',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: AppFontSize.f18,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  Text(
                    result.message ??
                        'وصلت إلى الحد الأقصى لعدد الأجهزة في باقة الشركة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: AppFontSize.f13,
                      height: 1.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s24),
                  FilledButton.icon(
                    onPressed: () async {
                      await context.pushNamed(AppRouter.companyDevicesName);
                      // رجع من شاشة الأجهزة: ممكن يكون شال جهاز، فبنعيد الفحص
                      // على طول بدل ما يحتاج يدوس «حاول تاني».
                      ref.invalidate(deviceRegistrationProvider);
                    },
                    icon: const Icon(Icons.devices_outlined),
                    label: const Text('إدارة الأجهزة'),
                  ),
                  const SizedBox(height: AppSpacing.s10),
                  OutlinedButton.icon(
                    onPressed: () => ref.invalidate(deviceRegistrationProvider),
                    icon: const Icon(Icons.refresh),
                    label: const Text('حاول تاني'),
                  ),
                  const SizedBox(height: AppSpacing.s18),
                  Text(
                    'تقدر تشيل جهازك من «إدارة الأجهزة» وتدخل على طول. '
                    'لو محتاج تشيل جهاز حد تاني، كلّم مدير الشركة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: AppFontSize.f12,
                      height: 1.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
