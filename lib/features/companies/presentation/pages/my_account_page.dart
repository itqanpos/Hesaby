// lib/features/companies/presentation/pages/my_account_page.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../support/domain/entities/company_ticket.dart';
import '../../../support/presentation/pages/company_support_page.dart';
import '../../../support/presentation/providers/company_ticket_providers.dart';
// ⬇️ تصحيح المسار: كان ../domain/ والآن ../../domain/
import '../../domain/entities/company_subscription.dart';
import '../providers/subscription_providers.dart';
import 'renewal_plans_page.dart';

class MyAccountPage extends ConsumerStatefulWidget {
  const MyAccountPage({super.key});

  @override
  ConsumerState<MyAccountPage> createState() => _MyAccountPageState();
}

class _MyAccountPageState extends ConsumerState<MyAccountPage> {
  /// طلب التجديد بقى شاشة باقات كاملة: العميل بيشوف اللي بيشتريه، والطلب
  /// بيروح للمنصة بالباقة المختارة. الشاشة نفسها هي اللي بتعمل التذكرة.
  Future<void> _openRenewalPlans() async {
    final bool? sent = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => const RenewalPlansPage(),
      ),
    );
    if (!mounted || sent != true) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم إرسال طلب التجديد. فريق المنصة هيتواصل معاك.'),
      ),
    );
    ref.invalidate(companyTicketsProvider);
  }

  @override
  Widget build(BuildContext context) {
    // ⬇️ تم حذف المتغير theme غير المستخدم
    final CompanySubscription? subscription = ref.watch(subscriptionProvider);

    return AppShell(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => context.goNamed(AppRouter.settingsName),
        ),
        title: const Text('حسابي')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const _SectionHeader(
            title: 'تفاصيل الاشتراك',
            icon: Icons.workspace_premium,
          ),
          const SizedBox(height: AppSpacing.s8),
          _SubscriptionCard(
            subscription: subscription,
            onRenew: () {
              unawaited(_openRenewalPlans());
            },
          ),

          const SizedBox(height: AppSpacing.s24),

          const _SectionHeader(
            title: 'تذاكر الدعم الفني',
            icon: Icons.support_agent,
          ),
          const SizedBox(height: AppSpacing.s8),
          const _SupportSection(),

          const SizedBox(height: AppSpacing.s32),
        ],
      ),
    );
  }
}

// ============================================================================
// Subscription Section
// ============================================================================

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({required this.subscription, required this.onRenew});

  final CompanySubscription? subscription;
  final VoidCallback onRenew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final String planName = subscription?.planLabel ?? 'تجربة مجانية';
    final String status = subscription?.isExpired == true
        ? 'منتهي'
        : (subscription?.isTrial == true ? 'تجريبي' : 'نشط');

    final int? daysLeft = subscription?.daysRemaining;
    // A trial company has no subscribed_until yet: its end date is
    // trial_ends_at, the same column daysRemaining counts down. Reading only
    // subscribedUntil is what printed "تاريخ الانتهاء: غير محدد" for a company
    // whose trial still had days left.
    final DateTime? endDate =
        subscription?.subscribedUntil ?? subscription?.trialEndsAt;

    final Color statusColor = subscription?.isExpired == true
        ? scheme.error
        : (daysLeft != null && daysLeft <= 7
              ? const Color(0xFFEF6C00)
              : const Color(0xFF0F7B6C));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.verified, color: statusColor, size: 28),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      planName,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'الحالة: $status',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          if (subscription?.isLifetime == true)
            const _InfoRow(label: 'تاريخ الانتهاء', value: 'مدى الحياة')
          else if (endDate != null) ...[
            _InfoRow(
              label: 'تاريخ الانتهاء',
              value: DateFormat('yyyy/MM/dd').format(endDate),
            ),
            if (daysLeft != null) ...[
              const SizedBox(height: AppSpacing.s8),
              _InfoRow(
                label: 'المتبقي',
                value: daysLeft > 0 ? '$daysLeft يوم' : 'انتهى',
                valueColor: statusColor,
              ),
            ],
          ] else
            const _InfoRow(label: 'تاريخ الانتهاء', value: 'غير محدد'),

          const SizedBox(height: AppSpacing.s20),
          SizedBox(
            width: double.infinity,
            child: AppButton(
              label: subscription?.isExpired == true
                  ? 'تجديد الاشتراك الآن'
                  : 'طلب تجديد مبكر',
              icon: Icons.autorenew,
              onPressed: onRenew,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Support Section
// ============================================================================

class _SupportSection extends ConsumerWidget {
  const _SupportSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncTickets = ref.watch(companyTicketsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return asyncTickets.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (e, _) => Text(
        'خطأ في تحميل التذاكر: $e',
        style: TextStyle(color: scheme.error),
      ),
      data: (tickets) {
        if (tickets.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              children: [
                const AppEmptyView(
                  icon: Icons.support_agent,
                  title: 'لا توجد تذاكر',
                  message: 'إذا واجهت مشكلة، يمكنك فتح تذكرة جديدة.',
                ),
                const SizedBox(height: AppSpacing.s12),
                AppButton(
                  label: 'فتح صفحة الدعم',
                  icon: Icons.add,
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CompanySupportPage(),
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        }

        return Column(
          children: <Widget>[
            ...tickets
                .take(3)
                .map(
                  (t) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _TicketCard(ticket: t),
                  ),
                ),
            if (tickets.length > 3)
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CompanySupportPage()),
                ),
                child: Text('عرض كل التذاكر (${tickets.length})'),
              ),
            const SizedBox(height: AppSpacing.s8),
            SizedBox(
              width: double.infinity,
              child: AppButton(
                label: 'فتح تذكرة جديدة',
                icon: Icons.add,
                variant: AppButtonVariant.outline,
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CompanySupportPage(),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.ticket});
  final CompanyTicket ticket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ticket.subject,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  DateFormat('yyyy/MM/dd').format(ticket.createdAt.toLocal()),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.outline,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: ticket.status == 'resolved'
                  ? const Color(0xFFC8E6C9)
                  : scheme.errorContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              ticket.statusLabel,
              style: TextStyle(
                color: ticket.status == 'resolved'
                    ? const Color(0xFF1B5E20)
                    : scheme.onErrorContainer,
                fontSize: AppFontSize.f10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Helpers
// ============================================================================

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.icon});
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: AppSpacing.s8),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.valueColor});
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
