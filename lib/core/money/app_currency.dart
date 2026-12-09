// lib/core/money/app_currency.dart

/// أكواد العملات اللي الشركة بتختار منها، ورمز كل واحدة.
///
/// الرمز مصدره الوحيد `companies.currency`: بيتحدد في [AppFormatters] مرة
/// واحدة لما الشركة تتحمّل، وكل الشاشات والطباعة بتقرا منه. قبل كده كان
/// «ج.م» مكتوب بالإيد في 50+ ملف، فتغيير العملة من «بيانات الشركة» ما كانش
/// بيغيّر حرف على الشاشة ولا على الورق.
abstract final class AppCurrency {
  /// العملة اللي بنرجع لها لما الشركة مايكونش ليها كود معروف.
  static const String fallbackCode = 'EGP';

  /// نفس الأكواد وبنفس الترتيب اللي في «بيانات الشركة».
  static const List<String> codes = <String>[
    'EGP',
    'SAR',
    'AED',
    'KWD',
    'QAR',
    'BHD',
    'OMR',
    'JOD',
    'USD',
    'EUR',
  ];

  /// رمز العرض لكل كود.
  static const Map<String, String> symbols = <String, String>{
    'EGP': 'ج.م',
    'SAR': 'ر.س',
    'AED': 'د.إ',
    'KWD': 'د.ك',
    'QAR': 'ر.ق',
    'BHD': 'د.ب',
    'OMR': 'ر.ع',
    'JOD': 'د.أ',
    'USD': r'$',
    'EUR': '€',
  };

  /// اسم العملة بالعربي، للعرض في الإعدادات.
  static const Map<String, String> names = <String, String>{
    'EGP': 'جنيه مصري',
    'SAR': 'ريال سعودي',
    'AED': 'درهم إماراتي',
    'KWD': 'دينار كويتي',
    'QAR': 'ريال قطري',
    'BHD': 'دينار بحريني',
    'OMR': 'ريال عماني',
    'JOD': 'دينار أردني',
    'USD': 'دولار أمريكي',
    'EUR': 'يورو',
  };

  /// الرمز اللي بيتعرض لكود عملة. الكود المجهول بيرجع لرمز [fallbackCode].
  static String symbolOf(String? code) {
    final String key = normalize(code);
    return symbols[key] ?? symbols[fallbackCode]!;
  }

  /// كود مقبول أو [fallbackCode].
  static String normalize(String? code) {
    final String key = (code ?? '').trim().toUpperCase();
    return symbols.containsKey(key) ? key : fallbackCode;
  }

  static bool isKnown(String? code) =>
      symbols.containsKey((code ?? '').trim().toUpperCase());
}
