// lib/features/companies/data/datasources/company_devices_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../domain/entities/company_device.dart';

/// كل قراءة/كتابة الأجهزة بتمر من هنا.
///
/// مفيش `insert` مباشر على `company_devices`: التسجيل والحذف بيمرّوا على
/// الدوال `register_device` و`revoke_company_device` عشان الفحص يبقى في
/// السيرفر مش في التطبيق.
class CompanyDevicesRemoteDataSource {
  const CompanyDevicesRemoteDataSource(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  SupabaseClient _requireClient() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw StateError('Supabase client is not available');
    }
    return client;
  }

  /// أجهزة الشركة النشطة، الأحدث ظهورًا الأول.
  ///
  /// `removed_at is null` مقصود: من غير الفلتر ده العدّاد في الإعدادات كان
  /// بيعدّ الأجهزة المتشالة كمان (٢٨) بينما شاشة الأجهزة بتوري الاستخدام
  /// الحقيقي من `company_usage` (٩ من ١٠) — رقمين مختلفين لنفس الحاجة.
  Future<List<CompanyDevice>> listDevices(String companyId) async {
    final List<Map<String, dynamic>> rows = await _requireClient()
        .from('company_devices')
        .select()
        .eq('company_id', companyId)
        .isFilter('removed_at', null)
        .order('last_seen_at', ascending: false);

    return rows
        .map((Map<String, dynamic> row) => CompanyDevice.fromMap(row))
        .toList(growable: false);
  }

  /// تسجيل الجهاز الحالي. بيرجع allowed=false + رسالة لو الحد واقف.
  Future<DeviceRegistrationResult> register({
    required String companyId,
    required String deviceKey,
    required String platform,
    required String app,
    String? label,
  }) async {
    final Object? result = await _requireClient().rpc(
      'register_device',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_device_key': deviceKey,
        'p_platform': platform,
        'p_app': app,
        'p_label': label,
      },
    );

    return DeviceRegistrationResult.fromMap(
      Map<String, dynamic>.from(result! as Map),
    );
  }

  /// حذف جهاز — بيفضّي مكانه فورًا.
  Future<void> revoke(String deviceId) async {
    await _requireClient().rpc(
      'revoke_company_device',
      params: <String, dynamic>{'p_device_id': deviceId},
    );
  }

  /// الحد والاستخدام لكل البنود في نداء واحد.
  Future<CompanyLimitsSnapshot> limitsSnapshot(String companyId) async {
    final Object? result = await _requireClient().rpc(
      'company_limits_snapshot',
      params: <String, dynamic>{'p_company_id': companyId},
    );

    return CompanyLimitsSnapshot.fromMap(
      Map<String, dynamic>.from(result! as Map),
    );
  }
}
