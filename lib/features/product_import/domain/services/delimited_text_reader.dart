// lib/features/product_import/domain/services/delimited_text_reader.dart

/// نص جدولي (CSV/TSV) اتقسّم خلايا.
class DelimitedText {
  const DelimitedText({required this.rows, required this.delimiter});

  final List<List<String>> rows;
  final String delimiter;
}

/// بيقرا CSV زي ما Excel بيكتبه: علامات تنصيص، فاصلة جوّه النص، سطور جوّه
/// الخلية، BOM في الأول، وCRLF.
///
/// الفاصل نفسه مش مفروض: ملفات الويندوز العربي بتطلع «;» ساعات، والـTSV
/// بيطلع tab. بنعدّ الفواصل برّه التنصيص في أول كام سطر وبناخد الأكتر.
DelimitedText readDelimitedText(String text, {String? delimiter}) {
  String source = text;
  if (source.startsWith('\uFEFF')) {
    source = source.substring(1);
  }
  final String sep = delimiter ?? _detectDelimiter(source);

  final List<List<String>> rows = <List<String>>[];
  List<String> row = <String>[];
  final StringBuffer cell = StringBuffer();
  bool inQuotes = false;

  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    // سطر فاضي تمامًا (كل الخلايا فاضية) بيتشال: ملفات Excel بتسيب
    // سطور فاضية كتير في الآخر، وهي مش أخطاء في الملف.
    if (row.any((String value) => value.trim().isNotEmpty)) {
      rows.add(row);
    }
    row = <String>[];
  }

  for (int i = 0; i < source.length; i++) {
    final String char = source[i];
    if (inQuotes) {
      if (char == '"') {
        if (i + 1 < source.length && source[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        cell.write(char);
      }
      continue;
    }
    if (char == '"' && cell.isEmpty) {
      inQuotes = true;
    } else if (char == sep) {
      endCell();
    } else if (char == '\n') {
      endRow();
    } else if (char == '\r') {
      // نتجاهله: \r\n بيتعامل معاه \n.
    } else {
      cell.write(char);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    endRow();
  }

  return DelimitedText(rows: rows, delimiter: sep);
}

String _detectDelimiter(String text) {
  const List<String> candidates = <String>[',', ';', '\t'];
  int best = 0;
  String bestDelimiter = ',';
  final List<String> lines = text.split('\n').take(5).toList(growable: false);
  for (final String candidate in candidates) {
    int total = 0;
    for (final String line in lines) {
      total += _countOutsideQuotes(line, candidate);
    }
    if (total > best) {
      best = total;
      bestDelimiter = candidate;
    }
  }
  return bestDelimiter;
}

int _countOutsideQuotes(String line, String delimiter) {
  bool inQuotes = false;
  int count = 0;
  for (int i = 0; i < line.length; i++) {
    final String char = line[i];
    if (char == '"') {
      inQuotes = !inQuotes;
    } else if (!inQuotes && char == delimiter) {
      count++;
    }
  }
  return count;
}
