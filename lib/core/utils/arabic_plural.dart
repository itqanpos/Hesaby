// lib/core/utils/arabic_plural.dart

/// عدّ عربي سليم: ١ «زيارة واحدة» · ٢ «زيارتين» · ٣–١٠ «زيارات» · ١١+ «زيارة».
///
/// العربي مش بيحط الاسم جمع بعد ١١، فـ«24 زيارات» غلط و«24 زيارة» صح.
/// [one] و[two] بيرجعوا من غير الرقم (الواحد والتاني بيتضمنوا العدد في
/// صيغتهم)، والباقي بيرجعوا «الرقم + الاسم».
String arabicPlural(
  int count, {
  required String one,
  required String two,
  required String few,
  required String many,
}) {
  if (count == 1) return one;
  if (count == 2) return two;
  if (count >= 3 && count <= 10) return '$count $few';
  return '$count $many';
}

/// الاسم بس من غير الرقم — للاستخدام لما الرقم بيتعرض في خانة لوحده
/// (زي شريط الأرقام: «24» + «زيارة»).
///
/// خد بالك: للعدد ٢ الصيغة الصح «زيارتان» وهي شايلة الرقم جوّاها، فلو
/// استخدمت الدالة دي مع ٢ لازم تخفي خانة الرقم.
String arabicCountNoun(
  int count, {
  required String one,
  required String two,
  required String few,
  required String many,
}) {
  if (count == 1) return one;
  if (count == 2) return two;
  if (count >= 3 && count <= 10) return few;
  return many;
}
