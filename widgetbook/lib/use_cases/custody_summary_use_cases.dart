// widgetbook/lib/use_cases/custody_summary_use_cases.dart

import 'package:flutter/material.dart';
import 'package:hesabi/features/custody/presentation/widgets/custody_delivery_summary.dart';
import 'package:widgetbook/widgetbook.dart';

WidgetbookComponent custodySummaryBarComponent() => WidgetbookComponent(
      name: 'ملخص تسليم العهدة',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'فاضي',
          builder: (BuildContext context) => const Scaffold(
            body: Column(
              children: <Widget>[
                Expanded(child: SizedBox()),
                CustodyDeliverySummaryBar(lines: 0, units: 0),
              ],
            ),
          ),
        ),
        WidgetbookUseCase(
          name: '19 صنف',
          builder: (BuildContext context) => const Scaffold(
            body: Column(
              children: <Widget>[
                Expanded(child: SizedBox()),
                CustodyDeliverySummaryBar(lines: 19, units: 78),
              ],
            ),
          ),
        ),
      ],
    );
