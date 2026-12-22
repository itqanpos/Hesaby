import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/data/models/sale_models.dart';

Map<String, dynamic> _row({Object? latitude, Object? longitude}) {
  return <String, dynamic>{
    'id': 'c1',
    'company_id': 'co1',
    'name': 'أحمد محمود',
    'balance': 0,
    'is_active': true,
    'created_at': '2026-12-01T10:00:00Z',
    'updated_at': '2026-12-01T10:00:00Z',
    'latitude': latitude,
    'longitude': longitude,
  };
}

void main() {
  test('الإحداثيات بتوصل من الصف للكيان زي ما هي', () {
    final CustomerModel model = CustomerModel.fromMap(
      _row(latitude: 31.040948, longitude: 31.378470),
    );

    expect(model.latitude, 31.040948);
    expect(model.longitude, 31.378470);
    expect(model.toEntity().hasLocation, isTrue);
    expect(model.toEntity().latitude, 31.040948);
    expect(model.toEntity().longitude, 31.378470);
  });

  test('عميل من غير موقع يفضل null — مش صفر', () {
    final CustomerModel model = CustomerModel.fromMap(_row());

    expect(model.latitude, isNull);
    expect(model.longitude, isNull);
    expect(model.toEntity().latitude, isNull);
    expect(model.toEntity().longitude, isNull);
    expect(model.toEntity().hasLocation, isFalse);
  });

  test('صفر إحداثي حقيقي مش بيتحول لـnull', () {
    // خط الاستواء/جرينتش قيمة صحيحة، و«مفيش موقع» حالة تانية خالص.
    final CustomerModel model =
        CustomerModel.fromMap(_row(latitude: 0, longitude: 0));

    expect(model.latitude, 0);
    expect(model.longitude, 0);
    expect(model.toEntity().hasLocation, isTrue);
  });
}
