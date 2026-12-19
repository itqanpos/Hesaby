// lib/features/product_import/data/services/xlsx_table_reader.dart

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../domain/entities/import_plan.dart';

/// قارئ xlsx بسيط: بيفك الضغط ويقرا XML بنفسه.
///
/// مش بنستخدم حزمة جاهزة لأن اللي جرّبناها بتقع على ملفات سليمة: Excel بيكتب
/// مسار الشيت نسبي (`worksheets/sheet1.xml`)، لكن ملفات بتتولد من برامج تانية
/// (openpyxl مثلًا) بتكتبه مطلق (`/xl/worksheets/sheet1.xml`)، والحزمة كانت
/// بتفترض النسبي وتضرب null check. ملف صاحب المحل ممكن يطلع من أي برنامج،
/// فالقراءة هنا بتتعامل مع الحالتين، ومع النصوص المخزنة inline أو في
/// sharedStrings، وبتسيب الأرقام زي ما هي.
///
/// اللي مش بيتقرا: تنسيق الخلايا (تواريخ بتطلع رقم تسلسلي، ونسبة مئوية بتطلع
/// 0.15). أعمدة الاستيراد أسماء وأسعار وكميات، فده مقبول ومكتوب هنا عشان
/// يفضل معروف.
List<List<String>> readXlsxCells(Uint8List bytes) {
  final Map<String, ArchiveFile> files = _unzip(bytes);

  final ArchiveFile? workbook = _find(files, 'xl/workbook.xml');
  if (workbook == null) {
    throw const ImportException('الملف مش مقروء كـ Excel.');
  }

  final XmlDocument workbookXml = _parse(workbook);
  final Map<String, String> rels = _readRels(files);

  final List<XmlElement> sheets = workbookXml
      .findAllElements('sheet')
      .where((XmlElement element) =>
          (element.getAttribute('state') ?? 'visible') != 'hidden')
      .toList(growable: false);

  for (int index = 0; index < sheets.length; index++) {
    final XmlElement sheet = sheets[index];
    final String? relId = _relId(sheet);
    final String? target = relId == null ? null : rels[relId];
    final String path = _resolveTarget(
      target,
      fallback: 'xl/worksheets/sheet${index + 1}.xml',
    );
    final ArchiveFile? sheetFile = _find(files, path);
    if (sheetFile == null) continue;

    final List<List<String>> rows =
        _readSheet(_parse(sheetFile), _readSharedStrings(files));
    if (rows.any((List<String> row) =>
        row.any((String value) => value.trim().isNotEmpty))) {
      return rows;
    }
  }

  throw const ImportException('الملف فاضي.');
}

// -----------------------------------------------------------------------------
// zip
// -----------------------------------------------------------------------------

Map<String, ArchiveFile> _unzip(Uint8List bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const ImportException('الملف مش مقروء كـ Excel.');
  }
  final Map<String, ArchiveFile> files = <String, ArchiveFile>{};
  for (final ArchiveFile file in archive.files) {
    if (!file.isFile) continue;
    files[_normalize(file.name)] = file;
  }
  return files;
}

String _normalize(String path) {
  String value = path.replaceAll('\\', '/');
  while (value.startsWith('/')) {
    value = value.substring(1);
  }
  return value.toLowerCase();
}

ArchiveFile? _find(Map<String, ArchiveFile> files, String path) =>
    files[_normalize(path)];

String _resolveTarget(String? target, {required String fallback}) {
  if (target == null || target.isEmpty) return fallback;
  final String clean = target.replaceAll('\\', '/');
  if (clean.startsWith('/')) return _normalize(clean);
  // المسار النسبي بيتحسب من مجلد xl.
  return _normalize('xl/$clean');
}

XmlDocument _parse(ArchiveFile file) {
  try {
    return XmlDocument.parse(utf8.decode(_bytes(file), allowMalformed: true));
  } catch (_) {
    throw const ImportException('الملف مش مقروء كـ Excel.');
  }
}

List<int> _bytes(ArchiveFile file) {
  final Object content = file.content as Object;
  if (content is Uint8List) return content;
  if (content is List<int>) return content;
  throw const ImportException('الملف مش مقروء كـ Excel.');
}

String? _relId(XmlElement sheet) {
  for (final XmlAttribute attribute in sheet.attributes) {
    if (attribute.name.local == 'id' &&
        attribute.name.prefix == 'r') {
      return attribute.value;
    }
  }
  return null;
}

Map<String, String> _readRels(Map<String, ArchiveFile> files) {
  final ArchiveFile? file = _find(files, 'xl/_rels/workbook.xml.rels');
  if (file == null) return const <String, String>{};
  final XmlDocument document = _parse(file);
  final Map<String, String> result = <String, String>{};
  for (final XmlElement element in document.findAllElements('Relationship')) {
    final String? id = element.getAttribute('Id');
    final String? target = element.getAttribute('Target');
    if (id != null && target != null) result[id] = target;
  }
  return result;
}

List<String> _readSharedStrings(Map<String, ArchiveFile> files) {
  final ArchiveFile? file = _find(files, 'xl/sharedStrings.xml');
  if (file == null) return const <String>[];
  final XmlDocument document = _parse(file);
  final List<String> result = <String>[];
  for (final XmlElement item in document.findAllElements('si')) {
    final StringBuffer buffer = StringBuffer();
    for (final XmlElement text in item.findAllElements('t')) {
      // نصوص phonetic بتتجاهل: مش جزء من قيمة الخلية.
      if (text.parentElement?.name.local == 'rPh') continue;
      buffer.write(text.innerText);
    }
    result.add(buffer.toString());
  }
  return result;
}

// -----------------------------------------------------------------------------
// sheet
// -----------------------------------------------------------------------------

List<List<String>> _readSheet(XmlDocument document, List<String> sharedStrings) {
  final List<List<String>> rows = <List<String>>[];
  final Iterable<XmlElement> rowElements = document.findAllElements('row');
  int nextRow = 0;
  for (final XmlElement row in rowElements) {
    final String? rowRef = row.getAttribute('r');
    final int rowIndex =
        rowRef == null ? nextRow : (int.tryParse(rowRef) ?? nextRow + 1) - 1;
    nextRow = rowIndex + 1;

    final Map<int, String> cells = <int, String>{};
    int nextColumn = 0;
    for (final XmlElement cell in row.findElements('c')) {
      final String? ref = cell.getAttribute('r');
      final int column = ref == null ? nextColumn : _columnIndex(ref);
      nextColumn = column + 1;
      cells[column] = _cellText(cell, sharedStrings);
    }
    if (cells.isEmpty) continue;

    final int width = cells.keys.reduce((int a, int b) => a > b ? a : b) + 1;
    final List<String> values = List<String>.filled(width, '');
    for (final MapEntry<int, String> entry in cells.entries) {
      values[entry.key] = entry.value;
    }
    while (rows.length < rowIndex) {
      rows.add(<String>[]);
    }
    if (rows.length == rowIndex) {
      rows.add(values);
    } else {
      rows[rowIndex] = values;
    }
  }
  return rows;
}

int _columnIndex(String ref) {
  int index = 0;
  for (int i = 0; i < ref.length; i++) {
    final int code = ref.codeUnitAt(i);
    if (code < 65 || code > 90) break;
    index = index * 26 + (code - 64);
  }
  return index - 1 < 0 ? 0 : index - 1;
}

String _cellText(XmlElement cell, List<String> sharedStrings) {
  final String? type = cell.getAttribute('t');
  if (type == 'inlineStr') {
    final XmlElement? inline = cell.findElements('is').firstOrNull;
    if (inline == null) return '';
    final StringBuffer buffer = StringBuffer();
    for (final XmlElement text in inline.findAllElements('t')) {
      buffer.write(text.innerText);
    }
    return buffer.toString();
  }

  final XmlElement? value = cell.findElements('v').firstOrNull;
  final String raw = value?.innerText ?? '';
  switch (type) {
    case 's':
      final int? index = int.tryParse(raw.trim());
      if (index == null || index < 0 || index >= sharedStrings.length) {
        return '';
      }
      return sharedStrings[index];
    case 'b':
      return raw.trim() == '1' ? '1' : '0';
    case 'e':
      return '';
    default:
      return _numberText(raw);
  }
}

/// الأرقام بتيجي نص زي ما Excel خزّنها. الأعداد الكبيرة أحيانًا بتتخزن بصيغة
/// علمية، ودي لازم تتحول لرقم عادي وإلا الباركود بيتسجل غلط.
String _numberText(String raw) {
  final String trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (!trimmed.contains('e') && !trimmed.contains('E')) return trimmed;
  final double? value = double.tryParse(trimmed);
  if (value == null) return trimmed;
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  return value.toString();
}
