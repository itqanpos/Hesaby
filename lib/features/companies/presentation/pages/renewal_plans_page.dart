// lib/features/companies/presentation/pages/renewal_plans_page.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/app_currency.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/logger.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../support/domain/repositories/company_ticket_repository.dart';
import '../../../support/presentation/providers/company_ticket_providers.dart';
import '../../domain/entities/company_subscription.dart';
import '../../domain/entities/plan_offer.dart';
import '../providers/company_context_provider.dart';
import '../providers/plans_catalog_providers.dart';
import '../providers/subscription_providers.dart';

/// شاشة تجديد الاشتراك: الباقات المعروضة من كتالوج المنصة، والعميل بيختار
/// باقة واحدة، والطلب بيوصل للمنصة بالباقة المختارة (plan_id + لقطة السعر).
///
/// **مفيش سعر ولا حد مكتوب في الكود**: كل حاجة من `app_plans_catalog()`.
/// الدفع لسه يدوي (InstaPay أو تحويل) لحد ما بوابة الدفع تتوصل؛ الشاشة بتوصل
/// الطلب، والتفعيل بيتم على السيرفر بعد تأكيد الدفع.
class RenewalPlansPage extends ConsumerStatefulWidget {
  const RenewalPlansPage({super.key});

  @override
  ConsumerState<RenewalPlansPage> createState() => _RenewalPlansPageState();
}


/// الباقة اللي العميل عليها، لو معروضة في الكتالوج.
///
/// المطابقة بالاسم مش بالكود: الاشتراك بيحمل اسم الباقة، والكتالوج بيحمل
/// مفتاح وعنوان. لو مفيش تطابق، معناها باقة قديمة مش معروضة.
PlanOffer? matchCurrentOffer(List<PlanOffer> offers, String? currentLabel) {
  final String? label = currentLabel?.trim();
  if (label == null || label.isEmpty) {
    return null;
  }
  for (final PlanOffer offer in offers) {
    if (offer.label.trim() == label ||
        offer.name.trim() == label ||
        offer.packageTitle.trim() == label) {
      return offer;
    }
  }
  return null;
}

/// أقرب باقة معروضة لباقة قديمة: الأرخص.
///
/// سعر الباقة القديمة مش متسجّل في الكتالوج، فالأرخص هو أقرب نقطة بداية
/// معروضة — ومش بنخترع سعر ولا مقارنة مش موجودة.
PlanOffer? nearestOfferByPrice(List<PlanOffer> offers) {
  PlanOffer? cheapest;
  for (final PlanOffer offer in offers) {
    final double? price = offer.price;
    if (price == null) continue;
    final double? best = cheapest?.price;
    if (best == null || price < best) {
      cheapest = offer;
    }
  }
  return cheapest;
}

class _RenewalPlansPageState extends ConsumerState<RenewalPlansPage> {
  PlanCycle _cycle = PlanCycle.monthly;
  PlanOffer? _selected;

  /// الكارت المفتوح على الموبايل. واحدة مفتوحة بس، ومفيش حاجة مفتوحة
  /// افتراضيًا — الصفحة تفضل قصيرة لحد ما العميل يطلب يشوف حدود باقة.
  String? _openCode;

  void _select(PlanOffer offer) {
    setState(() {
      _selected = offer;
      _openCode = offer.code;
    });
  }

  void _toggle(PlanOffer offer) {
    setState(() {
      _openCode = _openCode == offer.code ? null : offer.code;
    });
  }

  Future<bool> _submitRequest(PlanOffer offer, String notes) async {
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) return false;

    final String trimmed = notes.trim();
    final String description = trimmed.isEmpty
        ? 'العميل اختار باقة ${offer.label} بسعر ${_priceText(offer)}.'
        : trimmed;

    await ref.read(companyTicketRepositoryProvider).createTicket(
          companyId: companyId,
          subject: 'طلب تجديد اشتراك — ${offer.label}',
          description: description,
          priority: 'high',
          planId: offer.planRowId,
          planSnapshot: offer.toSnapshot(),
        );

    ref.invalidate(companyTicketsProvider);
    return true;
  }

  String _priceText(PlanOffer offer) {
    final double? price = offer.price;
    if (price == null) return 'سعر مخصص';
    final String symbol = AppCurrency.symbolOf(offer.currency);
    return '${AppFormatters.moneyPlain(price)} $symbol';
  }

  void _openConfirmSheet(PlanOffer offer) {
    final NavigatorState navigator = Navigator.of(context);
    final TextEditingController notesController = TextEditingController();
    bool submitting = false;
    String? error;

    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (BuildContext sheetContext) {
          return StatefulBuilder(
            builder: (BuildContext context, StateSetter setSheetState) {
              final NavigatorState sheetNavigator = Navigator.of(context);

              Future<void> submit() async {
                setSheetState(() {
                  submitting = true;
                  error = null;
                });
                try {
                  final bool ok = await _submitRequest(
                    offer,
                    notesController.text,
                  );
                  if (!mounted) return;
                  sheetNavigator.pop();
                  if (ok) navigator.pop(true);
                } on CompanyTicketException catch (exception, stackTrace) {
                  AppLogger.error(
                    'Failed to create the renewal ticket',
                    exception,
                    stackTrace,
                  );
                  setSheetState(() {
                    submitting = false;
                    error = 'تعذّر إرسال الطلب. جرّب تاني.';
                  });
                }
              }

              return SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    0,
                    20,
                    20 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'تأكيد طلب التجديد',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: AppSpacing.s14),
                      _SelectedSummary(
                        offer: offer,
                        priceText: _priceText(offer),
                      ),
                      const SizedBox(height: AppSpacing.s16),
                      AppTextField(
                        controller: notesController,
                        label: 'ملاحظات (اختياري)',
                        hint: 'مثال: عايز أدفع بـ InstaPay',
                        maxLines: 3,
                      ),
                      const SizedBox(height: AppSpacing.s16),
                      const _NextSteps(),
                      if (error != null) ...<Widget>[
                        const SizedBox(height: AppSpacing.s12),
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: AppFontSize.f12,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.s18),
                      AppButton(
                        label: 'إرسال الطلب',
                        isLoading: submitting,
                        expanded: true,
                        onPressed: submitting
                            ? null
                            : () {
                                unawaited(submit());
                              },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ).whenComplete(notesController.dispose),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<PlanOffer>> catalog = ref.watch(plansCatalogProvider);

    return AppShell(
      appBar: AppBar(title: const Text('تجديد الاشتراك')),
      body: catalog.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace stackTrace) => AppEmptyView(
          icon: Icons.cloud_off,
          title: 'تعذّر تحميل الباقات',
          message: 'في مشكلة في الاتصال. جرّب تاني.',
          action: AppButton(
            label: 'إعادة المحاولة',
            variant: AppButtonVariant.outline,
            onPressed: () => ref.invalidate(plansCatalogProvider),
          ),
        ),
        data: _buildCatalog,
      ),
    );
  }

  Widget _buildCatalog(List<PlanOffer> offers) {
    final List<PlanPackage> packages = groupPlans(offers);

    if (packages.isEmpty) {
      return const AppEmptyView(
        icon: Icons.workspace_premium_outlined,
        title: 'مفيش باقات معروضة',
        message: 'مفيش باقات متاحة دلوقتي. كلّم الدعم لو محتاج تجدد.',
      );
    }

    final Set<PlanCycle> available = <PlanCycle>{};
    for (final PlanPackage package in packages) {
      available.addAll(package.cycles);
    }
    final List<PlanCycle> orderedCycles =
        PlanCycle.values.where(available.contains).toList(growable: false);

    if (orderedCycles.isEmpty) {
      return const AppEmptyView(
        icon: Icons.workspace_premium_outlined,
        title: 'مفيش باقات معروضة',
        message: 'الباقات المتاحة مش محددة الدورة. كلّم الدعم لو محتاج تجدد.',
      );
    }

    final PlanCycle cycle =
        available.contains(_cycle) ? _cycle : orderedCycles.first;

    final CompanySubscription? subscription = ref.watch(subscriptionProvider);
    final PlanOffer? selected = _selected;

    // الباقة الحالية: لازم تبان معلّمة في القايمة، وإلا العميل يشوف أسعار
    // ومش عارف هو فين. لو مش موجودة في الكتالوج (باقة قديمة) بنقولها بصراحة
    // ونقترح أقرب باقة معروضة.
    final String? currentLabel = subscription?.planLabel;
    final PlanOffer? currentOffer = matchCurrentOffer(offers, currentLabel);

    String? legacyNote;
    if (currentLabel != null && currentOffer == null && offers.isNotEmpty) {
      final PlanOffer? nearest = nearestOfferByPrice(offers);
      if (nearest != null) {
        legacyNote = 'باقة قديمة مش معروضة للبيع — أقرب باقة ليك هي '
            '${nearest.packageTitle} — ${_priceText(nearest)}';
      }
    }

    // الموبايل بس هو اللي بيطوي الكروت. الشاشة العريضة بتسيب كل حاجة مفتوحة.
    final bool collapsible = context.deviceType == DeviceType.mobile;

    final List<Widget> cards = <Widget>[];

    // الباقة الحالية أول سطر في القايمة، متعلّمة «باقتك الحالية». لما تكون
    // مش في الكتالوج بتتعرض كسطر للعرض بس (مش للبيع) ومعاها أقرب باقة.
    if (currentLabel != null && currentOffer == null) {
      cards.add(
        LegacyPlanCard(
          label: currentLabel,
          note: legacyNote,
        ),
      );
    }
    for (final PlanPackage package in packages) {
      final PlanOffer? offer = package.offerFor(cycle);
      if (offer == null) continue;
      cards.add(
        PlanCard(
          offer: offer,
          selected: selected?.code == offer.code,
          collapsible: collapsible,
          expanded: !collapsible || _openCode == offer.code,
          onToggle: () => _toggle(offer),
          onSelect: () => _select(offer),
          isCurrent: currentOffer?.code == offer.code,
          savingPercent:
              cycle == PlanCycle.yearly ? yearlySavingPercent(package) : null,
        ),
      );
    }

    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            children: <Widget>[
              if (subscription?.isExpired ?? false) ...<Widget>[
                const _ExpiredBanner(),
                const SizedBox(height: AppSpacing.s12),
              ],
              if (subscription != null)
                _CurrentSubscriptionCard(subscription: subscription),
              const SizedBox(height: AppSpacing.s20),
              Row(
                children: <Widget>[
                  Icon(
                    Icons.workspace_premium_outlined,
                    size: 20,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Text(
                    'اختر الباقة',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s10),
              if (orderedCycles.length > 1)
                SegmentedButton<PlanCycle>(
                  segments: orderedCycles
                      .map<ButtonSegment<PlanCycle>>(
                        (PlanCycle value) => ButtonSegment<PlanCycle>(
                          value: value,
                          label: Text(value.label),
                        ),
                      )
                      .toList(growable: false),
                  selected: <PlanCycle>{cycle},
                  showSelectedIcon: false,
                  onSelectionChanged: (Set<PlanCycle> selection) {
                    setState(() {
                      _cycle = selection.first;
                      _selected = null;
                      _openCode = null;
                    });
                  },
                ),
              const SizedBox(height: AppSpacing.s14),
              for (final Widget card in cards) card,
              if (offers.every((PlanOffer offer) => offer.limitsSoft))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'الحدود تنبيه مش قفل: لو عدّيت الحد بنبّهك، والبيع مش بيتوقف.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                  ),
                ),
            ],
          ),
        ),
        if (selected != null)
          _SelectionBar(
            offer: selected,
            priceText: _priceText(selected),
            onSend: () => _openConfirmSheet(selected),
          ),
      ],
    );
  }
}

// ============================================================================
// المحتوى
// ============================================================================

class _ExpiredBanner extends StatelessWidget {
  const _ExpiredBanner();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'انتهى اشتراكك — الحساب للقراءة فقط. جدّد لاستعادة البيع والشراء والتعديل.',
        style: TextStyle(
          color: scheme.onErrorContainer,
          fontSize: AppFontSize.f12,
          height: 1.7,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _CurrentSubscriptionCard extends StatelessWidget {
  const _CurrentSubscriptionCard({required this.subscription});

  final CompanySubscription subscription;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final bool expired = subscription.isExpired;
    final Color tone = expired ? scheme.error : AppColors.tealAction;
    final String status =
        expired ? 'منتهي' : (subscription.isTrial ? 'تجريبي' : 'نشط');

    final DateTime? endDate =
        subscription.subscribedUntil ?? subscription.trialEndsAt;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            expired ? Icons.error_outline : Icons.verified_outlined,
            color: tone,
            size: 26,
          ),
          const SizedBox(width: AppSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  subscription.planLabel,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: AppSpacing.s2),
                Text(
                  subscription.isLifetime
                      ? 'مدى الحياة'
                      : (endDate == null
                          ? 'تاريخ الانتهاء غير محدد'
                          : 'ينتهي في ${DateFormat('yyyy/MM/dd').format(endDate)}'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: tone.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              status,
              style: TextStyle(
                color: tone,
                fontSize: AppFontSize.f10_5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// سطر الباقة الحالية لما تكون مش في الكتالوج.
///
/// مش للبيع ومش بتتختار: بتقول للعميل هو فين، وإن فيه باقة أحدث أقرب له.
class LegacyPlanCard extends StatelessWidget {
  const LegacyPlanCard({super.key, required this.label, this.note});

  final String label;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(14),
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
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                const _Tag(
                  text: 'باقتك الحالية',
                  background: AppColors.tealSurface,
                  foreground: AppColors.tealAction,
                ),
              ],
            ),
            if (note != null) ...<Widget>[
              const SizedBox(height: AppSpacing.s6),
              Text(
                note!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class PlanCard extends StatelessWidget {
  const PlanCard({
    super.key,
    required this.offer,
    required this.selected,
    required this.expanded,
    required this.collapsible,
    required this.onToggle,
    required this.onSelect,
    this.savingPercent,
    this.isCurrent = false,
  });

  final PlanOffer offer;
  final bool selected;
  final bool expanded;
  final bool collapsible;
  final VoidCallback onToggle;
  final VoidCallback onSelect;
  final int? savingPercent;

  /// الباقة اللي العميل عليها فعلًا — بتتعلم في القايمة عشان يشوف هو فين.
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          // على الموبايل الدوس بيفتح ويقفل بس. الاختيار زرار جوّه الكارت
          // المفتوح، عشان استعراض باقة مش معناه اختيارها.
          onTap: collapsible ? onToggle : onSelect,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (collapsible)
                  ..._mobileHeader(context)
                else
                  ..._desktopHeader(context),
                if (expanded) ..._body(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // موبايل: سطر واحد فيه الاسم والسعر والسهم، وتحته سطر الحدود المختصر
  // ---------------------------------------------------------------------------

  List<Widget> _mobileHeader(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String summary = _summaryLine();

    return <Widget>[
      Row(
        children: <Widget>[
          Expanded(
            child: Text(
              offer.packageTitle,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          if (isCurrent) ...<Widget>[
            const _Tag(
              text: 'باقتك الحالية',
              background: AppColors.tealSurface,
              foreground: AppColors.tealAction,
            ),
            const SizedBox(width: AppSpacing.s6),
          ],
          if (selected) ...<Widget>[
            const _Tag(
              text: 'مختارة',
              background: AppColors.tealSurface,
              foreground: AppColors.tealAction,
            ),
            const SizedBox(width: AppSpacing.s6),
          ],
          Text(
            _priceLabel(),
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(width: AppSpacing.s6),
          Icon(
            expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
            size: 20,
            color: scheme.outline,
          ),
        ],
      ),
      if (summary.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            summary,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
    ];
  }

  // ---------------------------------------------------------------------------
  // ديسكتوب: كل حاجة مفتوحة، والاختيار بالدايرة
  // ---------------------------------------------------------------------------

  List<Widget> _desktopHeader(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return <Widget>[
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  offer.packageTitle,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                if (isCurrent) ...<Widget>[
                  const SizedBox(height: AppSpacing.s4),
                  const _Tag(
                    text: 'باقتك الحالية',
                    background: AppColors.tealSurface,
                    foreground: AppColors.tealAction,
                  ),
                ],
                if (offer.priceNote != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    offer.priceNote!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Icon(
            selected
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            color: selected ? scheme.primary : scheme.outline,
            size: 20,
          ),
        ],
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // جسم الكارت
  // ---------------------------------------------------------------------------

  List<Widget> _body(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final List<String> meta = <String>[
      if (offer.vatIncluded) 'شامل ضريبة القيمة المضافة',
      if (offer.priceLockMonths != null)
        'تثبيت السعر ${offer.priceLockMonths} شهر',
    ];

    final double? price = offer.price;
    final String symbol = AppCurrency.symbolOf(offer.currency);
    final String per = switch (offer.cycle) {
      PlanCycle.monthly => 'شهريًا',
      PlanCycle.yearly => 'سنويًا',
      PlanCycle.lifetime => 'مرة واحدة',
      null => '',
    };

    return <Widget>[
      if (!collapsible) ...<Widget>[
        const SizedBox(height: AppSpacing.s10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Text(
              price == null
                  ? 'سعر مخصص'
                  : '${AppFormatters.moneyPlain(price)} $symbol',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
            if (price != null && per.isNotEmpty) ...<Widget>[
              const SizedBox(width: AppSpacing.s6),
              Text(
                '/ $per',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ],
      if (meta.isNotEmpty) ...<Widget>[
        const SizedBox(height: AppSpacing.s4),
        Text(
          meta.join(' · '),
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
      if (savingPercent != null) ...<Widget>[
        const SizedBox(height: AppSpacing.s8),
        _Tag(
          text: 'وفّر $savingPercent٪ عن الشهري',
          background: AppColors.tealSurface,
          foreground: AppColors.tealAction,
        ),
      ],
      const SizedBox(height: AppSpacing.s12),
      Divider(height: 1, color: scheme.outlineVariant),
      const SizedBox(height: AppSpacing.s12),
      Wrap(
        spacing: 16,
        runSpacing: 8,
        children: _limitItems(context),
      ),
      if (offer.trialDays != null && offer.trialDays! > 0) ...<Widget>[
        const SizedBox(height: AppSpacing.s10),
        _Tag(
          text: '${offer.trialDays} يوم تجربة',
          background: const Color(0xFFFFF4E0),
          foreground: const Color(0xFF8A5A00),
        ),
      ],
      if (collapsible) ...<Widget>[
        const SizedBox(height: AppSpacing.s12),
        if (selected)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(Icons.check, size: 16, color: scheme.onPrimary),
                const SizedBox(width: AppSpacing.s6),
                Text(
                  'مختارة',
                  style: TextStyle(
                    color: scheme.onPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: AppFontSize.f13,
                  ),
                ),
              ],
            ),
          )
        else
          AppButton(
            label: 'اختيار الباقة',
            expanded: true,
            onPressed: onSelect,
          ),
      ],
    ];
  }

  /// سطر مختصر للكارت المقفول: أهم ثلاث حدود موجودة في الباقة.
  String _summaryLine() {
    final List<String> parts = <String>[];
    final int? users = offer.maxUsers;
    final int? branches = offer.maxBranches;
    final int? invoices = offer.maxInvoicesMonth;

    if (users != null) parts.add('$users مستخدم');
    if (branches != null) parts.add('$branches فرع');
    if (invoices != null) {
      parts.add('${AppFormatters.integer(invoices)} فاتورة/شهر');
    }
    return parts.join(' · ');
  }

  /// السعر في سطر واحد، للكارت المقفول.
  String _priceLabel() {
    final double? price = offer.price;
    if (price == null) return 'سعر مخصص';

    final String symbol = AppCurrency.symbolOf(offer.currency);
    final String per = switch (offer.cycle) {
      PlanCycle.monthly => '/ شهر',
      PlanCycle.yearly => '/ سنة',
      PlanCycle.lifetime => 'مرة واحدة',
      null => '',
    };
    final String amount = '${AppFormatters.moneyPlain(price)} $symbol';
    return per.isEmpty ? amount : '$amount $per';
  }

  List<Widget> _limitItems(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<Widget> items = <Widget>[];

    void addText(String label, String text) {
      items.add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outline,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: AppSpacing.s6),
            Text(
              '$label $text',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    void add(String label, int? value) {
      if (value == null) return;
      addText(label, value == 0 ? 'بدون' : AppFormatters.integer(value));
    }

    // الأجهزة والمنتجات: مفيش أي كود في التطبيق ولا في القاعدة بيفرض حد
    // عليهم (مفيش عدّاد أجهزة، ولا منع إضافة منتج). فـNULL معناها «غير
    // محدودة» — حقيقة وميزة بنقولها، مش سطر ناقص. لو العمود بقى فيه رقم،
    // الرقم هو اللي بيظهر.
    void addUnlimited(String label, int? value) {
      addText(
        label,
        value == null
            ? 'غير محدودة'
            : (value == 0 ? 'بدون' : AppFormatters.integer(value)),
      );
    }

    add('مستخدمون', offer.maxUsers);
    add('فروع', offer.maxBranches);
    add('مناديب', offer.maxReps);
    addUnlimited('أجهزة', offer.maxDevices);
    add('فواتير/شهر', offer.maxInvoicesMonth);
    addUnlimited('منتجات', offer.maxProducts);
    return items;
  }
}

class _Tag extends StatelessWidget {
  const _Tag({
    required this.text,
    required this.background,
    required this.foreground,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: foreground,
          fontSize: AppFontSize.f10_5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.offer,
    required this.priceText,
    required this.onSend,
  });

  final PlanOffer offer;
  final String priceText;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'الباقة المختارة',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  '${offer.label} · $priceText',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s12),
          AppButton(
            label: 'إرسال طلب التجديد',
            icon: Icons.send_outlined,
            onPressed: onSend,
          ),
        ],
      ),
    );
  }
}

class _SelectedSummary extends StatelessWidget {
  const _SelectedSummary({required this.offer, required this.priceText});

  final PlanOffer offer;
  final String priceText;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  offer.label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (offer.vatIncluded)
                  Text(
                    'شامل ضريبة القيمة المضافة',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            priceText,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: scheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _NextSteps extends StatelessWidget {
  const _NextSteps();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    const List<String> steps = <String>[
      'طلبك بيوصل للمنصة بالباقة اللي اخترتها — بالسعر والمدة بالظبط.',
      'فريق المنصة بيتواصل معاك لإتمام الدفع وتأكيده.',
      'أول ما الدفع يتأكد، الاشتراك بيتفعّل ويرجع البيع والشراء.',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (int index = 0; index < steps.length; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: AppFontSize.f10,
                      fontWeight: FontWeight.w800,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    steps[index],
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.7),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
