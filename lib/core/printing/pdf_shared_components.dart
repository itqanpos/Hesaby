// lib/core/printing/pdf_shared_components.dart
//
// المكونات المشتركة لكل PDF في التطبيق.
// 🔒 الحماية: كل أحجام الخطوط مقيدة بحدود قصوى (hard caps) حتى لا تنفجر
// الصفحة بسبب fontScale مرتفع أو مرور قيمة مكبّرة مسبقاً (double-scaling).

import 'dart:typed_data';
import '../../app/theme/app_colors.dart' show AppSpacing;
import '../money/money_format.dart';

import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart' show PdfGoogleFonts;

import '../../features/settings/domain/entities/print_style_settings.dart';
import '../utils/formatters.dart';

// ============================================================================
// Fonts
// ============================================================================

abstract final class PdfSharedFonts {
  static Future<pw.Font>? _regularFuture;
  static Future<pw.Font>? _boldFuture;

  /// How long an export waits for a font from the network when the bundled
  /// file is missing. Without a bound, a stalled download leaves the export
  /// future pending and the print dialog spins forever.
  static const Duration networkTimeout = Duration(seconds: 10);

  /// مسافة الكلمة في الإيصال.
  ///
  /// خط Cairo مسافته 0.22em (مقاس لاتيني). على مقاس الإيصال (7–9pt) دي
  /// بتطلع أقل من 0.3mm بياض، والحرفين اللي حوالينها (زي «ز» و«ر») حبرهم
  /// بيوصل لآخر الـadvance، فالكلمتين بيقروا كلمة واحدة: «أرز بلدي» بتتقرأ
  /// «أرزبلدي». الـlayout نفسه بيحترم المسافة (اتقاس: كل مسافة بتزود
  /// 0.220em بالظبط)، فالمشكلة في مقاس المسافة مش في الـshaper.
  /// 1.5 × 0.22 = 0.33em، وده اللي بيبان على الورق.
  static const double wordSpacing = 1.5;

  static Future<pw.ThemeData> loadTheme() async {
    final pw.Font regular = await _regular();
    final pw.Font bold = await _bold();
    // The italic slots are set too: without them any italic run (the footer's
    // thank-you line) falls back to Helvetica, which has no Arabic glyphs.
    return pw.ThemeData.withFont(
      base: regular,
      bold: bold,
      italic: regular,
      boldItalic: bold,
    );
  }

  static Future<pw.Font> _regular() => _regularFuture ??=
      _load('Cairo-Regular.ttf', PdfGoogleFonts.cairoRegular);

  static Future<pw.Font> _bold() =>
      _boldFuture ??= _load('Cairo-Bold.ttf', PdfGoogleFonts.cairoBold);

  /// The bundled font first, so printing never depends on the network; the
  /// downloadable font is a bounded fallback and Helvetica the last resort.
  /// This never throws, so the caller can never hang on a font.
  static Future<pw.Font> _load(
    String fileName,
    Future<pw.Font> Function() fallback,
  ) async {
    try {
      final ByteData data = await rootBundle.load('assets/fonts/$fileName');
      return pw.Font.ttf(data);
    } on Object {
      // Not bundled in this build. Fall through to the network.
    }
    try {
      return await fallback().timeout(networkTimeout);
    } on Object {
      return pw.Font.helvetica();
    }
  }
}

// ============================================================================
// Style (with hard caps)
// ============================================================================

abstract final class PdfSharedStyle {
  /// Absolute maximum size in PDF points. Nothing in the header can exceed
  /// this — protects against `fontScale` set too high in settings, or
  /// against callers accidentally passing a pre-scaled value (double
  /// scaling).
  static const double maxHeaderPointSize = 22.0;

  /// Absolute minimum so text never becomes unreadably tiny.
  static const double minHeaderPointSize = 8.0;

  static pw.FontWeight weight(
    PrintStyleSettings style, {
    bool emphasized = false,
  }) {
    if (emphasized || style.isBoldBase) {
      return pw.FontWeight.bold;
    }
    return pw.FontWeight.normal;
  }

  /// Scaled size with hard clamp (8–22 pt).
  static double size(PrintStyleSettings style, double base) {
    return (base * style.fontScale).clamp(minHeaderPointSize, maxHeaderPointSize);
  }
}

// ============================================================================
// Formatting
// ============================================================================

abstract final class PdfSharedFormat {
  /// رمز العملة الحالية للشركة.
  ///
  /// ما ينفعش يبقى `const` زي الأول: الرمز بيتغيّر مع إعداد العملة في
  /// «بيانات الشركة»، ومصدره الوحيد [AppFormatters].
  static String get defaultCurrency => AppFormatters.currencySymbol;

  static String norm(String input) {
    final StringBuffer out = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      final int c = input.codeUnitAt(i);
      switch (c) {
        case 0x0660: out.write('0'); break;
        case 0x0661: out.write('1'); break;
        case 0x0662: out.write('2'); break;
        case 0x0663: out.write('3'); break;
        case 0x0664: out.write('4'); break;
        case 0x0665: out.write('5'); break;
        case 0x0666: out.write('6'); break;
        case 0x0667: out.write('7'); break;
        case 0x0668: out.write('8'); break;
        case 0x0669: out.write('9'); break;
        case 0x066B: out.write('.'); break;
        case 0x066C: out.write(','); break;
        case 0x200E:
        case 0x200F:
        case 0x202A:
        case 0x202B:
        case 0x202C:
        case 0x202D:
        case 0x202E:
          break;
        default:
          out.writeCharCode(c);
      }
    }
    return _keepSpaceAfterArabic(_fixIsolatedYaa(out.toString()));
  }

  /// الياء المنفصلة بتختفي من المطبوع.
  ///
  /// الـshaper في مكتبة `pdf` بيبعت `U+064A` الأساسي، والخط بيرسم له جليف
  /// غلط (بيطلع شكل حرف لاتيني بيدوب في السطر) — فـ«شاي العروسة» بتطبع
  /// «شا العروسة». الياء الموصولة (علي · ني · كرسي) سليمة، والمشكلة في
  /// الشكل المنفصل بس.
  ///
  /// الحل: الياء المنفصلة تتحول لكود الجليف المنفصل اللي الخط عنده فعلًا
  /// (`U+FEF0` في Cairo). `U+FEF1` مش موجود في الخط، و`U+FEF2` بيطلع نفس
  /// الجليف الغلط.
  ///
  /// «منفصلة» = مش موصولة باللي قبلها (حرف مش موصول أو مش حرف) ومش موصولة
  /// باللي بعدها (مش حرف عربي).
  static String _fixIsolatedYaa(String input) {
    if (!input.contains('\u064A')) {
      return input;
    }
    final StringBuffer out = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      final int c = input.codeUnitAt(i);
      if (c == _yaa) {
        final int prev = i > 0 ? input.codeUnitAt(i - 1) : 0;
        final int next = i + 1 < input.length ? input.codeUnitAt(i + 1) : 0;
        if (!_joinsForward(prev) && !_isArabicLetter(next)) {
          out.writeCharCode(_yaaIsolatedGlyph);
          continue;
        }
      }
      out.writeCharCode(c);
    }
    return out.toString();
  }

  static const int _yaa = 0x064A;

  /// الجليف المنفصل للياء في خط Cairo.
  static const int _yaaIsolatedGlyph = 0xFEF0;

  /// الحروف اللي مش بتوصل باللي بعدها.
  static const Set<int> _nonJoiningLetters = <int>{
    0x0621, // ء
    0x0622, // آ
    0x0623, // أ
    0x0624, // ؤ
    0x0625, // إ
    0x0627, // ا
    0x0629, // ة
    0x062F, // د
    0x0631, // ر
    0x0632, // ز
    0x0648, // و
    0x0649, // ى
  };

  static bool _isArabicLetter(int c) =>
      (c >= 0x0621 && c <= 0x064A) || (c >= 0x0660 && c <= 0x0669);

  /// بيتوصل باللي بعده؟
  static bool _joinsForward(int c) {
    if (!_isArabicLetter(c)) return false;
    if (c >= 0x0660 && c <= 0x0669) return false; // أرقام
    return !_nonJoiningLetters.contains(c);
  }

  /// المسافة اللي بعد أي حرف عربي بتتبلع في الـPDF.
  ///
  /// الـshaper بيشيل المسافة اللي في آخر المقطع العربي، فاللي بيطلع على الورق
  /// «سكرأبيض» بدل «سكر أبيض» — وده بيبان في كل فاتورة وكشف، مش في مستند
  /// واحد. الحل: المسافة بتتحوّل لـNBSP + مسافة عادية، والاتنين بيتطبعوا.
  ///
  /// اتأكدت بالعين على 300dpi مقابل أربع صيغ: المسافة العادية، NBSP لوحده،
  /// thin space، وNBSP + مسافة. التلاتة الأولانيين بيسيبوا الكلمة ملزوقة،
  /// والرابعة بس هي اللي بتطلع مسافة.
  ///
  /// الدالة idempotent: بترجّع أي NBSP لمسافة عادية الأول، فلو النص عدّى
  /// عليها مرتين الحجم مايكبرش.
  static String _keepSpaceAfterArabic(String input) {
    final String cleaned = input.replaceAll('\u00A0 ', ' ');
    return cleaned.replaceAllMapped(
      RegExp(r'([\u0600-\u06FF]) (?=\S)'),
      (Match m) => '${m[1]}\u00A0 ',
    );
  }

  /// نفس شكل المبلغ في كل المستندات: منزلتين عشريتين دايماً + رمز العملة.
  /// التفويض لـ[MoneyFormat] عشان الإيصالات والتقارير ما يختلفوش تاني.
  /// ⚠️ **متلمسش ترتيب الرقم والرمز هنا.**
  ///
  /// على الورق العربي بيطلع «ج.م 19,060.00» — الرمز قبل الرقم — وده مقصود
  /// ومش باج: الفقرة اتجاهها RTL فالرمز بياخد أول المقطع. جربنا نفرض LTR
  /// على المبلغ عشان الرقم ييجي الأول، والنتيجة إن **الرمز العربي نفسه
  /// بيتكسر** («19,060.00 +.+») لأن الحروف بتترسم من غير تشكيل في مقطع
  /// LTR. اتأكدنا بالعين على أربع صيغ (عادي / LTR / LTR شمال / عادي شمال)
  /// وكل اللي فيها الرقم الأول كسرت الرمز.
  ///
  /// يعني «إصلاح» الترتيب = تخريب الرمز في كل مستند. سيبها زي ما هي.
  static String money(
    double value, {
    String? currency,
    bool? showCurrency,
  }) {
    // ⚠️ متحطّش علامات عزل اتجاه (U+2066/U+2069) هنا: خط الـPDF بيرسمها
    // مربعات ظاهرة. الاتجاه بيتظبط على `pw.Text` نفسه بـ`textDirection: ltr`
    // في كل مكان بيطبع مبلغ.
    return MoneyFormat.money(
      value,
      currency: currency ?? defaultCurrency,
      showCurrency: showCurrency,
    );
  }

  static String quantity(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }

  static String date(DateTime value) {
    final DateTime local = value.toLocal();
    final String y = local.year.toString().padLeft(4, '0');
    final String m = local.month.toString().padLeft(2, '0');
    final String d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String dayDate(DateTime value) {
    final DateTime local = value.toLocal();
    final int wd = local.weekday;
    final String day = _arabicDays[(wd - 1).clamp(0, 6)];
    final String y = local.year.toString().padLeft(4, '0');
    final String m = local.month.toString().padLeft(2, '0');
    final String d = local.day.toString().padLeft(2, '0');
    final int h24 = local.hour;
    final int h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
    final String ampm = h24 >= 12 ? 'م' : 'ص';
    final String hh = h12.toString().padLeft(2, '0');
    final String mm = local.minute.toString().padLeft(2, '0');
    return '$day  $y/$m/$d  $hh:$mm $ampm';
  }

  static String period(DateTime? from, DateTime? to) {
    if (from == null && to == null) return 'من البداية حتى الآن';
    if (from != null && to != null) {
      return 'من ${date(from)} إلى ${date(to)}';
    }
    if (from != null) return 'من ${date(from)}';
    return 'حتى ${date(to!)}';
  }

  static const List<String> _arabicDays = <String>[
    'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد',
  ];
}

// ============================================================================
// Title Box (with hard cap)
// ============================================================================

abstract final class PdfSharedTitle {
  static pw.Widget build(
    String title,
    PrintStyleSettings style, {
    double fontSize = 14,
  }) {
    // 🔒 Hard cap — prevents any blow-up (double-scaled or oversized).
    final double safeSize =
        PdfSharedStyle.size(style, fontSize).clamp(10.0, 18.0);

    return pw.Center(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.black, width: 1),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
        ),
        child: pw.Text(
          PdfSharedFormat.norm(title),
          style: pw.TextStyle(
            fontSize: safeSize,
            fontWeight: PdfSharedStyle.weight(style, emphasized: true),
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Header (all sizes hard-capped)
// ============================================================================

abstract final class PdfSharedHeader {
  static pw.Widget build({
    required String title,
    required PrintStyleSettings style,
    String? companyName,
    String? branchName,
    String? address,
    String? phone,

    /// كلمة قبل رقم التليفون. `null` = الرقم لوحده زي ورق الإيصالات اللي
    /// محمد باعتها (٢٦ ديسمبر).
    String? phoneLabel = 'هاتف',
    String? taxNumber,
    String? commercialRegister,
    String? subtitle,
    Uint8List? logoBytes,
    double logoWidth = 130,
    double titleFontSize = 14,
  }) {
    // Every font here is clamped explicitly — no caller can make the
    // header explode, even if it passes `s.title` (pre-scaled) instead
    // of an unscaled base value.
    final double companySize =
        PdfSharedStyle.size(style, 16).clamp(12.0, 22.0);
    final double smallSize =
        PdfSharedStyle.size(style, 9).clamp(8.0, 12.0);
    final double subtitleSize =
        PdfSharedStyle.size(style, 12).clamp(10.0, 15.0);

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: <pw.Widget>[
        if (logoBytes != null && logoBytes.isNotEmpty) ...<pw.Widget>[
          pw.Center(
            child: pw.Image(
              pw.MemoryImage(logoBytes),
              width: logoWidth,
              fit: pw.BoxFit.contain,
            ),
          ),
          pw.SizedBox(height: 6),
        ],
        if (companyName != null && companyName.trim().isNotEmpty) ...<pw.Widget>[
          pw.Center(
            child: pw.Text(
              PdfSharedFormat.norm(companyName),
              style: pw.TextStyle(
                fontSize: companySize,
                fontWeight: PdfSharedStyle.weight(style, emphasized: true),
                letterSpacing: 0.3,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ),
          pw.SizedBox(height: 2),
        ],
        if (address != null && address.trim().isNotEmpty) ...<pw.Widget>[
          pw.Center(
            child: pw.Text(
              PdfSharedFormat.norm(address),
              style: pw.TextStyle(
                fontSize: smallSize,
                color: PdfColors.grey700,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ),
        ],
        if (phone != null && phone.trim().isNotEmpty) ...<pw.Widget>[
          pw.Center(
            child: pw.Text(
              PdfSharedFormat.norm(
                (phoneLabel == null || phoneLabel.trim().isEmpty)
                    ? phone
                    : '$phoneLabel: $phone',
              ),
              style: pw.TextStyle(
                fontSize: smallSize,
                color: PdfColors.grey700,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ),
        ],
        if (branchName != null && branchName.trim().isNotEmpty) ...<pw.Widget>[
          pw.Center(
            child: pw.Text(
              PdfSharedFormat.norm(branchName),
              style: pw.TextStyle(
                fontSize: smallSize,
                color: PdfColors.grey700,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ),
        ],
        if (taxNumber != null && taxNumber.trim().isNotEmpty) ...<pw.Widget>[
          pw.Center(
            child: pw.Text(
              PdfSharedFormat.norm('الرقم الضريبي: $taxNumber'),
              style: pw.TextStyle(
                fontSize: smallSize,
                color: PdfColors.grey700,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ),
        ],
        if (commercialRegister != null && commercialRegister.trim().isNotEmpty) ...<pw.Widget>[
          pw.Center(
            child: pw.Text(
              PdfSharedFormat.norm('السجل التجاري: $commercialRegister'),
              style: pw.TextStyle(
                fontSize: smallSize,
                color: PdfColors.grey700,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ),
        ],
        pw.SizedBox(height: 8),
        PdfSharedTitle.build(title, style, fontSize: titleFontSize),
        if (subtitle != null && subtitle.trim().isNotEmpty) ...<pw.Widget>[
          pw.SizedBox(height: 4),
          pw.Center(
            child: pw.Text(
              PdfSharedFormat.norm(subtitle),
              style: pw.TextStyle(
                fontSize: subtitleSize,
                fontWeight: PdfSharedStyle.weight(style, emphasized: true),
              ),
              textAlign: pw.TextAlign.center,
            ),
          ),
        ],
        pw.SizedBox(height: 8),
      ],
    );
  }
}

// ============================================================================
// Footer
// ============================================================================

abstract final class PdfSharedFooter {
  static const String defaultThankYou = 'شكراً لتعاملكم معنا';

  static pw.Widget build(
    pw.Context context,
    PrintStyleSettings style, {
    String? customText,
    bool showPageNumber = true,
  }) {
    final String text = (customText ?? '').trim().isEmpty
        ? defaultThankYou
        : customText!.trim();

    final String pageStr = (showPageNumber && context.pagesCount > 0)
        ? 'صفحة ${context.pageNumber} من ${context.pagesCount}'
        : '';

    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 8),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          pw.Divider(thickness: 0.4, color: PdfColors.grey400),
          pw.SizedBox(height: 4),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: <pw.Widget>[
              pw.Text(
                text,
                style: pw.TextStyle(
                  fontSize: PdfSharedStyle.size(style, 8).clamp(6.0, 10.0),
                  color: PdfColors.grey700,
                  fontStyle: pw.FontStyle.italic,
                ),
              ),
              if (pageStr.isNotEmpty)
                pw.Text(
                  pageStr,
                  style: pw.TextStyle(
                    fontSize: PdfSharedStyle.size(style, 8).clamp(6.0, 10.0),
                    color: PdfColors.grey600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Table
// ============================================================================

/// هندسة صفحة الورق الحراري (80 مم): الهوامش وارتفاع الصفحة.
///
/// كانت أرقام مكتوبة بالإيد في كل مكان بيبني ورق حراري، والورق ضيق فالفارق
/// بين 6 و8 مم بيبان. التوكن هنا هو المرجع.
abstract final class PdfSharedThermalPage {
  /// هامش الصفحة الحراري — من مقياس المسافات الموحّد.
  static const pw.EdgeInsets margin = pw.EdgeInsets.all(AppSpacing.s6);

  /// عرض الورق.
  static const double widthMm = 80;

  /// أقصى ارتفاع صفحة (طول قصير) — الطويل بيتقسّم عليه.
  static const double maxHeightMm = 297;
}

abstract final class PdfSharedTable {
  static final pw.TableBorder border = pw.TableBorder.all(
    color: PdfColors.grey700,
    width: 0.5,
  );

  static const pw.BoxDecoration headerDecoration = pw.BoxDecoration(
    color: PdfColors.grey300,
  );

  static pw.BoxDecoration? zebraDecoration(bool isOdd) =>
      isOdd ? const pw.BoxDecoration(color: PdfColors.grey100) : null;

  static const pw.BoxDecoration totalsDecoration = pw.BoxDecoration(
    color: PdfColors.grey200,
  );
}
