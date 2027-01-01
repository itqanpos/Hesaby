// lib/features/cash/data/treasury_cache.dart
//
// خزنة الشركة على الجهاز.
//
// الكاشير بيفتح «الخزنة» عشان يعرف معاه كام قبل ما يفتح الدرج. أوفلاين كانت
// الشاشة بتقع أو تفضل فاضية، وهو محتاج الرقم ده أكتر من أي حاجة تانية.
//
// القاعدة هنا: قراءة ناجحة بتتحفظ، وقراءة فاشلة (نت مقطوع) بترجع آخر نسخة
// محفوظة. لو مفيش نسخة، الخطأ بيطلع زي الأول — «مفيش رقم» أصدق من رقم
// مخترع.

import '../../../core/cache/json_local_cache.dart';
import '../domain/entities/cash_entities.dart';

/// بادئة الكاش في [JsonLocalCache].
const String treasuryCachePrefix = 'treasury';

List<Map<String, Object?>> encodeTreasuryBalances(
  List<TreasuryBalance> balances,
) =>
    <Map<String, Object?>>[
      for (final TreasuryBalance balance in balances)
        <String, Object?>{
          'treasury_id': balance.treasuryId,
          'name': balance.name,
          'kind': balance.kind,
          'cash_account_id': balance.cashAccountId,
          'balance': balance.balance,
          'sales_rep_name': balance.salesRepName,
          'branch_id': balance.branchId,
        },
    ];

List<TreasuryBalance> decodeTreasuryBalances(
  List<Map<String, dynamic>> rows,
) =>
    <TreasuryBalance>[
      for (final Map<String, dynamic> row in rows)
        TreasuryBalance(
          treasuryId: row['treasury_id'] as String?,
          name: (row['name'] as String?) ?? '',
          kind: (row['kind'] as String?) ?? 'main',
          cashAccountId: row['cash_account_id'] as String?,
          balance: (row['balance'] as num?)?.toDouble() ?? 0,
          salesRepName: row['sales_rep_name'] as String?,
          branchId: row['branch_id'] as String?,
        ),
    ];
