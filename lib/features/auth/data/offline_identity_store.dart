// lib/features/auth/data/offline_identity_store.dart
//
// هوية آخر جلسة سليمة، على الجهاز.
//
// ليه: صلاحية توكن الدخول ساعة. جهاز اتساب من غير نت أكتر من كده، التطبيق
// بيحاول يجدّد التوكن، التجديد محتاج شبكة، بيفشل، والجلسة مش بتتحفظ في
// الذاكرة — فالراوتر بيرمي الكاشير على شاشة الدخول وهو مسجّل دخول عادي.
// يعني «يفتح بدون نت» كان بيقف عند أول ساعة.
//
// الهوية هنا مش توكن: `userId` + `email` بس. مابتفتحش ولا باب على السيرفر —
// كل طلب شبكة بيفضل بجلسة حقيقية. وظيفتها إن التطبيق يفتح بوضع أوفلاين
// (قراءة من الكاش + بيع في الطابور) بدل شاشة الدخول.
//
// **بتتمسح** لما السيرفر يرفض الجلسة (تسجيل خروج، توكن ملغي/محظور) أو لما
// المستخدم يعمل خروج بنفسه. في الحالتين اللي بعدها شاشة الدخول صح.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// هوية المستخدم اللي التطبيق بيفتح بيها أوفلاين.
class OfflineIdentity {
  const OfflineIdentity({required this.userId, required this.email});

  final String userId;
  final String email;
}

abstract final class OfflineIdentityStore {
  static const String _key = 'hesabi.auth.offline_identity.v1';

  static Future<OfflineIdentity?> load() async {
    final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } on Object {
      // تخزين مش متاح: مفيش هوية محفوظة، والمسار العادي بيكمّل (دخول).
      return null;
    }
    final String? raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final Object? userId = decoded['user_id'];
      final Object? email = decoded['email'];
      if (userId is! String || userId.trim().isEmpty) return null;
      return OfflineIdentity(
        userId: userId,
        email: email is String ? email : '',
      );
    } on Object {
      await prefs.remove(_key);
      return null;
    }
  }

  /// بيتنادى بعد أي دخول ناجح أو استرجاع جلسة حقيقية.
  static Future<void> save(String userId, String email) async {
    if (userId.trim().isEmpty) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        jsonEncode(<String, Object?>{'user_id': userId, 'email': email}),
      );
    } on Object {
      // الحفظ best-effort: فشله مايوقفش الدخول.
    }
  }

  /// بيتنادى على خروج المستخدم أو رفض السيرفر للجلسة.
  static Future<void> clear() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } on Object {
      // لو التخزين مش متاح، مفيش هوية محفوظة تتشال أصلًا.
    }
  }
}
