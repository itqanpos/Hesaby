// lib/features/purchases/data/services/invoice_scan_parser.dart
//
// تحويل رد المحرك (JSON) لـ[ScannedInvoice].
//
// الملف ده Dart خالص (مفيش شبكة ولا Flutter) عشان يتست على ردود حقيقية
// ومش حقيقية من غير مفتاح ولا إنترنت. كل التسامح مع ردود الموديل هنا:
// قيمة ملفوفة {value, confidence} أو قيمة سادة، أرقام عربية، عملة، تواريخ
// بصيغ مختلفة، وسطور ناقصة.

import 'dart:convert';

import '../../domain/entities/invoice_scan.dart';

class InvoiceScanFormatException implements Exception {
  const InvoiceScanFormatException(this.message);
  final String message;

  @override
  String toString() => 'InvoiceScanFormatException: $message';
}

/// بيقرا رد الموديل. بيرمي [InvoiceScanFormatException] لو مفيش JSON أصلًا.
ScannedInvoice parseInvoiceScan(String raw) {
  final Map<String, Object?>? map = _extractObject(raw);
  if (map == null) {
    throw const InvoiceScanFormatException('no json object in response');
  }

  return ScannedInvoice(
    supplierName: _stringField(map, <String>['supplier_name', 'supplier', 'vendor']),
    invoiceNumber:
        _stringField(map, <String>['invoice_number', 'invoice_no', 'number']),
    date: _dateField(map, <String>['date', 'invoice_date']),
    lines: _lines(map),
    printedTotal: _numberField(map, <String>['printed_total', 'total', 'grand_total']),
    printedTax: _numberField(map, <String>['printed_tax', 'tax', 'vat']),
    printedDiscount:
        _numberField(map, <String>['printed_discount', 'discount']),
  );
}

// ---------------------------------------------------------------------------
// JSON
// ---------------------------------------------------------------------------

Map<String, Object?>? _extractObject(String raw) {
  String text = raw.trim();
  // الموديل ساعات بيلف الـJSON في ```json ... ```
  final int fence = text.indexOf('```');
  if (fence != -1) {
    final int start = text.indexOf('\n', fence);
    final int end = text.lastIndexOf('```');
    if (start != -1 && end > start) text = text.substring(start + 1, end);
  }
  final int first = text.indexOf('{');
  final int last = text.lastIndexOf('}');
  if (first == -1 || last <= first) return null;
  try {
    final Object? decoded = jsonDecode(text.substring(first, last + 1));
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// الحقل ممكن يكون `{value: x, confidence: y}` أو `x` سادة.
(Object?, double) _unwrap(Object? node) {
  if (node is Map) {
    final Object? value = node['value'] ?? node['text'] ?? node['amount'];
    final Object? conf = node['confidence'] ?? node['score'];
    return (value, _confidence(conf));
  }
  return (node, 1);
}

double _confidence(Object? raw) {
  final double? d = _number(raw);
  if (d == null) return 0;
  final double v = d > 1 && d <= 100 ? d / 100 : d;
  if (v.isNaN) return 0;
  return v.clamp(0, 1).toDouble();
}

Object? _first(Map<String, Object?> map, List<String> keys) {
  for (final String k in keys) {
    final Object? v = map[k];
    if (v != null) return v;
  }
  return null;
}

ScannedField<String> _stringField(Map<String, Object?> map, List<String> keys) {
  final (Object?, double) pair = _unwrap(_first(map, keys));
  final String? text = pair.$1?.toString().trim();
  if (text == null || text.isEmpty) return const ScannedField<String>.empty();
  return ScannedField<String>(value: text, confidence: pair.$2);
}

ScannedField<double> _numberField(Map<String, Object?> map, List<String> keys) {
  final (Object?, double) pair = _unwrap(_first(map, keys));
  final double? value = _number(pair.$1);
  if (value == null) return const ScannedField<double>.empty();
  return ScannedField<double>(value: value, confidence: pair.$2);
}

ScannedField<DateTime> _dateField(Map<String, Object?> map, List<String> keys) {
  final (Object?, double) pair = _unwrap(_first(map, keys));
  final DateTime? value = parseInvoiceDate(pair.$1?.toString());
  if (value == null) return const ScannedField<DateTime>.empty();
  return ScannedField<DateTime>(value: value, confidence: pair.$2);
}

List<ScannedLine> _lines(Map<String, Object?> map) {
  final Object? raw = _first(map, <String>['lines', 'items', 'products']);
  if (raw is! List) return const <ScannedLine>[];

  final List<ScannedLine> out = <ScannedLine>[];
  for (final Object? entry in raw) {
    if (entry is! Map) continue;
    final (Object?, double) namePair = _unwrap(
      entry['name'] ?? entry['product'] ?? entry['description'],
    );
    final String name = namePair.$1?.toString().trim() ?? '';
    if (name.isEmpty) continue;

    final (Object?, double) qtyPair = _unwrap(entry['quantity'] ?? entry['qty']);
    final (Object?, double) costPair = _unwrap(
      entry['unit_cost'] ?? entry['price'] ?? entry['unit_price'] ?? entry['cost'],
    );

    final double quantity = _number(qtyPair.$1) ?? 0;
    final double unitCost = _number(costPair.$1) ?? 0;

    // ثقة السطر = أقل ثقة بين ثقة السطر نفسه (لو الموديل بعتها) وثقة
    // الاسم والكمية والسعر: السطر كله بيتعلّم «راجعني» لو أي جزء مش متأكد.
    final Object? rawLineConfidence = entry['confidence'];
    final double confidence = <double>[
      namePair.$2,
      qtyPair.$2,
      costPair.$2,
      if (rawLineConfidence != null) _confidence(rawLineConfidence),
    ].reduce((double a, double b) => a < b ? a : b);

    out.add(
      ScannedLine(
        name: name,
        quantity: quantity < 0 ? 0 : quantity,
        unitCost: unitCost < 0 ? 0 : unitCost,
        confidence: confidence,
      ),
    );
  }
  return out;
}

// ---------------------------------------------------------------------------
// أرقام وتواريخ
// ---------------------------------------------------------------------------

/// بيفهم 12.50 · "12.50" · "١٢٫٥٠" · "12,50" · "12.50 ج.م".
double? _number(Object? raw) {
  if (raw == null) return null;
  if (raw is num) return raw.toDouble();

  String text = raw.toString().trim();
  if (text.isEmpty) return null;

  // أرقام عربية (٠-٩ و ۰-۹) والفاصلة العشرية العربية.
  const String arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  const String persianDigits = '۰۱۲۳۴۵۶۷۸۹';
  final StringBuffer normalized = StringBuffer();
  for (final int rune in text.runes) {
    final int a = arabicDigits.indexOf(String.fromCharCode(rune));
    final int p = persianDigits.indexOf(String.fromCharCode(rune));
    if (a != -1) {
      normalized.write(a);
    } else if (p != -1) {
      normalized.write(p);
    } else if (rune == 0x066B || rune == 0x066C) {
      normalized.write('.');
    } else if (rune == 0x060C) {
      normalized.write(',');
    } else {
      normalized.writeCharCode(rune);
    }
  }
  text = normalized.toString();

  // شيل العملة والحروف، وسيب الأرقام والنقطة والعلامة.
  text = text.replaceAll(RegExp(r'[^\d\.\-,]'), '');
  if (text.isEmpty) return null;

  // نقطة زايدة من عملة زي «ج.م» بعد شيل الحروف: "85.50." → "85.50".
  text = text.replaceAll(RegExp(r'\.+'), '.');
  text = text.replaceAll(RegExp(r'^\.+|\.+$'), '');
  if (text.isEmpty) return null;

  // "1,250.00" → شيل الفواصل الألفية.
  if (text.contains('.') && text.contains(',')) {
    text = text.replaceAll(',', '');
  } else if (text.contains(',') && !text.contains('.')) {
    text = text.replaceAll(',', '.');
  }
  return double.tryParse(text);
}

/// بيفهم 2026-12-03 · 03/12/2026 · 3-12-2026.
DateTime? parseInvoiceDate(String? raw) {
  if (raw == null) return null;
  final String text = raw.trim();
  if (text.isEmpty) return null;

  final RegExpMatch? iso =
      RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(text);
  if (iso != null) {
    return _date(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
  }

  final RegExpMatch? dmy =
      RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})').firstMatch(text);
  if (dmy != null) {
    return _date(
      int.parse(dmy.group(3)!),
      int.parse(dmy.group(2)!),
      int.parse(dmy.group(1)!),
    );
  }
  return null;
}

DateTime? _date(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final DateTime value = DateTime(year, month, day);
  if (value.year != year || value.month != month || value.day != day) {
    return null;
  }
  return value;
}
