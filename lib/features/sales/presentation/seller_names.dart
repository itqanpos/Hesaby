// lib/features/sales/presentation/seller_names.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../../companies/domain/entities/company_member.dart';
import '../../companies/presentation/providers/members_providers.dart';
import '../../settings/domain/entities/user_profile.dart';
import '../../settings/presentation/providers/user_profile_providers.dart';

/// Label shown when an invoice carries no seller at all.
const String unknownSellerLabel = 'غير معروف';

/// Readable names for the sellers recorded on sales invoices.
///
/// A sale stores its seller as `created_by`, a Supabase auth user id. The
/// readable name lives in `profiles.full_name`, which RLS exposes to
/// owner/admin/manager for the whole team and to everyone else only for
/// themselves. So a cashier sees their own name, and a short id for an
/// invoice sold by someone whose profile they may not read. Nothing is
/// guessed: when the name is not readable the label says so.
final Provider<Map<String, String>> saleSellerNamesProvider =
    Provider<Map<String, String>>((ref) {
  final Map<String, String> names = <String, String>{};

  final List<CompanyMember> members =
      ref.watch(membersProvider).valueOrNull ?? const <CompanyMember>[];
  for (final CompanyMember member in members) {
    final String name = (member.displayName ?? '').trim();
    if (name.isNotEmpty) {
      names[member.userId] = name;
    }
  }

  final String? currentUserId = ref.watch(
    authProvider.select((AuthState state) => state.session?.userId),
  );
  final String currentUserName = ref.watch(
    userProfileProvider.select(
      (AsyncValue<UserProfile?> value) =>
          (value.valueOrNull?.fullName ?? '').trim(),
    ),
  );
  if (currentUserId != null && currentUserName.isNotEmpty) {
    names[currentUserId] = currentUserName;
  }

  return names;
});

/// The seller label to show for one invoice.
String saleSellerLabel({
  required String? createdBy,
  required Map<String, String> names,
  String? currentUserId,
}) {
  final String id = (createdBy ?? '').trim();
  if (id.isEmpty) {
    return unknownSellerLabel;
  }

  final String name = (names[id] ?? '').trim();
  if (name.isNotEmpty) {
    return id == currentUserId ? '$name (أنت)' : name;
  }

  if (id == currentUserId) {
    return 'أنت';
  }

  final String shortId = id.length <= 6 ? id : id.substring(id.length - 6);
  return 'مستخدم $shortId';
}
