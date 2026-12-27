// lib/features/products/presentation/widgets/carton_allowed_products_dialog.dart

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/product.dart';

/// وحدة واحدة يختارها المستخدم لصنف مسموح.
typedef CartonUnitChoice = ({String id, String name});

/// ديالوج «الأصناف المسموحة في الكرتونة».
///
/// كل صنف ليه مربع اختيار، ولما يتحدد بيظهر جنبه اختيار وحدته — الوحدة
/// اللي الكاشير هيكتب الكمية بها، واللي المخزون بيتخصم بيها.
///
/// بيرجع معرّف الصنف → معرّف الوحدة، أو `null` لو اتلغى.
Future<Map<String, String>?> showCartonAllowedProductsDialog({
  required BuildContext context,
  required List<Product> products,
  required Map<String, List<CartonUnitChoice>> unitChoices,
  required Map<String, String> initial,
}) {
  final Map<String, String> picked = Map<String, String>.of(initial);

  return showDialog<Map<String, String>>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: const Text('الأصناف المسموحة في الكرتونة'),
      content: SizedBox(
        width: 360,
        height: 420,
        child: StatefulBuilder(
          builder: (BuildContext context, StateSetter setLocal) => ListView(
            children: <Widget>[
              for (final Product product in products)
                Row(
                  children: <Widget>[
                    Checkbox(
                      value: picked.containsKey(product.id),
                      onChanged: (bool? value) => setLocal(() {
                        if (value ?? false) {
                          picked[product.id] =
                              unitChoices[product.id]!.first.id;
                        } else {
                          picked.remove(product.id);
                        }
                      }),
                    ),
                    Expanded(
                      child: Text(product.name,
                          style:
                              const TextStyle(fontSize: AppFontSize.f13)),
                    ),
                    if (picked.containsKey(product.id))
                      DropdownButton<String>(
                        isDense: true,
                        value: picked[product.id],
                        underline: const SizedBox.shrink(),
                        // ستايل من الثيم عشان خط العربي يفضل هو نفسه.
                        style: DefaultTextStyle.of(context)
                            .style
                            .copyWith(fontSize: AppFontSize.f13),
                        items: <DropdownMenuItem<String>>[
                          for (final CartonUnitChoice unit
                              in unitChoices[product.id]!)
                            DropdownMenuItem<String>(
                              value: unit.id,
                              child: Text(unit.name),
                            ),
                        ],
                        onChanged: (String? unitId) => setLocal(() {
                          if (unitId != null) picked[product.id] = unitId;
                        }),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(picked),
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}
