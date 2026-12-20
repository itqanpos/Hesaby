// test/desktop_table_open_on_tap_test.dart
//
// البلاغ: صف الجرد في جلسة الجرد بيتفتح بـ Enter بس، والضغط بالماوس على الصف
// أو على خانة «المعدود» مبيعملش حاجة. الجدول المشترك بقى يدعم `openOnTap`
// عشان ضغطة الماوس تفتح الصف زي Enter بالظبط.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/shared/desktop/desktop_kit.dart';

Widget _table({
  required bool openOnTap,
  required ValueChanged<String> onSelect,
  required ValueChanged<String> onOpen,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(
        height: 400,
        child: DesktopDataTable<String>(
          rows: const <String>['a', 'b'],
          columns: <DesktopDataColumn<String>>[
            DesktopDataColumn<String>(
              label: 'الصنف',
              flex: 1,
              cell: (BuildContext context, String row) => Text('صنف $row'),
            ),
          ],
          rowKey: (String row) => row,
          onSelect: onSelect,
          onOpen: onOpen,
          openOnTap: openOnTap,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('ضغطة الماوس بتفتح الصف لما openOnTap مفتوح',
      (WidgetTester tester) async {
    final List<String> selected = <String>[];
    final List<String> opened = <String>[];

    await tester.pumpWidget(_table(
      openOnTap: true,
      onSelect: selected.add,
      onOpen: opened.add,
    ));

    await tester.tap(find.text('صنف b'));
    await tester.pump();

    expect(selected, <String>['b']);
    expect(opened, <String>['b']);
  });

  testWidgets('من غير openOnTap الضغطة بتحدد بس (السلوك القديم)',
      (WidgetTester tester) async {
    final List<String> selected = <String>[];
    final List<String> opened = <String>[];

    await tester.pumpWidget(_table(
      openOnTap: false,
      onSelect: selected.add,
      onOpen: opened.add,
    ));

    await tester.tap(find.text('صنف a'));
    await tester.pump();

    expect(selected, <String>['a']);
    expect(opened, isEmpty);
  });
}
