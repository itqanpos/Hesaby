// lib/features/pos/presentation/providers/pos_stock_live_provider.dart

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/logger.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../warehouses/presentation/providers/pos_warehouse_provider.dart';

/// شبكة أمان: تحديث دوري لشارة الكمية طول ما الشاشة ظاهرة.
///
/// الاشتراك اللحظي (لو الشاشة اللي بتكتب مش هي اللي فاتحة) هو الأساس، لكن لو
/// الجدول مش في publication بتاع Realtime أو القناة وقعت، الأرقام هتفضل قديمة
/// لحد ما حد يعمل reload. النبضة دي بتقفل الحالة: نداء واحد كل دقيقة، وبس
/// والشاشة ظاهرة (مش في الخلفية ولا وشاشة تانية فوقها).
const Duration kPosStockPollInterval = Duration(seconds: 60);

/// بينفّض مزوّدين الاتنين اللي شارة الكمية بتقرا منهم.
///
/// بياخد دالة الإبطال نفسها (مش `Ref`) عشان تشتغل من `Ref` ومن `WidgetRef`.
void invalidatePosStockProviders(void Function(ProviderOrFamily) invalidate) {
  invalidate(posStockMapProvider);
  invalidate(warehouseStockProvider);
}

/// تنفيذ الاشتراك اللحظي: كل حركة مخزون على الفرع بتتنفّض بعدها الشارة.
///
/// الكارت في نقطة البيع بيقرا `warehouse_balances` (view على دفتر الحركات)،
/// وRealtime مابيبعتش تغييرات الـviews — فالاشتراك على `stock_movements` نفسها
/// (الجدول اللي الـview بتتقرا منه)، ومحدود بالفرع. لو الفاتورة اتعملت من تاب
/// تاني أو جهاز تاني، الحدث هو اللي بيوصل هنا.
///
/// مش محتاجين بيانات الصف: الحدث نفسه هو الإشارة، والقراءة بعدها بترجع الأرقام
/// الصح. عشان كده مفيش أي اعتماد على شكل الـpayload.
class PosStockLiveSubscription {
  PosStockLiveSubscription({
    required this.client,
    required this.branchId,
    required this.onFlush,
  });

  /// `null` في التستات: الاشتراك بيتشال وبيتنفّض بس (debounce) من غير شبكة.
  final SupabaseClient? client;
  final String branchId;

  /// اللي بيتنفّذ بعد ما الأحداث تتجمّع (إبطال مزوّدات الشارة).
  final void Function() onFlush;

  RealtimeChannel? _channel;
  Timer? _pending;
  bool _disposed = false;

  /// الحدث وصل: نجمع كل اللي بيحصل في نفس الثانية في تحديث واحد.
  void onStockChanged() {
    if (_disposed) return;
    _pending?.cancel();
    _pending = Timer(const Duration(milliseconds: 600), () {
      if (_disposed) return;
      onFlush();
    });
  }

  /// بيفتح القناة. بيرجّع `false` لو مفيش قناة (مش هنقدر نعتمد عليها).
  bool start() {
    final SupabaseClient? client = this.client;
    if (client == null) return false;
    try {
      _channel = client
          .channel('pos-stock:$branchId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'stock_movements',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'branch_id',
              value: branchId,
            ),
            callback: (PostgresChangePayload payload) => onStockChanged(),
          )
          .subscribe();
      AppLogger.info('POS stock realtime channel opened for $branchId');
      return true;
    } on Object catch (error, stackTrace) {
      AppLogger.warning('تعذّر فتح اشتراك حركة المخزون: $error');
      AppLogger.error('pos-stock-realtime', error, stackTrace);
      return false;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pending?.cancel();
    final RealtimeChannel? channel = _channel;
    _channel = null;
    final SupabaseClient? client = this.client;
    if (channel != null && client != null) {
      client.removeChannel(channel);
      AppLogger.info('POS stock realtime channel closed for $branchId');
    }
  }
}

/// اشتراك لحظي على حركات مخزون الفرع — شغال طول ما شاشة نقطة البيع مفتوحة.
final AutoDisposeProvider<void> posStockLiveProvider =
    Provider.autoDispose<void>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  final CompanyContextState context = ref.watch(companyContextProvider);
  final String? branchId = context.currentBranch?.id;

  if (client == null || branchId == null || branchId.isEmpty) return;

  final PosStockLiveSubscription subscription = PosStockLiveSubscription(
    client: client,
    branchId: branchId,
    onFlush: () => invalidatePosStockProviders(ref.invalidate),
  );
  subscription.start();

  ref.onDispose(subscription.dispose);
});
