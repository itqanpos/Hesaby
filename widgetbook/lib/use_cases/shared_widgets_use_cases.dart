// widgetbook/lib/use_cases/shared_widgets_use_cases.dart

import 'package:flutter/material.dart';
import 'package:hesabi/shared/widgets/app_empty.dart';
import 'package:widgetbook/widgetbook.dart';

WidgetbookComponent appEmptyViewComponent() => WidgetbookComponent(
      name: 'حالة فاضية',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'افتراضي',
          builder: (BuildContext context) => const Scaffold(
            body: AppEmptyView(
              icon: Icons.inventory_2_outlined,
              title: 'مفيش أصناف',
              message: 'ضيف صنف عشان يظهر هنا.',
            ),
          ),
        ),
      ],
    );

WidgetbookComponent appButtonComponent() => WidgetbookComponent(
      name: 'زر أساسي',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'مفعّل',
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: FilledButton(onPressed: () {}, child: const Text('حفظ')),
            ),
          ),
        ),
        WidgetbookUseCase(
          name: 'مقفول',
          builder: (BuildContext context) => const Scaffold(
            body: Center(
              child: FilledButton(onPressed: null, child: Text('حفظ')),
            ),
          ),
        ),
      ],
    );

WidgetbookComponent appConfirmDialogComponent() => WidgetbookComponent(
      name: 'دايلوج تأكيد',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'حذف',
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: AlertDialog(
                title: const Text('حذف المسودة؟'),
                content: const Text('مش هينفع ترجع بعد الحذف.'),
                actions: <Widget>[
                  TextButton(onPressed: () {}, child: const Text('رجوع')),
                  FilledButton(onPressed: () {}, child: const Text('حذف')),
                ],
              ),
            ),
          ),
        ),
      ],
    );
