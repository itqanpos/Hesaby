import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/repositories/cash_repository.dart';
import 'package:hesabi/features/dashboard/data/dashboard_repository.dart';
import 'package:hesabi/features/dashboard/domain/entities/dashboard_models.dart';

/// الغرض: إثبات إن طلبات `loadSales` بتتبعت **مع بعض** مش واحد ورا التاني.
///
/// بنحقن `http.Client` وهمي في `SupabaseClient` ونسجّل عدد الطلبات اللي
/// بتشتغل في نفس اللحظة. قبل الإصلاح كانت كلها متسلسلة (maxInFlight = 1)،
/// وبعده لازم تشوف ٥ طلبات طايرة مع بعض على الأقل.
class _RecordingClient extends http.BaseClient {
  _RecordingClient({this.delay = const Duration(milliseconds: 60)});

  final Duration delay;
  int requests = 0;
  int inFlight = 0;
  int maxInFlight = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests++;
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    await Future<void>.delayed(delay);
    inFlight--;
    final bool isRpc = request.url.path.contains('/rpc/');
    final String body = isRpc ? '{}' : '[]';
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(body)),
      200,
      request: request,
      headers: <String, String>{
        'content-type': 'application/json; charset=utf-8',
        'content-range': '0-0/0',
      },
    );
  }
}

class _FakeCash implements CashRepository {
  @override
  Future<Shift?> getActiveShift(String companyId, String cashierUserId) async =>
      null;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test('طلبات الداشبورد بتتبعت متوازية', () async {
    final _RecordingClient http = _RecordingClient();
    final SupabaseClient client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      httpClient: http,
    );
    final DashboardRepository repo =
        DashboardRepository(client: client, cash: _FakeCash());

    await repo.loadSales(
      companyId: 'company-1',
      period: DashboardPeriod(DashboardPeriodType.today),
      cashierUserId: null,
      currentUserId: 'user-1',
      currentUserName: 'كاشير',
    );

    // الفواتير فاضية في الهارنس، فـpayments/items بيرجعوا بدون طلب.
    expect(http.requests, greaterThanOrEqualTo(5), reason: '٤ sales + dashboard_totals');
    expect(
      http.maxInFlight,
      greaterThanOrEqualTo(5),
      reason: '٤ استعلامات sales + الإجماليات لازم يطيروا مع بعض',
    );
  });
}
