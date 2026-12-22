// lib/features/companies/presentation/providers/company_devices_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/devices/device_identity.dart';
import '../../../../core/telemetry/telemetry.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../data/datasources/company_devices_remote_datasource.dart';
import '../../domain/entities/company_device.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import 'company_context_provider.dart';
import 'company_context_state.dart';

/// مصدر بيانات الأجهزة.
final Provider<CompanyDevicesRemoteDataSource>
    companyDevicesDataSourceProvider =
    Provider<CompanyDevicesRemoteDataSource>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return CompanyDevicesRemoteDataSource(client);
});

/// أجهزة الشركة الحالية — الشاشة بتقرا منها.
class CompanyDevicesNotifier extends AsyncNotifier<List<CompanyDevice>> {
  @override
  Future<List<CompanyDevice>> build() async {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    if (companyId == null) {
      return const <CompanyDevice>[];
    }

    return ref
        .read(companyDevicesDataSourceProvider)
        .listDevices(companyId);
  }

  /// حذف جهاز ثم تحديث القائمة والعداد.
  Future<void> revoke(String deviceId) async {
    await ref.read(companyDevicesDataSourceProvider).revoke(deviceId);
    ref.invalidateSelf();
    ref.invalidate(companyLimitsSnapshotProvider);
    await future;
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    ref.invalidate(companyLimitsSnapshotProvider);
    await future;
  }
}

final AsyncNotifierProvider<CompanyDevicesNotifier, List<CompanyDevice>>
    companyDevicesProvider =
    AsyncNotifierProvider<CompanyDevicesNotifier, List<CompanyDevice>>(
  CompanyDevicesNotifier.new,
);

/// الحد والاستخدام لكل البنود — للعدّاد وللرسائل.
final AutoDisposeFutureProvider<CompanyLimitsSnapshot>
    companyLimitsSnapshotProvider =
    FutureProvider.autoDispose<CompanyLimitsSnapshot>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) {
    throw StateError('لا توجد شركة مختارة');
  }

  return ref.read(companyDevicesDataSourceProvider).limitsSnapshot(companyId);
});

/// تسجيل الجهاز الحالي بعد الدخول.
///
/// بيرجع النتيجة زي ما السيرفر قالها — بما فيها allowed=false ورسالة الحد.
/// اللي بيناديها بيقرر يعرض إيه؛ مفيش أي منطق حدود في التطبيق.
Future<DeviceRegistrationResult> registerCurrentDevice({
  required Ref ref,
  required String companyId,
  String? label,
}) async {
  final String deviceKey = await DeviceIdentity.ensureKey();
  return ref.read(companyDevicesDataSourceProvider).register(
        companyId: companyId,
        deviceKey: deviceKey,
        platform: DeviceIdentity.platform,
        app: 'hesaby',
        label: label,
      );
}

/// تسجيل الجهاز الحالي مرة كل جلسة، بعد الدخول واختيار الشركة.
///
/// الـshell بيسمع النتيجة: لو `allowed=false` بيظهر رسالة الحد اللي جاية من
/// السيرفر. مفيش أي فحص في التطبيق — القاعدة هي اللي بتحكم.
/// مش autoDispose: النتيجة محتاجة تفضل محفوظة طول الجلسة. لو اتدفعت من جديد
/// مع كل شاشة (الشل بيتبني في كل صفحة) كان كل تنقّل هيعمل نداء
/// `register_device` جديد. `ref.invalidate` هو اللي بيعيد الفحص لما يلزم.
final FutureProvider<DeviceRegistrationResult?> deviceRegistrationProvider =
    FutureProvider<DeviceRegistrationResult?>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  final String? userId = ref.watch(
    authProvider.select((AuthState s) => s.session?.userId),
  );

  if (companyId == null || userId == null) {
    return null;
  }

  final DeviceRegistrationResult result =
      await registerCurrentDevice(ref: ref, companyId: companyId);

  // الفحص التاني: مسار التتبع (`register_device` بمفتاح الجهاز) بيقرا حد
  // الباقة برضه، وبيرفض الجهاز الزيادة بـ`device_limit_reached`. بنمرّر
  // الرفض ده للشل عشان الحجب يشتغل من أول لحظة حتى لو مسار الشركة عدّى.
  // أي فشل تاني (نت/تايم أوت) مش بيحجب حد.
  final DeviceRegistrationOutcome outcome = await Telemetry.registerDevice();
  if (outcome.deviceLimitExceeded) {
    return DeviceRegistrationResult(
      allowed: false,
      usage: result.usage,
      limit: result.limit,
      deviceId: result.deviceId,
      reactivated: result.reactivated,
      message: outcome.message ??
          'وصلت إلى الحد الأقصى لعدد الأجهزة في باقة الشركة.',
    );
  }
  return result;
});
