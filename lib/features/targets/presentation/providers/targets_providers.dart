// lib/features/targets/presentation/providers/targets_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/repositories/targets_repository.dart';
import '../../domain/entities/rep_target_info.dart';

final targetsRepositoryProvider = Provider<TargetsRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return TargetsRepository(client);
});

/// The signed-in user's rep id, or null when the account is not a rep.
final myRepIdProvider = FutureProvider.autoDispose<String?>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) return null;
  return ref.read(targetsRepositoryProvider).myRepId(companyId);
});

/// Target, commission and month-to-date numbers for one rep.
final repTargetProvider = FutureProvider.autoDispose
    .family<RepTargetInfo, String>((ref, repId) async {
      final String? companyId = ref.watch(
        companyContextProvider.select(
          (CompanyContextState s) => s.currentCompany?.id,
        ),
      );
      if (companyId == null) {
        throw const TargetsException(message: 'لم يتم اختيار شركة.');
      }
      return ref
          .read(targetsRepositoryProvider)
          .load(companyId: companyId, salesRepId: repId);
    });
