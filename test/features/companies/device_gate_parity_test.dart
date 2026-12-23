// test/features/companies/device_gate_parity_test.dart
//
// البوابة والشاشة لازم يتكلموا عن نفس الأجهزة: أجهزة الشركة.
// قبل كده البوابة كانت بتعد أجهزة المستخدم في كل الشركات (`user_devices`)
// والشاشة بتعرض أجهزة الشركة (`company_devices`) — فطلع ١٠/١٠ و٦/١٠ في نفس
// اللحظة. ده التيست اللي بيثبت إن القرار بقى من رد الشركة بس.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hesabi/features/auth/domain/entities/auth_session.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_device.dart';
import 'package:hesabi/features/companies/data/datasources/company_devices_remote_datasource.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/providers/company_devices_providers.dart';

class _FakeAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.authenticated(
        AuthSession(userId: 'u-1', email: 'qa@example.com'),
      );
}

class _FakeContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[
          Company(
            id: 'co-1',
            name: 'شركة تجريبية',
            currency: 'EGP',
            timezone: 'Africa/Cairo',
            isActive: true,
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        ],
        currentCompany: Company(
          id: 'co-1',
          name: 'شركة تجريبية',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

/// مستخدم من غير شركة ما لازمش يوصل للسيرفر أصلاً.
class _ExplodingDatasource extends CompanyDevicesRemoteDataSource {
  _ExplodingDatasource() : super(null);

  @override
  Future<DeviceRegistrationResult> register({
    required String companyId,
    required String deviceKey,
    required String platform,
    required String app,
    String? label,
  }) async =>
      throw StateError('register_device اتنادى من غير شركة');

  @override
  Future<List<CompanyDevice>> listDevices(String companyId) async =>
      throw StateError('listDevices اتنادى من غير شركة');
}

/// نفس أرقام الشاشة: ٦ أجهزة والحد ١٠ — البوابة لازم تقول مسموح.
class _AllowedDatasource extends CompanyDevicesRemoteDataSource {
  _AllowedDatasource() : super(null);

  @override
  Future<DeviceRegistrationResult> register({
    required String companyId,
    required String deviceKey,
    required String platform,
    required String app,
    String? label,
  }) async =>
      const DeviceRegistrationResult(
        allowed: true,
        usage: 6,
        limit: 10,
        deviceId: 'dev-1',
      );
}

/// والحد الحقيقي (٦/٦) لازم يوصل برسالة عربية من السيرفر، مش نص قاعدة.
class _BlockedDatasource extends CompanyDevicesRemoteDataSource {
  _BlockedDatasource() : super(null);

  @override
  Future<DeviceRegistrationResult> register({
    required String companyId,
    required String deviceKey,
    required String platform,
    required String app,
    String? label,
  }) async =>
      const DeviceRegistrationResult(
        allowed: false,
        usage: 6,
        limit: 6,
        message: 'وصلت لحد أجهزة الباقة (٦). احذف جهازًا للدخول من جهاز جديد.',
      );
}

/// مستخدم لسه ما اختارش شركة (شاشة «اختار شركة»).
class _NoCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => const CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[],
      );
}

ProviderContainer _container(CompanyDevicesRemoteDataSource source) {
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      authProvider.overrideWith(_FakeAuth.new),
      companyContextProvider.overrideWith(_FakeContext.new),
      companyDevicesDataSourceProvider.overrideWithValue(source),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('من غير شركة مختارة: مفيش فحص ومفيش حجب', () async {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        authProvider.overrideWith(_FakeAuth.new),
        companyContextProvider.overrideWith(_NoCompanyContext.new),
        // لو اتنده خالص، التيست هيفشل — مفيش شركة يعني مفيش حد يتطبق.
        companyDevicesDataSourceProvider
            .overrideWithValue(_ExplodingDatasource()),
      ],
    );
    addTearDown(container.dispose);

    final DeviceRegistrationResult? result =
        await container.read(deviceRegistrationProvider.future);

    expect(result, isNull);
  });

  setUp(() {
    // مفتاح الجهاز بيتحفظ في التخزين المحلي — بنحطّه فاضي في التيست.
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('البوابة بتقرا أجهزة الشركة — ٦ من ١٠ مسموح', () async {
    final ProviderContainer container = _container(_AllowedDatasource());
    final DeviceRegistrationResult? result =
        await container.read(deviceRegistrationProvider.future);

    expect(result, isNotNull);
    expect(result!.allowed, isTrue);
    expect(result.usage, 6);
    expect(result.limit, 10);
  });

  test('الحد الحقيقي بيرجع برسالة عربية من السيرفر', () async {
    final ProviderContainer container = _container(_BlockedDatasource());
    final DeviceRegistrationResult? result =
        await container.read(deviceRegistrationProvider.future);

    expect(result!.allowed, isFalse);
    expect(result.message, contains('حد أجهزة الباقة'));
    expect(result.message, isNot(contains('PostgresException')));
    expect(result.message, isNot(contains('device_limit_reached')));
  });
}
