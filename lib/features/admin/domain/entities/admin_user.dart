// lib/features/admin/domain/entities/admin_user.dart

/// A company a platform user belongs to, as shown in the admin tables.
class AdminUserCompany {
  const AdminUserCompany({required this.companyName, required this.role});

  final String companyName;
  final String role;
}

/// A platform user row: profile, flags and the companies they belong to.
class AdminUser {
  const AdminUser({
    required this.id,
    required this.fullName,
    required this.email,
    required this.isAdmin,
    required this.isStaff,
    required this.isBanned,
    required this.createdAt,
    required this.companies,
  });

  final String id;
  final String fullName;
  final String email;
  final bool isAdmin;
  final bool isStaff;
  final bool isBanned;
  final DateTime createdAt;
  final List<AdminUserCompany> companies;
}
