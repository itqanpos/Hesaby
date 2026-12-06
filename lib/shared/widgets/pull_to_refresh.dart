// lib/shared/widgets/pull_to_refresh.dart

import 'package:flutter/material.dart';

/// Marks a subtree as living inside a [PullToRefresh].
///
/// Shared message widgets (for example `AppEmptyView`) use it to make
/// themselves scrollable, so a pull still reaches the indicator on a page
/// where there is nothing to scroll.
class PullToRefreshScope extends InheritedWidget {
  const PullToRefreshScope({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PullToRefreshScope>() != null;

  @override
  bool updateShouldNotify(PullToRefreshScope oldWidget) => false;
}

/// Pull-to-refresh wrapper used instead of a refresh button in the AppBar.
///
/// One affordance per screen: swiping down on the page content reloads the
/// same data the old refresh icon button reloaded, so the button was removed
/// wherever this wrapper covers it.
///
/// [onRefresh] must complete when the reload is done, otherwise the spinner
/// stays on screen.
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
    return PullToRefreshScope(
      child: RefreshIndicator(
        onRefresh: onRefresh,
        child: child,
      ),
    );
  }
}
