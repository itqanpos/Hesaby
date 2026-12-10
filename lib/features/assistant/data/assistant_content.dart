// lib/features/assistant/data/assistant_content.dart

import '../domain/entities/assistant_entry.dart';

/// أسئلة المستخدم الفعلية وإجاباتها، وشرح وظائف التطبيق.
///
/// المحتوى متجمّع هنا بدل ما يتكتب جوه الشاشات: الشاشات بتفضل بالعناوين
/// والزرار الأساسية، والشرح كله في مكان واحد يقدر المستخدم يدوّر فيه.
///
/// المصدر: أسئلة المستخدم على واتساب أثناء بناء التطبيق، وسلوك التطبيق
/// الفعلي في الكود (نقطة البيع، المخزون، الخزنة، الفريق، الاشتراك).
const List<AssistantEntry> assistantEntries = <AssistantEntry>[
  // ── الفواتير ───────────────────────────────────────────────────────────
  AssistantEntry(
    id: 'inv-new',
    category: AssistantCategory.invoices,
    question: 'إزاي أعمل فاتورة بيع؟',
    answer:
        'من «نقطة البيع» في القائمة: اختار العميل (أو سيبها عميل نقدي)، ضيف '
        'الأصناف والكميات، اختار طريقة الدفع، واضغط «حفظ وتأكيد».',
  ),
  AssistantEntry(
    id: 'inv-draft',
    category: AssistantCategory.invoices,
    question: 'إيه الفرق بين «حفظ كمسودة» و«حفظ وتأكيد»؟',
    answer:
        'المسودة بتتحفظ زي ما هي ومش بتنقص مخزون ومش بتتحسب على العميل ولا '
        'على الخزنة. التأكيد هو اللي بيسجل البيع فعليًا.',
  ),
  AssistantEntry(
    id: 'inv-credit',
    category: AssistantCategory.invoices,
    question: 'إزاي أبيع بالآجل؟',
    answer:
        'سيب «المبلغ المدفوع» فاضي أو أقل من الإجمالي. الباقي بيتسجل على رصيد '
        'العميل ويظهر في كشف حسابه.',
  ),
  AssistantEntry(
    id: 'inv-overpay',
    category: AssistantCategory.invoices,
    question: 'العميل دفع أكتر من الفاتورة، أعمل إيه؟',
    answer:
        'لما تكتب المبلغ المدفوع، التطبيق بيسألك: تحط الزيادة في رصيد العميل، '
        'ولا ترجّعهوله كاش؟ اختار اللي حصل فعلًا.',
  ),
  AssistantEntry(
    id: 'inv-no-stock',
    category: AssistantCategory.invoices,
    question: 'ليه مش بيرضى يبيع ويقول «الرصيد غير كافٍ»؟',
    answer:
        'الكمية المطلوبة أكبر من اللي في المخزن. سجّل حركة «إدخال» للمخزون '
        'أو قلّل الكمية.',
  ),
  AssistantEntry(
    id: 'inv-return',
    category: AssistantCategory.invoices,
    question: 'إزاي أعمل مرتجع؟',
    answer:
        'من «المرتجعات» > «إنشاء مرتجع جديد»: اختار الفاتورة الأصلية والأصناف '
        'والكميات، وحدد ترجّع الفلوس كاش ولا تحطها في رصيد العميل. الكمية '
        'بترجع للمخزن تاني.',
  ),
  AssistantEntry(
    id: 'inv-balance',
    category: AssistantCategory.invoices,
    question: 'رصيد العميل معناه إيه؟',
    answer:
        'لو مكتوب «عليه» بالأحمر يبقى العميل مديون للمحل. ولو «له» بالتِركواز '
        'يبقى للمحل عنده فلوس، من دفعة زيادة أو من مرتجع.',
  ),
  AssistantEntry(
    id: 'inv-statement',
    category: AssistantCategory.invoices,
    question: 'إزاي أشوف كشف حساب عميل؟',
    answer:
        'من «العملاء» افتح العميل واختار «كشف الحساب»: كل حركة في سطر، والأحدث '
        'فوق، ومعه رصيد أول المدة والإجماليات والرصيد الأخير. ينفع تطبعه أو '
        'تصدّره ملف.',
  ),
  AssistantEntry(
    id: 'inv-print',
    category: AssistantCategory.invoices,
    question: 'إزاي أطبع فاتورة؟',
    answer:
        'من تفاصيل الفاتورة اضغط «طباعة». ولو ظبّطت طابعة حرارية من الإعدادات، '
        'بتطبع على طول من غير شاشة المعاينة.',
  ),
  AssistantEntry(
    id: 'inv-receipt',
    category: AssistantCategory.invoices,
    question: 'إيه اللي بيظهر في الإيصال؟',
    answer:
        'اسم الشركة والشعار، الأصناف، الخصم والضريبة، الإجمالي، المدفوع، طريقة '
        'الدفع، والرصيد السابق والرصيد الجديد. وتقدر تضيف تذييل من إعدادات '
        'الطابعة.',
  ),
  AssistantEntry(
    id: 'inv-offline',
    category: AssistantCategory.invoices,
    question: 'ينفع أشتغل من غير نت؟',
    answer:
        'في تطبيق المندوب أيوه: الفواتير بتتسجل على الجهاز وتترفع لوحدها أول ما '
        'النت يرجع. على المتصفح لأ، التطبيق محتاج نت عشان يفتح.',
  ),
  AssistantEntry(
    id: 'inv-find',
    category: AssistantCategory.invoices,
    question: 'إزاي ألاقي فاتورة قديمة؟',
    answer:
        'من «الفواتير» فيه بحث برقم الفاتورة أو اسم العميل، وفلاتر «اليوم» '
        'و«الكل».',
  ),

  // ── المخزون ────────────────────────────────────────────────────────────
  AssistantEntry(
    id: 'stk-add-product',
    category: AssistantCategory.inventory,
    question: 'إزاي أضيف صنف جديد؟',
    answer:
        'من «المنتجات» > «إضافة منتج»: الاسم والتصنيف والوحدة والتكلفة وسعر '
        'البيع. ولو الصنف ليه أكتر من وحدة (كرتونة وعلبة) ضيف الوحدات من '
        '«وحدات القياس» الأول.',
  ),
  AssistantEntry(
    id: 'stk-balance',
    category: AssistantCategory.inventory,
    question: 'إزاي أعرف رصيد صنف وقيمته؟',
    answer:
        'صفحة «المخزون» بتوريك رصيد كل صنف وقيمته في الفرع اللي انت فيه، وفيه '
        'بحث بالاسم أو الكود أو الباركود.',
  ),
  AssistantEntry(
    id: 'stk-transfer',
    category: AssistantCategory.inventory,
    question: 'إزاي أحوّل بضاعة بين مخزن ومخزن؟',
    answer:
        'من «المخزون» > «تحويل بين المخازن»: اختار المخزن اللي جاية منه واللي '
        'رايحة له والكمية. التحويل بين الفروع بيخصم من فرع ويضيف للفرع التاني '
        'بنفس التكلفة.',
  ),
  AssistantEntry(
    id: 'stk-movement',
    category: AssistantCategory.inventory,
    question: 'إزاي أسجل بضاعة داخلة أو خارجة؟',
    answer:
        'من «المخزون» > «تسجيل حركة»: اختار «إدخال» أو «إخراج» والكمية. كل '
        'حركة بتتسجل باسم اللي عملها في «سجل الحركات».',
  ),
  AssistantEntry(
    id: 'stk-count',
    category: AssistantCategory.inventory,
    question: 'إزاي أعمل جرد؟',
    answer:
        'من «المخزون» > «جلسات الجرد» > «جرد جديد»: النظام بيجيب أصناف الفرع '
        'كلها، تكتب الكميات الحقيقية، ولما تقفل الجلسة الرصيد يتظبط على الواقع.',
  ),
  AssistantEntry(
    id: 'stk-quote',
    category: AssistantCategory.inventory,
    question: 'إزاي أطلع عرض أسعار للعملاء؟',
    answer:
        'من «المخزون» > «عرض أسعار»: تعدّل السعر بين الحد الأدنى والأقصى لكل '
        'صنف، وتطبع أو تشارك. ولو سعر طلع برّه الحد المسموح، الطباعة بتتقفل '
        'لحد ما تعدّله.',
  ),
  AssistantEntry(
    id: 'stk-low',
    category: AssistantCategory.inventory,
    question: 'إزاي أعرف الأصناف اللي خلصت؟',
    answer:
        'من «التقارير»: «المخزون المنخفض» بيوريك اللي تحت حد الطلب، و«المنتجات '
        'الراكدة» اللي ماباعتش من 30 أو 60 أو 90 يوم.',
  ),
  AssistantEntry(
    id: 'stk-import',
    category: AssistantCategory.inventory,
    question: 'ينفع أنقل أصنافي من برنامج تاني؟',
    answer:
        'مفيش زر استيراد من برنامج تاني في التطبيق دلوقتي. الأصناف بتتضاف من '
        '«المنتجات»، ولو العدد كبير قولنا ونشوف طريقة تناسبك.',
  ),

  // ── الوردية والخزنة ────────────────────────────────────────────────────
  AssistantEntry(
    id: 'cash-shift-what',
    category: AssistantCategory.cash,
    question: 'إيه الوردية، ولازم أفتحها ليه؟',
    answer:
        'الوردية هي شفت الكاشير: كل كاش داخل وخارج خلال اليوم بيتسجل جواها، عشان '
        'تقفل آخر اليوم وتعرف المتوقع والمعدود والفرق.',
  ),
  AssistantEntry(
    id: 'cash-shift-open',
    category: AssistantCategory.cash,
    question: 'إزاي أفتح وردية؟',
    answer:
        'من «الخزنة» اضغط «فتح وردية»، واكتب الرصيد الافتتاحي: الكاش اللي في '
        'الدرج وقت الفتح.',
  ),
  AssistantEntry(
    id: 'cash-shift-close',
    category: AssistantCategory.cash,
    question: 'إزاي أقفل الوردية؟',
    answer:
        'من «الخزنة» اضغط «اقفل الوردية»، واكتب المعدود اللي في الدرج. التطبيق '
        'بيقولك المتوقع والفرق، وبيطلع تقرير الوردية.',
  ),
  AssistantEntry(
    id: 'cash-no-shift',
    category: AssistantCategory.cash,
    question: 'ليه مش بيرضى يسجل بيع كاش؟',
    answer: 'مفيش وردية مفتوحة. اضغط «فتح وردية» وكمّل عادي.',
  ),
  AssistantEntry(
    id: 'cash-old-shift',
    category: AssistantCategory.cash,
    question: 'فيه وردية من يوم فات مفتوحة، أعمل إيه؟',
    answer:
        'لازم تقفلها الأول بالمعدود والفرق. أول حركة كاش النهاردة هتتوقف لحد ما '
        'تقفلها.',
  ),
  AssistantEntry(
    id: 'cash-per-person',
    category: AssistantCategory.cash,
    question: 'كل واحد ليه خزنة لوحده؟',
    answer:
        'أيوه، كل كاشير ومندوب ليه وردية وخزنة خاصة بيه، وانت كمالك بتشوف كل '
        'واحد معاه كام وقفل على كام.',
  ),
  AssistantEntry(
    id: 'cash-reminder',
    category: AssistantCategory.cash,
    question: 'فيه تذكير بقفل الوردية؟',
    answer:
        'أيوه، تذكير كل يوم 12 بالليل لو لسه فيه وردية مفتوحة. التطبيق مش بيقفلها '
        'لوحده، لأن المعدود والفرق لازم تكتبهم انت.',
  ),

  // ── النسخ الاحتياطي ────────────────────────────────────────────────────
  AssistantEntry(
    id: 'bkp-new',
    category: AssistantCategory.backup,
    question: 'إزاي أعمل نسخة احتياطية؟',
    answer:
        'من «الإعدادات» > «النسخ الاحتياطي» اضغط «نسخة جديدة». النسخة بتتحفظ على '
        'الجهاز، ولو ربطت جوجل درايف بتترفع عليه كمان.',
  ),
  AssistantEntry(
    id: 'bkp-drive',
    category: AssistantCategory.backup,
    question: 'إزاي أربط جوجل درايف؟',
    answer:
        'من نفس الصفحة اضغط «ربط Google Drive»، اختار حسابك ووافق. بعد كده '
        'النسخ بتترفع لوحدها.',
  ),
  AssistantEntry(
    id: 'bkp-failed',
    category: AssistantCategory.backup,
    question: 'الرفع على درايف فشل، أعمل إيه؟',
    answer:
        'النسخة المحلية بتتحفظ على الجهاز حتى لو الرفع فشل. جرّب «إعادة المحاولة» '
        'لما النت يرجع.',
  ),
  AssistantEntry(
    id: 'bkp-restore',
    category: AssistantCategory.backup,
    question: 'إزاي أرجّع نسخة قديمة؟',
    answer:
        'من نفس الصفحة، «النسخ المحفوظة على الجهاز»: اختار النسخة اللي عايزها '
        'وارجّعها.',
  ),

  // ── المندوب ────────────────────────────────────────────────────────────
  AssistantEntry(
    id: 'rep-app',
    category: AssistantCategory.rep,
    question: 'إيه تطبيق المندوب؟',
    answer:
        'تطبيق منفصل للمناديب: بيع وتحصيل وزيارات عملاء، وبيشتغل من غير نت '
        'ويرفع لوحده أول ما يرجع. بتعمله حساب من «الفريق» > «المندوبون» وتديله '
        'رابط التحميل.',
  ),
  AssistantEntry(
    id: 'rep-custody',
    category: AssistantCategory.rep,
    question: 'إزاي أفعّل عهدة مندوب؟',
    answer:
        'من «الفريق» > «المندوبون» خلّي المندوب «عهدة»، وبعدها من تبويب «العهدة» '
        'تسلّمه بضاعة أو نقد. هو بيشوفها في «عهدتي» في تطبيقه.',
  ),
  AssistantEntry(
    id: 'rep-request',
    category: AssistantCategory.rep,
    question: 'إزاي المندوب يطلب بضاعة؟',
    answer:
        'من تطبيقه بيعمل «طلب توريد»، والطلب يوصلك في «طلبات توريد البضاعة» في '
        'التطبيق الرئيسي. توافق أو ترفض، وهو بيوصله إشعار بالقرار.',
  ),
  AssistantEntry(
    id: 'rep-target',
    category: AssistantCategory.rep,
    question: 'إزاي أحدد هدف وعمولة لمندوب؟',
    answer:
        'من «الفريق» > «الأهداف والعمولات»: تحدد هدف المبيعات الشهري ونسبة '
        'العمولة لكل مندوب. العمولة على صافي المبيعات بعد خصم المرتجعات، '
        'والمندوب بيشوف أرقامه في تطبيقه.',
  ),
  AssistantEntry(
    id: 'rep-cash',
    category: AssistantCategory.rep,
    question: 'عهدة المندوب النقدية بتتحسب إزاي؟',
    answer:
        'الكاش اللي معاه من التحصيل هو عهدته. لما يورّد للخزنة الرصيد بيقل، ولو '
        'الرصيد ظاهر بالسالب يبقى عليه يورّد المبلغ ده.',
  ),

  // ── الإشعارات ──────────────────────────────────────────────────────────
  AssistantEntry(
    id: 'ntf-not-working',
    category: AssistantCategory.notifications,
    question: 'الإشعارات مش بتوصل، أعمل إيه؟',
    answer:
        'اتأكد إنك سمحت للتطبيق بالإشعارات من إعدادات التليفون. وعلى الآيفون '
        'لازم تفتح التطبيق من الأيقونة اللي على الشاشة، مش من المتصفح.',
  ),
  AssistantEntry(
    id: 'ntf-what',
    category: AssistantCategory.notifications,
    question: 'إيه اللي بيجيلي في الإشعارات؟',
    answer:
        'أصناف خلصت أو قربت تخلص، فواتير آجلة عدّت 30 يوم، قرب انتهاء الاشتراك، '
        'وطلبات توريد المندوبين. وكلها بتظهر كمان في جرس الإشعارات فوق.',
  ),

  AssistantEntry(
    id: 'ntf-inbox',
    category: AssistantCategory.notifications,
    question: 'إزاي أشوف الإشعارات القديمة؟',
    answer:
        'اضغط الجرس اللي فوق: فيه كل الإشعارات، ولكل واحد وقت، وفيه زرار «تعليم '
        'الكل كمقروء».',
  ),

  // ── الاشتراك ───────────────────────────────────────────────────────────
  AssistantEntry(
    id: 'sub-renew',
    category: AssistantCategory.subscription,
    question: 'إزاي أجدّد الاشتراك؟',
    answer:
        'من «الإعدادات» > «حسابي»: بتشوف الباقة والأيام المتبقية وزرار «تواصل '
        'عبر واتساب» للدعم. التفعيل يدوي وبيتم في دقائق بعد التأكيد.',
  ),
  AssistantEntry(
    id: 'sub-expired',
    category: AssistantCategory.subscription,
    question: 'الاشتراك خلص، بياناتي هتتمسح؟',
    answer:
        'لأ. الحساب بيروح لوضع القراءة فقط: بتشوف بياناتك وتقاريرك، بس مش هتقدر '
        'تسجل جديد لحد ما تجدد.',
  ),
  AssistantEntry(
    id: 'sub-plan',
    category: AssistantCategory.subscription,
    question: 'إيه اللي بتحدده الباقة؟',
    answer:
        'عدد المستخدمين والفروع والمنتجات المسموح بيها، وفيه باقة شهرية وسنوية.',
  ),

  // ── الإعدادات ──────────────────────────────────────────────────────────
  AssistantEntry(
    id: 'set-branch',
    category: AssistantCategory.settings,
    question: 'إزاي أضيف فرع؟',
    answer:
        'من «الإعدادات» > «الفروع» ضيف الفرع. ولو محتاج مخزن جديد، نفس الصفحة '
        'فيها «إضافة مخزن».',
  ),
  AssistantEntry(
    id: 'set-employee',
    category: AssistantCategory.settings,
    question: 'إزاي أضيف موظف وأحدد صلاحياته؟',
    answer:
        'من «الفريق» > «الموظفون» > «إضافة موظف»، وبعدها من علامة «الصلاحيات '
        'والأدوار» فوق تختار كل تبويب يفتح ولا لأ.',
  ),
  AssistantEntry(
    id: 'set-tax',
    category: AssistantCategory.settings,
    question: 'إزاي أظبط الضريبة والخصم؟',
    answer:
        'من «الإعدادات» > «إعدادات الشركة» > «البيع والضرائب»: نسبة الضريبة اللي '
        'بتتطبق على كل فاتورة جديدة، وأقصى نسبة خصم يقدر الكاشير يعملها.',
  ),
  AssistantEntry(
    id: 'set-logo',
    category: AssistantCategory.settings,
    question: 'إزاي أضيف شعار الشركة؟',
    answer:
        'من «الإعدادات» > «إعدادات الشركة» > «شعار الشركة»: صورة PNG أو JPG أقل '
        'من 500 كيلوبايت. الشعار بيظهر في الإيصالات.',
  ),
  AssistantEntry(
    id: 'set-printer',
    category: AssistantCategory.settings,
    question: 'إزاي أطبع على طابعة بلوتوث؟',
    answer:
        'من «الإعدادات» > «إعدادات الطابعة»: اختار الطابعة (بلوتوث أو USB) وشغّل '
        '«الطباعة المباشرة». الطابعة الحرارية مدعومة من التطبيق على أندرويد.',
  ),
  AssistantEntry(
    id: 'set-language',
    category: AssistantCategory.settings,
    question: 'اللغة والعملة؟',
    answer:
        'التطبيق عربي دلوقتي، والإنجليزي مقفول لحد ما الترجمة تخلص. العملة '
        'بتتقرأ من بيانات الشركة وبتظهر في الفواتير والتقارير.',
  ),
  AssistantEntry(
    id: 'set-password',
    category: AssistantCategory.settings,
    question: 'إزاي أغيّر كلمة السر؟',
    answer: 'من «الإعدادات» > «الملف الشخصي».',
  ),
];

/// بحث داخل الأسئلة والأجوبة.
///
/// بيرجّع كل الأسئلة لما [query] فاضية، وبيقسّم البحث على الكلمات: كل كلمة
/// لازم تتلاقى في السؤال أو الإجابة أو اسم القسم. بيتجاهل التشكيل واختلاف
/// رسم الألف والياء والتاء المربوطة، عشان «احول» تلاقي «أحوّل».
List<AssistantEntry> filterAssistantEntries({
  String query = '',
  AssistantCategory? category,
  List<AssistantEntry> entries = assistantEntries,
}) {
  final List<String> tokens = _normalizeArabic(query)
      .split(RegExp(r'\s+'))
      .where((String token) => token.isNotEmpty)
      .toList(growable: false);

  return entries.where((AssistantEntry entry) {
    if (category != null && entry.category != category) {
      return false;
    }
    if (tokens.isEmpty) {
      return true;
    }
    final String haystack = _normalizeArabic(
      '${entry.question} ${entry.answer} ${entry.category.label}',
    );
    return tokens.every(haystack.contains);
  }).toList(growable: false);
}

/// الحروف اللي ليها أكتر من رسم واحد في الكتابة.
const Map<String, String> _letterForms = <String, String>{
  'أ': 'ا',
  'إ': 'ا',
  'آ': 'ا',
  'ٱ': 'ا',
  'ى': 'ي',
  'ة': 'ه',
  'ؤ': 'و',
  'ئ': 'ي',
  'ـ': '',
};

String _normalizeArabic(String input) {
  final StringBuffer out = StringBuffer();
  for (final int rune in input.runes) {
    // التشكيل (فتحة، ضمة، كسرة، سكون، شدّة، تنوين) بيتشال من البحث.
    if (rune >= 0x064B && rune <= 0x0652) {
      continue;
    }
    final String letter = String.fromCharCode(rune);
    out.write(_letterForms[letter] ?? letter.toLowerCase());
  }
  return out.toString();
}
