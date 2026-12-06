// lib/features/admin/presentation/utils/csv_saver.dart

// Saves a CSV report for the user.
//
// On the web it downloads a real file, so the report opens in Excel with the
// Arabic columns intact. Everywhere else it falls back to the clipboard.
export 'csv_saver_stub.dart'
    if (dart.library.html) 'csv_saver_web.dart';
