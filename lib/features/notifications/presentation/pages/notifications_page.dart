// lib/features/notifications/presentation/pages/notifications_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/dialogs/app_confirm_dialog.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../../app_update/domain/app_release.dart';
import '../../../app_update/presentation/widgets/update_download_sheet.dart';
import '../../data/app_scope.dart';
import '../../data/models/company_notification.dart';
import '../providers/notifications_providers.dart';
import '../widgets/push_enable_card.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../app/theme/app_colors.dart';

/// The notification inbox of the current company.
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  /// عرض الإشعارات اللي المستخدم ما قراهاش بس.
  bool _onlyUnread = false;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<CompanyNotification>> notificationsAsync =
        ref.watch(notificationsProvider);

    final bool desk = isDeskLayout(context);
    return AppShell(
      // الإجراء في الهيدر الموحّد بدل أيقونة الشاشة — نفس الشكل على كل
      // المقاسات، والقايمة هي اللي بتقرر زرار ولا أيقونة.
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.done_all,
          label: 'تعليم الكل كمقروء',
          onSelected: () => _markAllRead(context, ref),
        ),
        PageAction(
          icon: Icons.delete_sweep_outlined,
          label: 'مسح الكل',
          onSelected: () => _dismissAll(context, ref),
        ),
      ],
      appBar: AppBar(title: const Text('الإشعارات')),
      hideAppBar: desk,
      constrainContentWidth: !desk,
      applyHorizontalPadding: !desk,
      body: Column(
        children: <Widget>[
          if (desk)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s8),
              child: Row(
                children: <Widget>[
                  Text(
                    'الإشعارات',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _markAllRead(context, ref),
                    icon: const Icon(Icons.done_all, size: 18),
                    label: const Text('تعليم الكل كمقروء'),
                  ),
                  const SizedBox(width: AppSpacing.s4),
                  TextButton.icon(
                    onPressed: () => _dismissAll(context, ref),
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text('مسح الكل'),
                  ),
                ],
              ),
            ),
          const PushEnableCard(app: 'hesaby'),
          _filterBar(),
          Expanded(
            child: PullToRefresh(
              onRefresh: () =>
                  ref.read(notificationsProvider.notifier).refresh(),
              child: notificationsAsync.when(
                loading: () => const AppLoader(),
                error: (Object error, StackTrace _) => AppErrorView(
                  title: 'تعذّر تحميل الإشعارات',
                  message: _errorMessage(error),
                  retryLabel: 'إعادة المحاولة',
                  onRetry: () =>
                      ref.read(notificationsProvider.notifier).refresh(),
                ),
                data: (List<CompanyNotification> all) {
                  // الفلتر محلي على القايمة المحمّلة: مفيش طلب جديد للسيرفر
                  // لما المستخدم يبدّل بين «الكل» و«غير مقروء».
                  final List<CompanyNotification> notifications = _onlyUnread
                      ? <CompanyNotification>[
                          for (final CompanyNotification notification in all)
                            if (!notification.isRead) notification,
                        ]
                      : all;
                  if (notifications.isEmpty) {
                    return AppEmptyView(
                      icon: Icons.notifications_none,
                      title: _onlyUnread
                          ? 'مفيش إشعارات غير مقروءة'
                          : 'لا توجد إشعارات',
                      message: _onlyUnread
                          ? 'كل الإشعارات اتقرت. اختار «الكل» تشوفها تاني.'
                          : 'ستظهر هنا تنبيهات المخزون والفواتير الآجلة '
                              'وقرب انتهاء الاشتراك.',
                    );
                  }
                  final Widget list = ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
                    itemCount: notifications.length,
                    separatorBuilder: (BuildContext _, int __) =>
                        const Divider(height: 1),
                    itemBuilder: (BuildContext context, int index) =>
                        NotificationTile(
                      notification: notifications[index],
                      onTap: () => _open(context, ref, notifications[index]),
                      onDismiss: () =>
                          _dismiss(context, ref, notifications[index]),
                      onDownload: notifications[index].type == 'app_update'
                          ? () => _downloadUpdate(
                                context, ref, notifications[index])
                          : null,
                    ),
                  );
                  // الويندوز: عمود واحد بعرض مقروء في وسط الشاشة بدل ما
                  // السطور تتمدد على 1400 بكسل.
                  if (!desk) return list;
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 980),
                      child: list,
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// شريط الفلتر: الكل / غير مقروء.
  Widget _filterBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s14,
        AppSpacing.s8,
        AppSpacing.s14,
        0,
      ),
      child: Row(
        children: <Widget>[
          ChoiceChip(
            label: const Text('الكل'),
            selected: !_onlyUnread,
            onSelected: (bool _) => setState(() => _onlyUnread = false),
          ),
          const SizedBox(width: AppSpacing.s8),
          ChoiceChip(
            label: const Text('غير مقروء'),
            selected: _onlyUnread,
            onSelected: (bool _) => setState(() => _onlyUnread = true),
          ),
        ],
      ),
    );
  }

  /// يمسح إشعار واحد من صندوق المستخدم الحالي (باقي الشركة مش متأثرة).
  Future<void> _dismiss(
    BuildContext context,
    WidgetRef ref,
    CompanyNotification notification,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    try {
      await ref.read(notificationsProvider.notifier).dismiss(notification.id);
      showAppMessageWith(messenger, scheme, 'تم مسح الإشعار.');
    } on Object {
      showAppErrorWith(messenger, scheme, 'تعذّر مسح الإشعار.');
    }
  }

  /// يمسح كل إشعارات الشركة من صندوق المستخدم الحالي، بعد تأكيد.
  Future<void> _dismissAll(BuildContext context, WidgetRef ref) async {
    final bool ok = await AppConfirmDialog.show(
      context,
      title: 'مسح كل الإشعارات',
      message: 'هتتشال كل الإشعارات من صندوقك إنت بس. '
          'باقي الموظفين هيفضلوا شايفينها.',
      confirmLabel: 'مسح',
      cancelLabel: 'إلغاء',
      isDestructive: true,
    );
    if (!ok || !context.mounted) return;

    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    try {
      final int removed =
          await ref.read(notificationsProvider.notifier).dismissAll();
      showAppMessageWith(
        messenger,
        scheme,
        removed > 0 ? 'تم مسح $removed إشعار.' : 'مفيش إشعارات تتمسح.',
      );
    } on Object {
      showAppErrorWith(messenger, scheme, 'تعذّر مسح الإشعارات.');
    }
  }

  Future<void> _markAllRead(BuildContext context, WidgetRef ref) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    try {
      final int marked =
          await ref.read(notificationsProvider.notifier).markAllRead();
      showAppMessageWith(messenger, scheme, marked > 0
                  ? 'تم تعليم $marked إشعار كمقروء.'
                  : 'كل الإشعارات مقروءة.');
    } on Object {
      showAppErrorWith(messenger, scheme, 'تعذّر تعليم الإشعارات كمقروءة.');
    }
  }

  /// Marks the row read and opens the screen it points at, when it has one.
  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    CompanyNotification notification,
  ) async {
    if (!notification.isRead) {
      await ref.read(notificationsProvider.notifier).markRead(notification.id);
    }
    if (!context.mounted) return;

    // إشعار التحديث مالوش شاشة: الضغط عليه بيفتح التنزيل الداخلي مباشرة.
    if (notification.type == 'app_update') {
      await _downloadUpdate(context, ref, notification);
      return;
    }

    final String? routeName = _routeName(notification.route);
    if (routeName == null) {
      // إشعار مالوش شاشة معروفة (نوع جديد من السيرفر قبل ما التطبيق يعرفه).
      // الدوسة كانت بتحصل ومفيش أي حاجة بتظهر، فالمستخدم يفتكر الشاشة بايظة.
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      final ColorScheme scheme = Theme.of(context).colorScheme;
      showAppErrorWith(
        messenger,
        scheme,
        'الإشعار ده مالوش شاشة مرتبطة في النسخة الحالية من التطبيق.',
      );
      return;
    }
    await context.pushNamed(routeName);
  }

  /// بينزّل تحديث التطبيق **جوه التطبيق** (تقدم + إلغاء + تسطيب).
  ///
  /// مش بيفتح المتصفح: الضغط على إشعار التحديث أو زرار «تحديث الآن» بيوصل
  /// هنا، والرابط بيتقرا من صف الإصدار عشان الرابط المصحّح يوصل للكل من غير
  /// ما نعيد كتابة الإشعارات اللي اتبعتت.
  Future<void> _downloadUpdate(
    BuildContext context,
    WidgetRef ref,
    CompanyNotification notification,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String? releaseId = notification.entityId;
    if (releaseId == null) {
      showAppErrorWith(messenger, scheme, 'تعذّر العثور على بيانات التحديث.');
      return;
    }

    AppRelease? release;
    try {
      release = await ref
          .read(notificationsRepositoryProvider)
          .appReleaseById(releaseId);
    } on Object {
      release = null;
    }
    if (!context.mounted) return;

    if (release == null || !release.hasDownloadUrl) {
      showAppErrorWith(
        messenger,
        scheme,
        'هذا الإصدار بلا رابط تحميل صالح. تواصل مع الدعم.',
      );
      return;
    }

    // الإشعار ممكن يشاور على إصدار التطبيق التاني (إشعار قديم اتسلّم قبل ما
    // نطاق التطبيقات يتصلح). تحميل رابطه جوه حسابي معناه تنزيل نسخة مش
    // بتاعته، فبنقفلها هنا كمان مش بس في الاستعلام.
    if (!notificationVisibleInApp(release.app)) {
      showAppErrorWith(
        messenger,
        scheme,
        'الإشعار ده بيخص تطبيق تاني — مش هينزّل هنا. تحديثات حسابي بتوصلك لوحدها.',
      );
      return;
    }

    await showAppUpdateSheet(context, release: release);
  }

  /// The notification stores the app route *name*, so a screen that is renamed
  /// or removed only loses the jump instead of breaking the inbox.
  static String? _routeName(String? route) {
    switch (route) {
      case 'inventory':
        return AppRouter.inventoryName;
      case 'sales':
        return AppRouter.salesName;
      case 'subscription':
        return AppRouter.subscriptionName;
      case 'custody-requests':
        return AppRouter.custodyRequestsName;
      case 'shifts':
        return AppRouter.shiftsName;
      // وجهات كانت بترجع null (دوسة ميتة) قبل كده.
      case 'payables':
      case 'suppliers':
        return AppRouter.reportPayablesName;
      case 'receivables':
      case 'customers':
        return AppRouter.reportReceivablesName;
      case 'reports':
        return AppRouter.reportsName;
      case 'cash':
        return AppRouter.cashRegisterName;
      default:
        return null;
    }
  }

  static String _errorMessage(Object error) {
    final String text = error.toString();
    if (text.contains('PGRST202') ||
        text.contains('Could not find the function') ||
        text.contains('does not exist')) {
      return 'الإشعارات غير مفعّلة على قاعدة البيانات بعد. '
          'لازم تتشغّل migration 202612080001 مرة واحدة.';
    }
    return 'تعذّر تحميل الإشعارات. اسحب لأسفل للمحاولة مرة أخرى.';
  }
}

// ============================================================================
// Row
// ============================================================================

class NotificationTile extends StatelessWidget {
  const NotificationTile({
    required this.notification,
    required this.onTap,
    this.onDismiss,
    this.onDownload,
  });

  final CompanyNotification notification;
  final VoidCallback onTap;

  /// يمسح الصف من صندوق المستخدم الحالي.
  final VoidCallback? onDismiss;

  /// Set for `app_update` rows: opens the release's direct download link.
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color accent = _accent(scheme, notification.severity);
    final bool unread = !notification.isRead;

    return ListTile(
      onTap: onTap,
      trailing: onDismiss == null
          ? null
          : IconButton(
              tooltip: 'مسح',
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: onDismiss,
            ),
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: accent.withValues(alpha: 0.12),
        child: Icon(_icon(notification.type), color: accent, size: 20),
      ),
      title: Row(
        children: <Widget>[
          // نقطة «غير مقروء» جنب العنوان مباشرة، مش في آخر الصف: في RTL
          // كانت بتطلع على أقصى الشمال منفصلة عن نص الإشعار.
          if (unread)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: scheme.error,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          Expanded(
            child: Text(
              notification.title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: unread ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (_bodyText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s2),
              child: Text(_bodyText, style: theme.textTheme.bodySmall),
            ),
          if (onDownload != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s8),
              child: AppButton(
                label: 'تحديث الآن',
                icon: Icons.download,
                size: AppButtonSize.small,
                onPressed: onDownload,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s4),
            child: Text(
              AppFormatters.relative(notification.createdAt),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// نص الإشعار. إشعار التحديث بيحمل اللينك في آخره للاستخدام من برّه
  /// التطبيق؛ جوه التطبيق بنشيله لأن الضغط بقى بينزّل بنفسه، ولينك طويل في
  /// النص بيوهم المستخدم إنه لازم ينسخه ويفتحه في المتصفح.
  String get _bodyText {
    final String raw = notification.body ?? '';
    if (raw.isEmpty) return raw;
    if (notification.type != 'app_update') return raw;
    final int at = raw.indexOf('http');
    final String head = at > 0 ? raw.substring(0, at) : raw;
    return head.replaceAll(RegExp(r'[·\-\s]+$'), '').trim();
  }

  static Color _accent(ColorScheme scheme, NotificationSeverity severity) {
    switch (severity) {
      case NotificationSeverity.critical:
        return scheme.error;
      case NotificationSeverity.warning:
        return AppColors.warning;
      case NotificationSeverity.info:
        return scheme.primary;
    }
  }

  static IconData _icon(String type) {
    switch (type) {
      case 'low_stock':
        return Icons.inventory_2_outlined;
      case 'out_of_stock':
        return Icons.remove_shopping_cart_outlined;
      case 'unpaid_sales':
        return Icons.receipt_long_outlined;
      case 'sale_created':
        return Icons.point_of_sale_outlined;
      case 'purchase_created':
        return Icons.shopping_cart_outlined;
      case 'subscription_expiring':
        return Icons.event_busy_outlined;
      case 'app_update':
        return Icons.system_update;
      default:
        return Icons.notifications_none;
    }
  }
}
