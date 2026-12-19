// lib/features/warehouse_transfer/domain/entities/warehouse_option.dart

import 'package:equatable/equatable.dart';

/// مخزن زي ما جاي من `admin_list_warehouses`.
///
/// التحويل بين المخازن بيتعامل مع `kind = 'main'` بس؛ مخزن العهدة ليه مساره
/// الخاص (`custody_transfer_stock`).
class WarehouseOption extends Equatable {
  const WarehouseOption({
    required this.id,
    required this.name,
    required this.kind,
    this.branchId,
    this.isDefault = false,
  });

  final String id;
  final String name;
  final String kind;
  final String? branchId;

  /// المخزن الافتراضي للفرع (`warehouses.is_default`).
  ///
  /// القاعدة القديمة كانت بتعتبر الأقدم افتراضي؛ العمود ده بيخلي الاختيار
  /// صريح. لو القاعدة لسه ما فيهاش العمود، القيمة بتفضل false وترتيب
  /// `created_at` هو اللي بيحكم.
  final bool isDefault;

  bool get isMain => kind == 'main';

  factory WarehouseOption.fromMap(Map<String, dynamic> map) {
    return WarehouseOption(
      id: map['id'] as String,
      name: (map['name'] as String?) ?? '',
      kind: (map['kind'] as String?) ?? '',
      branchId: map['branch_id'] as String?,
      isDefault: (map['is_default'] as bool?) ?? false,
    );
  }

  /// المخازن اللي ينفع نحوّل منها/إليها: رئيسية، ومش المخزن التاني المختار.
  static List<WarehouseOption> selectable(
    List<WarehouseOption> all, {
    String? excludeId,
  }) {
    return all
        .where((WarehouseOption w) => w.isMain && w.id != excludeId)
        .toList(growable: false);
  }

  @override
  List<Object?> get props => <Object?>[id, name, kind, branchId, isDefault];
}
