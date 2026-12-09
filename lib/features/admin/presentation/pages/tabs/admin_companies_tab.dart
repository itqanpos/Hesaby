// lib/features/admin/presentation/pages/tabs/admin_companies_tab.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../core/errors/app_exception.dart';
import '../../../../../core/utils/formatters.dart';

import '../../../../../shared/widgets/app_button.dart';
import '../../../../../shared/widgets/app_empty.dart';
import '../../../../../shared/widgets/app_error.dart';
import '../../../../../shared/widgets/app_loader.dart';
import '../../../../../shared/widgets/app_text_field.dart';

import '../../../data/models/admin_company_directory.dart';
import '../../../data/repositories/admin_companies_directory_repository.dart';
import '../../providers/admin_companies_directory_providers.dart';

// ============================================================================
// UI
// ============================================================================

class AdminCompaniesTab extends ConsumerStatefulWidget {
  const AdminCompaniesTab({super.key});

  @override
  ConsumerState<AdminCompaniesTab> createState() => _AdminCompaniesTabState();
}

class _AdminCompaniesTabState extends ConsumerState<AdminCompaniesTab> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _toggleCompanyStatus(AdminCompanyDirectoryEntry company) async {
    final AdminCompaniesDirectoryRepository repository =
        ref.read(adminCompaniesDirectoryRepositoryProvider);

    if (company.isActive) {
      final BuildContext ctx = context;
      final String? reason = await _showSuspensionDialog(ctx);
      if (reason == null || !mounted) return;
      try {
        await repository.setCompanyActive(
          companyId: company.id,
          isActive: false,
          suspensionReason: reason,
        );
        if (!mounted) return;
        ref.invalidate(adminCompanyDirectoryProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إيقاف الشركة بنجاح.')),
        );
      } on AppException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } else {
      try {
        await repository.setCompanyActive(
          companyId: company.id,
          isActive: true,
        );
        if (!mounted) return;
        ref.invalidate(adminCompanyDirectoryProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تفعيل الشركة بنجاح.')),
        );
      } on AppException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    }
  }

  Future<void> _showRenewSubscriptionDialog(AdminCompanyDirectoryEntry company) async {
    final bool? renewed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RenewSubscriptionDialog(company: company),
    );
    if (renewed == true) {
      ref.invalidate(adminCompanyDirectoryProvider);
      ref.invalidate(adminLatestRenewalsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تجديد الاشتراك بنجاح.')),
      );
    }
  }

  Future<String?> _showSuspensionDialog(BuildContext context) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إيقاف الشركة'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'سبب الإيقاف', border: OutlineInputBorder()),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final reason = controller.text.trim();
              if (reason.isNotEmpty) Navigator.pop(context, reason);
            },
            child: const Text('إيقاف'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final asyncCompanies = ref.watch(adminCompanyDirectoryProvider);
    final int directoryLimit = ref.watch(adminCompanyDirectoryLimitProvider);
    // One query for the whole list; missing entries just mean no payment yet.
    final Map<String, DateTime> latestRenewals =
        ref.watch(adminLatestRenewalsProvider).valueOrNull ??
            const <String, DateTime>{};

    return asyncCompanies.when(
      loading: () => const AppLoader(),
      error: (Object error, StackTrace _) => AppErrorView(
        title: 'تعذّر تحميل الشركات',
        message: 'حدث خطأ أثناء جلب قائمة الشركات.',
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.invalidate(adminCompanyDirectoryProvider),
      ),
      data: (List<AdminCompanyDirectoryEntry> companies) {
        final filtered = companies
            .where((c) => c.name.toLowerCase().contains(_searchQuery.toLowerCase()))
            .toList();

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: AppTextField(
                controller: _searchController,
                hint: 'ابحث في الشركات المحمّلة...',
                prefixIcon: Icons.search,
                onChanged: (v) => setState(() => _searchQuery = v),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const AppEmptyView(
                      icon: Icons.storefront_outlined,
                      title: 'لا توجد شركات',
                      message: 'لم تُسجّل أي شركة على المنصة بعد.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final company = filtered[index];
                        return _CompanyCard(
                          company: company,
                          lastRenewal: latestRenewals[company.id],
                          onToggleStatus: () => _toggleCompanyStatus(company),
                          onRenew: () => _showRenewSubscriptionDialog(company),
                        );
                      },
                    ),
            ),
            if (companies.length >= directoryLimit)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: AppButton(
                  label: 'تحميل المزيد',
                  icon: Icons.expand_more,
                  expanded: true,
                  variant: AppButtonVariant.secondary,
                  onPressed: () => ref
                      .read(adminCompanyDirectoryLimitProvider.notifier)
                      .update((int value) => value + adminCompanyDirectoryPageSize),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CompanyCard extends StatelessWidget {
  const _CompanyCard({
    required this.company,
    required this.onToggleStatus,
    required this.onRenew,
    this.lastRenewal,
  });
  final AdminCompanyDirectoryEntry company;

  /// Date of the newest `subscription_payments` row, or null when the company
  /// has never been renewed.
  final DateTime? lastRenewal;
  final VoidCallback onToggleStatus;
  final VoidCallback onRenew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isActive = company.isActive;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive
              ? scheme.outlineVariant
              : scheme.error.withValues(alpha: 0.5),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              CircleAvatar(
                backgroundColor: isActive ? scheme.primaryContainer : scheme.errorContainer,
                child: Icon(Icons.business, color: isActive ? scheme.onPrimaryContainer : scheme.onErrorContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(company.name, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                    if (company.isLifetime)
                      Text(
                        'مدى الحياة',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else if (company.subscriptionEnd != null)
                      Text(
                        'ينتهي: ${AppFormatters.date(company.subscriptionEnd!)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else
                      Text(
                        'الاشتراك: ${subscriptionStatusLabel(company.subscriptionStatus)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    if (lastRenewal != null)
                      Text(
                        'آخر تجديد: ${AppFormatters.date(lastRenewal!)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Switch(
                value: isActive,
                onChanged: (_) => onToggleStatus(),
                activeThumbColor: const Color(0xFF0F7B6C),
              ),
            ],
          ),
          const Divider(height: 1),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: onRenew,
              icon: const Icon(Icons.workspace_premium, size: 18),
              label: const Text('تجديد الاشتراك'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFEF6C00),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          if (!isActive && company.suspensionReason != null) ...[
            const SizedBox(height: 8),
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'سبب الإيقاف: ${company.suspensionReason}',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onErrorContainer),
              ),
            ),
          ]
        ],
      ),
    );
  }
}

// ============================================================================
// Renew Subscription Dialog
// ============================================================================

class _RenewSubscriptionDialog extends ConsumerStatefulWidget {
  final AdminCompanyDirectoryEntry company;
  const _RenewSubscriptionDialog({required this.company});
  @override
  ConsumerState<_RenewSubscriptionDialog> createState() => _RenewSubscriptionDialogState();
}

class _RenewSubscriptionDialogState extends ConsumerState<_RenewSubscriptionDialog> {
  String? _selectedPlanId;
  bool _isLoading = false;
  String? _error;

  /// The tier written to `companies.plan_id`: 'basic', 'pro', or null for
  /// "leave whatever is there". Starts on the company's current tier so a
  /// renewal never silently drops it, and stays null when the company has none
  /// (a null plan_id shows the plan from `billing_cycle`, which is correct).
  String? _tier;

  @override
  void initState() {
    super.initState();
    final String? current = widget.company.planId;
    _tier = (current == 'basic' || current == 'pro') ? current : null;
  }

  Future<void> _submit() async {
    final String? planId = _selectedPlanId;
    if (planId == null) {
      setState(() => _error = 'الرجاء اختيار الخطة');
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final List<AdminSubscriptionPlan> plans =
          await ref.read(adminSubscriptionPlansProvider.future);
      AdminSubscriptionPlan? plan;
      for (final AdminSubscriptionPlan candidate in plans) {
        if (candidate.id == planId) {
          plan = candidate;
          break;
        }
      }
      if (plan == null) {
        setState(() {
          _isLoading = false;
          _error = 'الخطة المختارة لم تعد متاحة. أغلق النافذة وأعد المحاولة.';
        });
        return;
      }

      await ref
          .read(adminCompaniesDirectoryRepositoryProvider)
          .renewSubscription(
            companyId: widget.company.id,
            plan: plan,
            now: DateTime.now(),
            currentEnd: widget.company.subscriptionEnd,
            tier: _tier,
          );

      if (!mounted) return;
      Navigator.pop(context, true);
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = error.message;
      });
    }
  }

  /// Tier picker: the level the customer's account shows.
  ///
  /// "بدون تغيير" keeps `plan_id` exactly as it is, which is what every
  /// renewal did before this control existed.
  Widget _tierPicker(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    const List<({String? value, String label})> options =
        <({String? value, String label})>[
      (value: null, label: 'بدون تغيير'),
      (value: 'basic', label: 'الأساسية'),
      (value: 'pro', label: 'برو'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'مستوى الباقة',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final ({String? value, String label}) option in options)
              ChoiceChip(
                label: Text(option.label),
                selected: _tier == option.value,
                onSelected: (_) => setState(() => _tier = option.value),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'الباقة',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final plansAsync = ref.watch(adminSubscriptionPlansProvider);

    return AlertDialog(
      title: Text('تجديد اشتراك: ${widget.company.name}'),
      content: SizedBox(
        width: 400,
        child: plansAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('خطأ في تحميل الخطط: $e'),
          data: (plans) {
            // ⬇️ استخدام RadioGroup بدلاً من RadioListTile
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _tierPicker(context),
                if (plans.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'لا توجد باقات اشتراك معرّفة. أضف باقة من إعدادات المنصة قبل التجديد.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                RadioGroup<String>(
                  groupValue: _selectedPlanId,
                  onChanged: (String? value) => setState(() => _selectedPlanId = value),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: plans.map((p) => RadioListTile<String>(
                      value: p.id,
                      title: Text(p.label),
                      subtitle: Text('${p.price} ${AppFormatters.currencySymbol}'),
                    )).toList(),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _isLoading ? null : _submit,
          child: _isLoading
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('تأكيد الدفع والتجديد'),
        ),
      ],
    );
  }
}
