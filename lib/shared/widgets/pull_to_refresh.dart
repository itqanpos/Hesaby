// lib/shared/widgets/pull_to_refresh.dart

import 'package:flutter/material.dart';

/// Pull-to-refresh wrapper used instead of a refresh button in the AppBar.
///
/// One affordance per screen: swiping down on the page content reloads the
/// same data the old refresh icon button reloaded, so the button was
/// removed wherever this wrapper covers it.
///
/// [onRefresh] must complete when the reload is done, otherwise the
/// spinner stays on screen.
class PullToRefresh extends StatelessWidget {
  const PullToRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: child,
    );
  }
}
