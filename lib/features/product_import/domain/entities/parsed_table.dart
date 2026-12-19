// lib/features/product_import/domain/entities/parsed_table.dart

import 'package:equatable/equatable.dart';

/// ملف العميل بعد ما اتقرا: صف العناوين، وبعده الصفوف زي ما هي نصوص.
///
/// مفيش أي تفسير هنا: الخلية «١٢٥٠٫٥٠» بتفضل نص، والتحويل بيحصل في
/// [ProductImportPlanner] عشان الأخطاء تتجمع كلها مرة واحدة قبل أي كتابة.
class ParsedTable extends Equatable {
  const ParsedTable({
    required this.fileName,
    required this.headers,
    required this.rows,
  });

  final String fileName;

  /// عناوين الأعمدة زي ما هي في الملف (بعد trim).
  final List<String> headers;

  /// صفوف البيانات بدون صف العناوين.
  final List<List<String>> rows;

  int get rowCount => rows.length;

  /// رقم الصف في الملف زي ما المستخدم شايفه في Excel: العناوين سطر 1.
  static int sheetRowNumber(int dataRowIndex) => dataRowIndex + 2;

  /// نص خلية، أو سلسلة فاضية لو العمود مش مربوط أو الصف أقصر من العمود.
  String cell(List<String> row, int? column) {
    if (column == null || column < 0 || column >= row.length) return '';
    return row[column].trim();
  }

  @override
  List<Object?> get props => <Object?>[fileName, headers, rows];
}
