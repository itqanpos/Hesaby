// lib/shared/widgets/app_empty.dart
import 'package:flutter/material.dart';

import 'pull_to_refresh.dart';
import '../../../app/theme/app_colors.dart';

/// Standard empty state used across HESABI.
class AppEmptyView extends StatelessWidget {
  const AppEmptyView({
    super.key,
    required this.message,
    this.title,
    this.icon = Icons.inbox_outlined,
    this.action,
  });

  final String message;
  final String? title;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String? titleText = title;
    final Widget? actionWidget = action;

    final Widget content = Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 56, color: scheme.outline),
            const SizedBox(height: AppSpacing.s16),
            if (titleText != null)
              Text(
                titleText,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
            if (titleText != null) const SizedBox(height: AppSpacing.s8),
            Text(
              message,
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (actionWidget != null) const SizedBox(height: AppSpacing.s24),
            if (actionWidget != null) actionWidget,
          ],
        ),
      ),
    );

    // Inside a PullToRefresh the message has to scroll, otherwise a pull on an
    // empty page never reaches the indicator.
    if (!PullToRefreshScope.of(context)) {
      return content;
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (!constraints.hasBoundedHeight) {
          return content;
        }
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: content,
          ),
        );
      },
    );
  }
}
