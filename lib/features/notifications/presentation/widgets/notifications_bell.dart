// lib/features/notifications/presentation/widgets/notifications_bell.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../providers/notifications_providers.dart';
import '../../../../app/theme/app_colors.dart';

/// App-bar bell that opens the notification inbox.
///
/// The badge shows the unread count of the current company and disappears at
/// zero, so a company with nothing to report gets a plain bell instead of a
/// "0".
///
/// The count is refreshed when the app comes back from the background, because
/// a phone that was closed for a while has no Realtime connection and would
/// otherwise keep showing the count it had when it went to sleep.
class NotificationsBell extends ConsumerStatefulWidget {
  const NotificationsBell({super.key});

  @override
  ConsumerState<NotificationsBell> createState() => _NotificationsBellState();
}

class _NotificationsBellState extends ConsumerState<NotificationsBell>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    ref.invalidate(unreadNotificationsCountProvider);
    ref.invalidate(notificationsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final int unread =
        ref.watch(unreadNotificationsCountProvider).valueOrNull ?? 0;
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return IconButton(
      tooltip: unread > 0 ? '$unread إشعار غير مقروء' : 'الإشعارات',
      icon: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          const Icon(Icons.notifications_outlined),
          if (unread > 0)
            PositionedDirectional(
              end: -6,
              top: -6,
              child: _UnreadBadge(
                count: unread,
                background: scheme.error,
                foreground: scheme.onError,
              ),
            ),
        ],
      ),
      onPressed: () async {
        await context.pushNamed(AppRouter.notificationsName);
        ref.invalidate(unreadNotificationsCountProvider);
      },
    );
  }
}

/// Small circular counter badge.
class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({
    required this.count,
    required this.background,
    required this.foreground,
  });

  final int count;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final String label = count > 99 ? '99+' : '$count';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Theme.of(context).colorScheme.surface,
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        child: Text(
          label,
          style: TextStyle(
            color: foreground,
            fontSize: AppFontSize.f10,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}
