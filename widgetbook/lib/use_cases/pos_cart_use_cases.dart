// widgetbook/lib/use_cases/pos_cart_use_cases.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_list.dart';
import 'package:widgetbook/widgetbook.dart';

PosCartLine _line(String name, String unit, double qty, double price) =>
    PosCartLine(
      productId: name,
      productName: name,
      unitId: unit,
      unitName: unit,
      conversionFactor: 1,
      quantity: qty,
      unitPrice: price,
    );

class _FixedCart extends PosCartNotifier {
  _FixedCart(this._cart);

  final PosCart _cart;

  @override
  PosCart build() => _cart;
}

/// السلة الحقيقية بس بمزوّد ثابت — مفيش بيانات من القاعدة في الكتالوج.
Widget _cartWith(PosCart cart) => ProviderScope(
      overrides: <Override>[
        posCartProvider.overrideWith(() => _FixedCart(cart)),
      ],
      child: const Scaffold(body: PosCartList()),
    );

WidgetbookComponent posCartListComponent() => WidgetbookComponent(
      name: 'سلة نقطة البيع',
      useCases: <WidgetbookUseCase>[
        WidgetbookUseCase(
          name: 'فاضية',
          builder: (BuildContext context) =>
              _cartWith(const PosCart(lines: <PosCartLine>[])),
        ),
        WidgetbookUseCase(
          name: '3 سطور',
          builder: (BuildContext context) => _cartWith(
            PosCart(
              lines: <PosCartLine>[
                _line('أرز بسمتي', 'كيلو', 2, 38.50),
                _line('لبن كامل الدسم 1 لتر', 'علبة', 3, 115.50),
                _line('سكر ناعم 1 كجم', 'كيس', 1, 42),
              ],
            ),
          ),
        ),
      ],
    );
