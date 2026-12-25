// lib/features/cash/data/local/open_shift_cache.dart

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/cash_entities.dart';

/// لقطة من الوردية المفتوحة محفوظة على الجهاز.
class CachedOpenShift {
  const CachedOpenShift({
    required this.id,
    required this.companyId,
    required this.userId,
    required this.openedAt,
  });

  final String id;
  final String companyId;
  final String userId;
  final DateTime openedAt;
}

/// ذاكرة محلية للوردية المفتوحة.
///
/// **ليه موجودة:** `activeShiftProvider` بيجيب الوردية من السيرفر. الكاشير
/// بيقفل التطبيق ويفتحه طول اليوم، ولو حصل ده وهو أوفلاين الـprovider بيرجع
/// `null` — فبيعة نقدية كانت تتزامن بعدين وتتختم بوردية **وقت المزامنة**،
/// أو تترفض بـ`shift_required` وتفضل عالقة في الطابور. ده نفس العيب اللي
/// اتصلح لما بقى `shift_id` يتبعت في الـpayload.
///
/// **القاعدة:** الذاكرة دي **مرآة للسيرفر**، مش مصدر حقيقة:
/// * بتتكتب من ردود السيرفر بس — فتح وردية، تحميل الوردية المفتوحة، إقفال.
/// * بتتمسح لما السيرفر يقول «مفيش وردية مفتوحة» أو لما الوردية تتقفل.
/// * مربوطة بـ`company_id` + `user_id`، فأي لقطة بتاعة شركة أو شخص تاني
///   بتتجاهل.
/// * عمرها محدود بـ[openShiftMaxAge]: وردية مفتوحة قبل أكتر من كده مش
///   بتُستخدم — **وردية قديمة أسوأ من مفيش وردية**، لأن الفلوس هتقع على درج
///   غلط ومحدش هيلاحظ.
/// * الحركة نفسها لازم تكون بعد `openedAt`؛ حركة وقتها قبل الوردية مش
///   بتاخدها.
///
/// اللي بيفضل مكشوف: وردية اتقفلت من **جهاز تاني** والجهاز ده لسه أوفلاين.
/// أول ما التطبيق يشوف السيرفر (أول تحميل ناجح للوردية) اللقطة بتتحدّث أو
/// بتتمسح، فالنافذة محدودة بالوقت اللي الجهاز قعد فيه أوفلاين + سقف
/// [openShiftMaxAge].
abstract final class OpenShiftCache {
  /// رقم شكل البيانات المحفوظة. بيتقرا قبل أي حقل تاني: لو النسخة مختلفة
  /// عن اللي الكود ده بيفهمها، اللقطة بتتجاهل بدل ما تتقرا غلط.
  static const String _versionKey = 'open_shift.version';
  static const int version = 1;
  static const String _idKey = 'open_shift.id';
  static const String _companyKey = 'open_shift.company_id';
  static const String _userKey = 'open_shift.user_id';
  static const String _openedAtKey = 'open_shift.opened_at';

  /// أقصى عمر للقطة. وردية أطول من كده مش طبيعية في محل، واللي بعدها
  /// بيتعامل كإن مفيش وردية معروفة.
  static const Duration openShiftMaxAge = Duration(hours: 16);

  /// بيحفظ الوردية اللي السيرفر رجّعها. بيتنادى من أي رد سيرفر ناجح.
  static Future<void> remember(Shift shift) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_versionKey, version);
    await prefs.setString(_idKey, shift.id);
    await prefs.setString(_companyKey, shift.companyId);
    await prefs.setString(_userKey, shift.userId ?? '');
    await prefs.setInt(
      _openedAtKey,
      shift.openedAt.toUtc().millisecondsSinceEpoch,
    );
  }

  /// بيمسح اللقطة. بيتنادى لما السيرفر يقول مفيش وردية مفتوحة، أو بعد إقفال.
  static Future<void> forget() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_versionKey);
    await prefs.remove(_idKey);
    await prefs.remove(_companyKey);
    await prefs.remove(_userKey);
    await prefs.remove(_openedAtKey);
  }

  /// بيقرا اللقطة لو بتاعة نفس الشركة ونفس الشخص ولسه في العمر المسموح.
  static Future<CachedOpenShift?> read({
    required String companyId,
    required String userId,
    Duration maxAge = openShiftMaxAge,
  }) async {
    if (companyId.isEmpty || userId.isEmpty) return null;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (prefs.getInt(_versionKey) != version) return null;
    final String? id = prefs.getString(_idKey);
    final String? cachedCompany = prefs.getString(_companyKey);
    final String? cachedUser = prefs.getString(_userKey);
    final int? openedMs = prefs.getInt(_openedAtKey);
    if (id == null || openedMs == null) return null;
    if (cachedCompany != companyId || cachedUser != userId) return null;

    final DateTime openedAt =
        DateTime.fromMillisecondsSinceEpoch(openedMs, isUtc: true);
    if (DateTime.now().toUtc().difference(openedAt) > maxAge) return null;

    return CachedOpenShift(
      id: id,
      companyId: cachedCompany!,
      userId: cachedUser!,
      openedAt: openedAt,
    );
  }

  /// الاختيار النهائي: الوردية الحية الأول، وبعدها اللقطة لو مسموح.
  ///
  /// دالة صافية (من غير أي I/O) عشان الحالات الحدّية تتجرّب لوحدها.
  static String? pickShiftId({
    required String? activeShiftId,
    required CachedOpenShift? cached,
    required DateTime at,
    Duration maxAge = openShiftMaxAge,
  }) {
    if (activeShiftId != null) return activeShiftId;
    if (cached == null) return null;

    final DateTime atUtc = at.toUtc();
    // الحركة حصلت قبل ما الوردية تفتح: مش بتاعتها.
    if (atUtc.isBefore(cached.openedAt)) return null;
    // أقدم من السقف: مش بنخمّن.
    if (atUtc.difference(cached.openedAt) > maxAge) return null;

    return cached.id;
  }
}
