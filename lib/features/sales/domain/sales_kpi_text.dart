// lib/features/sales/domain/sales_kpi_text.dart
//
// صيغة العدد بالعربي في وصف كروت شاشة الفواتير.
//
// العربي مش بيستخدم المفرد بعد كل الأرقام: ١ «فاتورة واحدة»، ٢ «فاتورتان»،
// ٣–١٠ جمع «فواتير»، ١١ وفوق مفرد «فاتورة». يعني «3 فاتورة» و«15 فواتير»
// الاتنين غلط وبيبانوا لأي مستخدم عربي. الأرقام نفسها باللاتيني زي باقي
// الشاشة (شوف `AppFormatters.integer`).
//
// الكلام هنا مشترك بين كروت الموبايل (`SalesKpiRow`) وشريط الديسكتوب، عشان
// الاتنين يقولوا نفس الجملة على نفس الفترة.

import '../../../core/utils/formatters.dart';

/// العدد + الاسم بصيغته الصحيحة: «3 فواتير» · «15 فاتورة» · «فاتورتان».
String invoiceCountPhrase(int count) {
  final String n = AppFormatters.integer(count);
  if (count == 1) {
    return 'فاتورة واحدة';
  }
  if (count == 2) {
    return 'فاتورتان';
  }
  if (count >= 3 && count <= 10) {
    return '$n فواتير';
  }
  return '$n فاتورة';
}

/// وصف كارت «مبيعات» على الموبايل: عدد الفواتير بس، من غير «هذا الشهر».
///
/// الشاشة كلها على الشهر، والكارت اللي جنبه («متبقي») مش مكتوب فيه الفترة،
/// فذكرها في كارت واحد كان هيبقى غير متسق. وكمان الكارت ثلث الشاشة: كل حرف
/// زيادة بيتحسب، والنص الطويل بيتقصّ.
String monthInvoicesLabel(int count) {
  if (count <= 0) {
    return 'لا فواتير';
  }
  return invoiceCountPhrase(count);
}

/// نفس العدد في شريط الديسكتوب: هناك مساحة، فبنقول الفترة صريحة.
String monthInvoicesNote(int count) {
  if (count <= 0) {
    return 'لا فواتير هذا الشهر';
  }
  return '${invoiceCountPhrase(count)} هذا الشهر';
}

/// وصف كارت «متبقي»: عدد الفواتير اللي عليها متبقي.
///
/// `null` معناها مفيش سطر خالص: صفر فواتير عليها متبقي مش محتاج شرح، وسطر
/// فاضي جوه الكارت بيبقى ضوضاء.
String? uncollectedInvoicesSubtitle(int count) {
  if (count <= 0) {
    return null;
  }
  return 'متبقي ${invoiceCountPhrase(count)}';
}
