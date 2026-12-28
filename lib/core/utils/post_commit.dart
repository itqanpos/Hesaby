// lib/core/utils/post_commit.dart
import 'logger.dart';

/// عمل بعد ما الكتابة تنجح في القاعدة.
///
/// القاعدة اللي الشاشات كلها بتمشي عليها: **الكتابة اللي نجحت = العملية
/// نجحت**. أي حاجة بعد الكتابة (إعادة تحميل قايمة، تحديث واجهة، قفل صفحة،
/// رسالة نجاح) لو فشلت بتتسجل في اللوج وبس، ومش بترجع للكاشير كأن العملية
/// فشلت.
///
/// السبب: البانر الأحمر على عملية نجحت بيخلي الكاشير يعيدها، فبيتخصم من
/// الخزنة أو من رصيد العميل مرتين. وده اللي كان بيحصل لما الـ`refresh` بعد
/// الكتابة يرمي استثناء (شبكة، RLS، خطأ قراءة) في نفس الـ`try` بتاع الكتابة.
abstract final class PostCommit {
  /// بيلف [work] ويسجّل أي استثناء بدل ما يرميه للكولر.
  ///
  /// [label] بيوصف العمل اللي فشل (مش العملية نفسها)، زي
  /// «تحديث قايمة المرتجعات».
  static Future<void> run(
    String label,
    Future<void> Function() work,
  ) async {
    try {
      await work();
    } on Object catch (error, stackTrace) {
      _log(label, error, stackTrace);
    }
  }

  /// نسخة متزامنة: تحديث واجهة أو إبطال مزوّد بعد كتابة نجحت.
  static void runSync(String label, void Function() work) {
    try {
      work();
    } on Object catch (error, stackTrace) {
      _log(label, error, stackTrace);
    }
  }

  static void _log(String label, Object error, StackTrace stackTrace) {
    AppLogger.error(
      'العملية نجحت، لكن "$label" فشل بعد الحفظ — ده مش فشل في العملية.',
      error,
      stackTrace,
    );
  }
}
