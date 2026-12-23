import 'dart:async';

// lib/features/companies/presentation/pages/company_devices_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/company_device.dart';
import '../providers/company_devices_providers.dart';
import '../widgets/plan_limit_dialog.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/row_actions.dart';
import '../../../../shared/widgets/app_empty.dart';

/// شاشة إدارة أجهزة الشركة.
///
/// بتقرا من `company_devices` (RLS: أعضاء الشركة) وبتشيل بـ
/// `revoke_company_device` — الفحص كله في القاعدة، مفيش منطق حدود هنا.
class CompanyDevicesPage extends ConsumerWidget {
  const CompanyDevicesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<CompanyDevice>> devicesAsync =
        ref.watch(companyDevicesProvider);
    final AsyncValue<CompanyLimitsSnapshot> limitsAsync =
        ref.watch(companyLimitsSnapshotProvider);

    final bool desk = isDeskLayout(context);

    return AppShell(
      // الشاشة الوحيدة اللي بتتفتح والحجب شغال — منها المستخدم بيشيل جهاز
      // قديم ويفضّي مكان، وبعدها «حاول تاني» بيدخّله.
      enforceDeviceLimit: false,
      hideAppBar: desk,
      constrainContentWidth: !desk,
      backgroundColor: desk ? Theme.of(context).scaffoldBackgroundColor : null,
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.refresh,
          label: 'تحديث',
          onSelected: () => ref.read(companyDevicesProvider.notifier).refresh(),
        ),
      ],
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => context.goNamed(AppRouter.settingsName),
        ),
        title: const Text('الأجهزة')),
      body: RefreshIndicator(
        onRefresh: () => ref.read(companyDevicesProvider.notifier).refresh(),
        child: ListView(
          padding: EdgeInsets.fromLTRB(desk ? 14 : 16, 12, desk ? 14 : 16, 28),
          children: <Widget>[
            if (desk) ...<Widget>[
              Row(
                children: <Widget>[
                  IconButton(
                    onPressed: () {
                      if (context.mounted) {
                        Navigator.of(context).maybePop();
                      }
                    },
                    icon: const Icon(Icons.arrow_forward),
                    tooltip: 'رجوع',
                  ),
                  const SizedBox(width: AppSpacing.s4),
                  Text(
                    'الأجهزة',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: AppSpacing.s10),
                  Expanded(
                    child: Text(
                      'الأجهزة اللي بتفتح عليها الشركة وحدود الباقة.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () {
                      unawaited(
                        ref.read(companyDevicesProvider.notifier).refresh(),
                      );
                    },
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('تحديث'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s12),
            ],
            _LimitCard(limits: limitsAsync.valueOrNull),
            const SizedBox(height: AppSpacing.s14),
            Text(
              'الأجهزة المسجّلة',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: AppSpacing.s8),
            if (desk)
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints c) {
                  final int columns = c.maxWidth >= 900 ? 2 : 1;
                  const double gap = 10;
                  final double width =
                      (c.maxWidth - gap * (columns - 1)) / columns;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: <Widget>[
                      for (final Widget child
                          in _buildBody(context, ref, devicesAsync))
                        SizedBox(width: width, child: child),
                    ],
                  );
                },
              )
            else
              ..._buildBody(context, ref, devicesAsync),
            const SizedBox(height: AppSpacing.s14),
            const _FooterNote(),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildBody(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<CompanyDevice>> devicesAsync,
  ) {
    // جهاز المستخدم الحالي — الوحيد اللي يقدر يشيله لو مش مدير.
    final String? userId = ref.watch(
      authProvider.select((AuthState s) => s.session?.userId),
    );

    return devicesAsync.when(
      loading: () => const <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: CircularProgressIndicator()),
        ),
      ],
      error: (Object error, StackTrace _) => <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'تعذّر تحميل الأجهزة.\n${PlanLimitDialog.messageFor(error)}',
            ),
          ),
        ),
      ],
      data: (List<CompanyDevice> devices) {
        final List<CompanyDevice> active = devices
            .where((CompanyDevice d) => d.isActive)
            .toList(growable: false);

        if (active.isEmpty) {
          return const <Widget>[
            AppEmptyView(
              icon: Icons.devices_other_outlined,
              message: 'لا توجد أجهزة مسجّلة بعد.',
            ),
          ];
        }

        return active
            .map((CompanyDevice device) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _DeviceCard(
                    device: device,
                    isMine: userId != null && device.lastUserId == userId,
                    onRevoke: () async {
                      final bool ok = await PlanLimitDialog.confirmRevoke(
                        context,
                        deviceName: device.displayName,
                      );
                      if (!ok) {
                        return;
                      }
                      try {
                        await ref
                            .read(companyDevicesProvider.notifier)
                            .revoke(device.id);
                      } on Object catch (error) {
                        if (context.mounted) {
                          PlanLimitDialog.showRejection(
                            context,
                            title: 'تعذّر حذف الجهاز',
                            message: PlanLimitDialog.messageFor(error),
                          );
                        }
                      }
                    },
                  ),
                ))
            .toList(growable: false);
      },
    );
  }
}

class _LimitCard extends StatelessWidget {
  const _LimitCard({required this.limits});

  final CompanyLimitsSnapshot? limits;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PlanLimitItem? devices = limits?.devices;
    final String planLabel = limits?.plan ?? 'باقتك';

    // المستخدم الأول، الحد التاني — والاتنين بيتعرضوا في اتجاه LTR
    // عشان RTL ميعكسش ترتيبهم على الشاشة.
    final int used = devices?.usage ?? 0;
    final int? limit = devices?.limit;
    final bool atLimit = devices?.isAtLimit ?? false;

    final String counter = limit == null ? '$used' : '$used / $limit';

    // النسبة = المستخدم ÷ الحد. مش العكس.
    final double progress = (limit == null || limit <= 0)
        ? 0
        : (used / limit).clamp(0.0, 1.0).toDouble();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('باقة $planLabel',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        limit == null
                            ? 'أجهزة مسجّلة · الباقة بلا حد'
                            : '$limit أجهزة مسموحة في الباقة',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    counter,
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: atLimit ? scheme.error : scheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            if (devices != null && !devices.isUnlimited) ...<Widget>[
              const SizedBox(height: AppSpacing.s10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: scheme.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    atLimit ? scheme.error : scheme.primary,
                  ),
                ),
              ),
              if (atLimit) ...<Widget>[
                const SizedBox(height: AppSpacing.s8),
                Text(
                  'وصلت إلى الحد. احذف جهازًا للدخول من جهاز جديد.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.device,
    required this.onRevoke,
    required this.isMine,
  });

  final CompanyDevice device;
  final Future<void> Function() onRevoke;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: scheme.primaryContainer,
          child: Icon(_iconFor(device.platform), color: scheme.onPrimaryContainer),
        ),
        // اسم الجهاز لوحده مش بيفرّق: تلات أجهزة من متصفح بيطلعوا كلهم
        // «متصفح»، والمستخدم مش عارف يحذف أنهي واحد. فبنحط أول ظهور (اللي
        // بيميّز جهاز عن جهاز) وآخر ظهور، وبصمة قصيرة من مفتاح الجهاز لو
        // الاتنين اتسجلوا في نفس اللحظة.
        title: Row(
          children: <Widget>[
            Flexible(
              child: Text(
                device.label == null || device.label!.trim().isEmpty
                    ? '${device.displayName} ${_fingerprint(device.deviceKey)}'
                    : device.displayName,
                maxLines: 2,
              ),
            ),
            if (isMine) ...<Widget>[
              const SizedBox(width: AppSpacing.s6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s6,
                  vertical: AppSpacing.s2,
                ),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.r8),
                ),
                child: Text(
                  'جهازك',
                  style: TextStyle(
                    fontSize: AppFontSize.f11,
                    fontWeight: FontWeight.w700,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(
          '${_platformLabel(device.platform)} · أول ظهور: ${_when(device.firstSeenAt)}'
          ' · آخر ظهور: ${_when(device.lastSeenAt)}',
        ),
        trailing: RowActionsButton(
          actions: <PageAction>[
            PageAction(
              icon: Icons.delete_outline,
              label: 'حذف الجهاز',
              isDestructive: true,
              onSelected: onRevoke,
            ),
          ],
        ),
      ),
    );
  }

  static IconData _iconFor(String platform) {
    switch (platform) {
      case 'web':
        return Icons.laptop_mac_outlined;
      case 'windows':
        return Icons.desktop_windows_outlined;
      case 'android':
      case 'ios':
        return Icons.smartphone_outlined;
      default:
        return Icons.devices_other_outlined;
    }
  }

  static /// بصمة قصيرة من مفتاح الجهاز — بتميّز جهازين بنفس النوع ونفس يوم التسجيل.
String _fingerprint(String deviceKey) {
  final String clean = deviceKey.replaceAll('-', '');
  if (clean.length < 4) {
    return '';
  }
  return '(#${clean.substring(0, 4)})';
}

String _platformLabel(String platform) {
    switch (platform) {
      case 'android':
        return 'أندرويد';
      case 'ios':
        return 'آيفون';
      case 'web':
        return 'متصفح';
      case 'windows':
        return 'ويندوز';
      default:
        return 'جهاز';
    }
  }

  static String _when(DateTime? at) {
    if (at == null) {
      return '—';
    }
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(at);
    if (diff.inMinutes < 2) {
      return 'الآن';
    }
    if (diff.inHours < 1) {
      return 'منذ ${diff.inMinutes} دقيقة';
    }
    if (now.year == at.year && now.month == at.month && now.day == at.day) {
      return 'النهاردة ${_two(at.hour)}:${_two(at.minute)}';
    }
    if (diff.inDays < 7) {
      return 'منذ ${diff.inDays} يوم';
    }
    return '${at.day}/${at.month}/${at.year}';
  }

  static String _two(int value) => value.toString().padLeft(2, '0');
}

class _FooterNote extends StatelessWidget {
  const _FooterNote();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'حذف جهاز يوفّر مكانه فورًا، ويقدر الجهاز نفسه يدخل تاني لو فيه مكان. '
        'مفيش قائمة منع: أي جهاز اتشال يقدر يرجع.',
        style: theme.textTheme.bodySmall
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.7),
      ),
    );
  }
}
