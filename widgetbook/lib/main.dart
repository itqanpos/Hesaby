// widgetbook/lib/main.dart
//
// كتالوج مكوّنات حسابي. تطبيق منفصل للتطوير فقط.
//   cd widgetbook && flutter pub get && flutter run -d chrome

import 'package:flutter/material.dart';
import 'package:widgetbook/widgetbook.dart';

import 'use_cases/custody_summary_use_cases.dart';
import 'use_cases/pos_cart_use_cases.dart';
import 'use_cases/shared_widgets_use_cases.dart';

void main() {
  runApp(const HesabiWidgetbook());
}

class HesabiWidgetbook extends StatelessWidget {
  const HesabiWidgetbook({super.key});

  @override
  Widget build(BuildContext context) {
    return Widgetbook.material(
      directories: <WidgetbookNode>[
        WidgetbookFolder(
          name: 'نقطة البيع',
          children: <WidgetbookNode>[posCartListComponent()],
        ),
        WidgetbookFolder(
          name: 'العهدة',
          children: <WidgetbookNode>[custodySummaryBarComponent()],
        ),
        WidgetbookFolder(
          name: 'مشترك',
          children: <WidgetbookNode>[
            appButtonComponent(),
            appEmptyViewComponent(),
            appConfirmDialogComponent(),
          ],
        ),
      ],
      addons: <WidgetbookAddon<Object>>[AlignmentAddon()],
    );
  }
}
