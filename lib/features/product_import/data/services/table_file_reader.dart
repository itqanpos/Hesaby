// lib/features/product_import/data/services/table_file_reader.dart

import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';

import '../../domain/entities/import_plan.dart';
import '../../domain/entities/parsed_table.dart';
import '../../domain/services/delimited_text_reader.dart';

/// ملف اختاره المستخدم من جهازه.
class ImportFile {
  const ImportFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// اختيار ملف من الجهاز.
///
/// واجهة عشان الشاشة تتاختبر من غير ما تفتح منتقي ملفات حقيقي.
abstract interface class ImportFilePicker {
  /// بيرجع null لو المستخدم قفل المنتقي من غير ما يختار.
  Future<ImportFile?> pick();
}

class DeviceImportFilePicker implements ImportFilePicker {
  const DeviceImportFilePicker();

  @override
  Future<ImportFile?> pick() async {
    final FilePickerResult? result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: <String>['xlsx', 'xlsm', 'csv', 'txt', 'tsv'],
      // البايتس لازم تتحمّل هنا: على الويب مفيش مسار ملف أصلًا، وعلى
      // أندرويد صلاحية المسار بتخلص بعد ما المنتقي يقفل.
      withData: true,
    );
    final PlatformFile? file =
        (result == null || result.files.isEmpty) ? null : result.files.first;
    if (file == null) return null;
    final Uint8List? bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      throw const ImportException('مش قادر أقرا الملف ده.');
    }
    return ImportFile(name: file.name, bytes: bytes);
  }
}

/// بيقرا ملف أصناف إلى صفوف نصية، بغض النظر عن مصدره.
///
/// Excel (xlsx) بيتقرا بالبايتس، وCSV بيتقرا كنص. الاتنين بيطلعوا نفس
/// [ParsedTable] عشان باقي المسار مايفرقش بينهم.
class TableFileReader {
  const TableFileReader();

  static const List<String> supportedExtensions = <String>[
    'xlsx',
    'xlsm',
    'csv',
    'txt',
    'tsv',
  ];

  ParsedTable read(ImportFile file) {
    final String lower = file.name.toLowerCase();
    if (lower.endsWith('.xlsx') || lower.endsWith('.xlsm')) {
      return fromXlsxBytes(file.bytes, fileName: file.name);
    }
    if (lower.endsWith('.xls')) {
      throw const ImportException(
        'ملف xls القديم مش مقروء. افتحه في Excel واحفظه xlsx.',
      );
    }
    if (lower.endsWith('.csv') ||
        lower.endsWith('.txt') ||
        lower.endsWith('.tsv')) {
      return fromDelimitedText(decodeTableText(file.bytes), fileName: file.name);
    }
    throw const ImportException('الملف لازم يكون Excel (xlsx) أو CSV.');
  }

  ParsedTable fromXlsxBytes(Uint8List bytes, {required String fileName}) {
    late final Excel book;
    try {
      book = Excel.decodeBytes(bytes);
    } catch (_) {
      throw const ImportException('الملف مش مقروء كـ Excel.');
    }

    List<List<String>>? cells;
    for (final String name in book.tables.keys) {
      final Sheet? sheet = book.tables[name];
      if (sheet == null) continue;
      final List<List<String>> rows = sheet.rows
          .map((List<Data?> row) =>
              row.map((Data? cell) => _cellText(cell)).toList(growable: false))
          .where((List<String> row) =>
              row.any((String value) => value.trim().isNotEmpty))
          .toList(growable: false);
      if (rows.isNotEmpty) {
        cells = rows;
        break;
      }
    }

    if (cells == null) {
      throw const ImportException('الملف فاضي.');
    }
    return fromCells(cells, fileName: fileName);
  }

  ParsedTable fromDelimitedText(String text, {required String fileName}) {
    final DelimitedText parsed = readDelimitedText(text);
    final List<List<String>> rows = parsed.rows;
    if (rows.isEmpty) {
      throw const ImportException('الملف فاضي.');
    }
    return fromCells(rows, fileName: fileName);
  }

  /// أول صف عناوين، والباقي بيانات. العناوين الفاضية بتتسمى «عمود N» عشان
  /// تظهر في قائمة الربط بدل ما تختفي.
  ParsedTable fromCells(List<List<String>> cells, {required String fileName}) {
    if (cells.isEmpty) {
      throw const ImportException('الملف فاضي.');
    }
    final List<String> rawHeaders = cells.first;
    final List<String> headers = <String>[];
    for (int i = 0; i < rawHeaders.length; i++) {
      final String header = rawHeaders[i].trim();
      headers.add(header.isEmpty ? 'عمود ${i + 1}' : header);
    }
    final List<List<String>> rows = cells.skip(1).toList(growable: false);
    if (rows.isEmpty) {
      throw const ImportException('الملف فيه عناوين بس، مفيش أصناف.');
    }
    return ParsedTable(fileName: fileName, headers: headers, rows: rows);
  }

  String _cellText(Data? cell) {
    final CellValue? value = cell?.value;
    if (value == null) return '';
    if (value is TextCellValue) {
      return value.value.text ?? '';
    }
    if (value is IntCellValue) {
      return value.value.toString();
    }
    if (value is DoubleCellValue) {
      final double number = value.value;
      if (number == number.roundToDouble()) {
        return number.toStringAsFixed(0);
      }
      return number.toString();
    }
    if (value is BoolCellValue) {
      return value.value ? '1' : '0';
    }
    if (value is DateCellValue) {
      return '${value.year}-${_two(value.month)}-${_two(value.day)}';
    }
    if (value is FormulaCellValue) {
      // مفيش قيمة محسوبة في الملف: المعادلة نفسها مش رقم، وبنعرضها فاضية
      // عشان تبان في المعاينة كخطأ «سعر البيع فاضي» بدل ما تتخمّن.
      return '';
    }
    return value.toString();
  }

  String _two(int value) => value.toString().padLeft(2, '0');
}

/// نص الملف: UTF-8 أولًا.
///
/// مفيش سقوط صامت على ترميز تاني: لو الملف مش UTF-8 (Excel العربي بيحفظ
/// CSV بترميز الويندوز أحيانًا) بنقوله يحفظه UTF-8 أو يرفع xlsx، لأن تخمين
/// الترميز بيخرّب الأسماء العربية بصمت.
String decodeTableText(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    throw const ImportException(
      'الملف مش UTF-8. في Excel: حفظ باسم ← CSV UTF-8، أو ارفع ملف xlsx.',
    );
  }
}
