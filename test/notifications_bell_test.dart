// test/notifications_bell_test.dart
//
// جرس الإشعارات: بيوري عدد غير المقروء، وبيختفي لما يبقى صفر، وبيسقّف
// العدّاد عند 99+ بدل ما يعرض رقم طويل.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/notifications/presentation/providers/notifications_providers.dart';
import 'package:hesabi/features/notifications/presentation/widgets/notifications_bell.dart';

Widget _bell(int unread) {
  return ProviderScope(
    overrides: <Override>[
      unreadNotificationsCountProvider.overrideWith((ref) async => unread),
    ],
    child: const MaterialApp(
      home: Scaffold(
        appBar: AppBar(
          actions: <Widget>[NotificationsBell()],
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('بيوري عدد الإشعارات غير المقروءة', (WidgetTester tester) async {
    await tester.pumpWidget(_bell(3));
    await tester.pumpAndSettle();

    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('مابيعرضش صفر لما كل حاجة مقروءة', (WidgetTester tester) async {
    await tester.pumpWidget(_bell(0));
    await tester.pumpAndSettle();

    expect(find.text('0'), findsNothing);
    expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
  });

  testWidgets('بيسقّف العدّاد عند 99+', (WidgetTester tester) async {
    await tester.pumpWidget(_bell(140));
    await tester.pumpAndSettle();

    expect(find.text('99+'), findsOneWidget);
  });
}
