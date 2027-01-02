// lib/shared/widgets/offline_cache_warmer.dart
//
// تسخين كاش الأوفلاين بعد أول فتحة أونلاين.
//
// المشكلة اللي ظهرت في التجربة: كل كاش بيتكتب **لما الشاشة اللي بتقراه
// تتفتح**. جهاز اشتغل أونلاين أسبوع، بس الكاشير ما فتحش شاشة نقطة البيع فيه
// قبل ما النت يقطع → لقطة المخزون فاضية → كل صنف «لا يوجد مخزون» → مفيش بيع.
// وده مش ذنب المستخدم: هو فتح التطبيق والنت شغال، والتطبيق هو اللي كان لازم
// يجهّز اللي محتاجه.
//
// المكان ده بيسخّن مسار البيع كله بعد الإقلاع، مرة واحدة، في الخلفية:
// الأصناف، الوحدات، تحويلات الأصناف اللي ليها وحدات، العملاء، إعدادات
// الشركة، ولقطة المخزون للفرع الحالي. كل حاجة best-effort: فشل واحد مايوقفش
// الباقي ولا بيظهر للمستخدم.
//
// بيرجّع يعيد المحاولة لما النت يرجع (بدل ما يحتاج إعادة تشغيل التطبيق).

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/network_status_provider.dart';
import '../../core/utils/logger.dart';
import '../../features/companies/presentation/providers/company_context_provider.dart';
import '../../features/companies/presentation/providers/company_context_state.dart';
import '../../features/pos/data/pos_stock_snapshot.dart';
import '../../features/products/domain/entities/product.dart';
import '../../features/products/presentation/providers/product_providers.dart';
import '../../features/products/presentation/providers/unit_providers.dart';
import '../../features/sales/presentation/providers/sales_providers.dart';
import '../../features/settings/presentation/providers/company_settings_providers.dart';

/// بيسخّن كاش الأوفلاين مرة واحدة بعد الإقلاع، ولما النت يرجع.
class OfflineCacheWarmer extends ConsumerStatefulWidget {
  const OfflineCacheWarmer({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OfflineCacheWarmer> createState() => _OfflineCacheWarmerState();
}

class _OfflineCacheWarmerState extends ConsumerState<OfflineCacheWarmer> {
  bool _ran = false;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _warm());
  }

  @override
  Widget build(BuildContext context) {
    // النت رجع بعد ما كان مقطوع: جرّب تاني (مرة واحدة كل تحوّل).
    ref.listen<bool>(isOnlineProvider, (bool? previous, bool next) {
      if (next && previous == false) unawaited(_warm(force: true));
    });
    return widget.child;
  }

  Future<void> _warm({bool force = false}) async {
    if (_running) return;
    if (_ran && !force) return;

    final CompanyContextState context = ref.read(companyContextProvider);
    final String? companyId = context.currentCompany?.id;
    if (companyId == null) return;
    if (!ref.read(isOnlineProvider)) return;

    _running = true;
    try {
      await _warmOnce(companyId, context.currentBranch?.id);
      _ran = true;
    } finally {
      _running = false;
    }
  }

  Future<void> _warmOnce(String companyId, String? branchId) async {
    // كل خطوة لوحدها: فشل واحد مايضيّعش الباقي.
    await _step('products', () async {
      final List<Product> products =
          await ref.read(productsProvider.future);
      // التحويلات: الكرتونة لازم تعرف كام قطعة أوفلاين.
      for (final Product product in products) {
        if (product.isActive) {
          await _step('product_units', () async {
            await ref.read(productUnitsProvider(product.id).future);
          });
        }
      }
    });
    await _step('units', () async {
      await ref.read(unitsProvider.future);
    });
    await _step('customers', () async {
      await ref.read(customersProvider.future);
    });
    await _step('company_settings', () async {
      await ref.read(companySettingsProvider.future);
    });
    if (branchId != null) {
      await _step('pos_stock', () async {
        await ref.read(posStockSnapshotProvider(branchId).future);
      });
    }
  }

  Future<void> _step(String name, Future<void> Function() run) async {
    try {
      await run();
    } on Object catch (error) {
      AppLogger.warning('OfflineCacheWarmer: $name was not warmed: $error');
    }
  }
}
