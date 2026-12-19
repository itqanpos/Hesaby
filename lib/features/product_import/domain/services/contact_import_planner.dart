// lib/features/product_import/domain/services/contact_import_planner.dart

import '../../../../core/money/pasted_number.dart';
import '../entities/contact_import.dart';
import '../entities/import_mapping.dart';
import '../entities/import_plan.dart';
import '../entities/parsed_table.dart';
import 'import_cell_reader.dart';

/// تخمين ربط أعمدة ملف العملاء/الموردين.
///
/// زي ملف الأصناف: التخمين مش قرار، والشاشة بتعرضه والمستخدم بيغيّره.
ContactImportMapping guessContactMapping(List<String> headers) {
  const Map<ContactImportField, List<String>> synonyms =
      <ContactImportField, List<String>>{
    ContactImportField.name: <String>[
      'اسم العميل',
      'اسم المورد',
      'اسم',
      'الاسم',
      'العميل',
      'المورد',
      'customer',
      'customer name',
      'supplier',
      'supplier name',
      'name',
    ],
    ContactImportField.phone: <String>[
      'رقم الهاتف',
      'رقم الموبايل',
      'الهاتف',
      'الموبايل',
      'التليفون',
      'المحمول',
      'تليفون',
      'موبايل',
      'phone',
      'mobile',
      'phone number',
      'telephone',
    ],
    ContactImportField.openingBalance: <String>[
      'الرصيد الافتتاحي',
      'رصيد افتتاحي',
      'الرصيد السابق',
      'المديونية',
      'مديونية',
      'الرصيد',
      'رصيد',
      'opening balance',
      'balance',
      'debt',
    ],
  };

  // الأرصدة الأول، عشان «الرصيد الافتتاحي» ما ياخدش عمود الاسم لو الأسماء
  // فيها كلمة «رصيد».
  const List<ContactImportField> order = <ContactImportField>[
    ContactImportField.openingBalance,
    ContactImportField.phone,
    ContactImportField.name,
  ];

  final List<String> keys =
      headers.map(normalizeArabicKey).toList(growable: false);
  final Set<int> used = <int>{};
  final Map<ContactImportField, int?> result = <ContactImportField, int?>{};

  for (final ContactImportField field in order) {
    final List<String> list = synonyms[field] ?? const <String>[];
    int bestColumn = -1;
    int bestScore = 0;
    for (int i = 0; i < keys.length; i++) {
      if (used.contains(i)) continue;
      final String key = keys[i];
      if (key.isEmpty) continue;
      int score = 0;
      for (final String synonym in list) {
        if (key == synonym) {
          score = 100;
          break;
        }
        if (key.contains(synonym) || synonym.contains(key)) {
          score = score < 50 ? 50 : score;
        }
      }
      if (score > bestScore) {
        bestScore = score;
        bestColumn = i;
      }
    }
    if (bestColumn >= 0) {
      result[field] = bestColumn;
      used.add(bestColumn);
    } else {
      result[field] = null;
    }
  }

  return ContactImportMapping(result);
}

/// أرقام بس، بأرقام لاتينية — التليفون بيتقارن بالأرقام مش بالشكل.
String normalizePhoneDigits(String raw) {
  final String latin = toLatinDigits(raw);
  return latin.replaceAll(RegExp(r'[^0-9]'), '');
}

/// مفتاح مطابقة التليفون: الرقم نفسه من غير كود الدولة ولا الصفر.
///
/// ٠١٠٠١٢٣٤٥٦٧ و+٢٠١٠٠١٢٣٤٥٦٧ و002٠١٠٠١٢٣٤٥٦٧ كلهم 1001234567.
/// الأرقام القصيرة (أرضي بدون كود) بتفضل زي ما هي.
String phoneMatchKey(String raw) {
  String digits = normalizePhoneDigits(raw);
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith('20') && digits.length > 10) {
    digits = digits.substring(2);
  }
  if (digits.startsWith('0') && digits.length > 1) {
    digits = digits.substring(1);
  }
  return digits;
}

/// بيبني خطة استيراد العملاء/الموردين قبل أي كتابة.
class ContactImportPlanner {
  const ContactImportPlanner();

  ContactImportPlan buildPlan({
    required ParsedTable table,
    required ContactImportMapping mapping,
    required List<ExistingContact> existing,
    required bool updateExisting,
    ImportQuantityMode balanceMode = ImportQuantityMode.ignore,
    bool balanceSupported = true,
  }) {
    final Map<String, ExistingContact> byPhone = <String, ExistingContact>{};
    final Map<String, ExistingContact> byName = <String, ExistingContact>{};
    for (final ExistingContact contact in existing) {
      final String? phone = contact.phone;
      if (phone != null && phone.trim().isNotEmpty) {
        byPhone.putIfAbsent(phoneMatchKey(phone), () => contact);
      }
      byName.putIfAbsent(normalizeArabicKey(contact.name), () => contact);
    }

    final Map<String, int> seenPhones = <String, int>{};
    final Map<String, int> seenNames = <String, int>{};
    final List<ContactImportRow> rows = <ContactImportRow>[];

    for (int index = 0; index < table.rows.length; index++) {
      final List<String> raw = table.rows[index];
      final int rowNumber = ParsedTable.sheetRowNumber(index);

      final String nameRaw = table.cell(raw, mapping.columnFor(ContactImportField.name));
      final String phoneRaw =
          table.cell(raw, mapping.columnFor(ContactImportField.phone));
      final String balanceRaw =
          table.cell(raw, mapping.columnFor(ContactImportField.openingBalance));

      final String name = nameRaw.replaceAll(RegExp(r'\s+'), ' ').trim();
      final String phone = phoneRaw.replaceAll(RegExp(r'\s+'), ' ').trim();

      if (name.isEmpty && phone.isEmpty && balanceRaw.trim().isEmpty) {
        rows.add(ContactImportRow(
          rowNumber: rowNumber,
          status: ImportRowStatus.empty,
          name: '',
          phone: '',
          openingBalance: 0,
          problems: const <String>[],
          notes: const <String>[],
        ));
        continue;
      }

      final List<String> problems = <String>[];
      final List<String> notes = <String>[];

      // التكرار جوه نفس الملف تحذير مش خطأ (نفس قاعدة الأصناف في #442):
      // الصف بيتستبعد بملاحظة بتقول هو مكرر لسطر كام، ومش بيتحسب في «أخطاء».
      int? duplicateOfRow;
      final String nameKey = normalizeArabicKey(name);
      if (name.isEmpty) {
        problems.add('الاسم فاضي');
      } else if (seenNames.containsKey(nameKey)) {
        duplicateOfRow = seenNames[nameKey];
      } else {
        seenNames[nameKey] = rowNumber;
      }

      String? phoneKey;
      int? duplicatePhoneRow;
      if (phone.isNotEmpty) {
        phoneKey = phoneMatchKey(phone);
        if (phoneKey.length < 6) {
          problems.add('رقم التليفون ناقص');
        } else if (seenPhones.containsKey(phoneKey)) {
          duplicatePhoneRow = seenPhones[phoneKey];
        } else {
          seenPhones[phoneKey] = rowNumber;
        }
      }

      final CellAmount balance = readCellAmount(
        balanceRaw,
        label: 'الرصيد',
        allowNegative: true,
      );
      if (balance.problem != null) {
        problems.add(balance.problem!);
      }
      final double openingBalance = balance.value ?? 0;

      // المطابقة: التليفون الأول، وبعده الاسم.
      final ExistingContact? match = (phoneKey != null && phoneKey.length >= 6
              ? byPhone[phoneKey]
              : null) ??
          (nameKey.isEmpty ? null : byName[nameKey]);

      ImportRowStatus status;
      if (problems.isNotEmpty) {
        status = ImportRowStatus.error;
      } else if (duplicateOfRow != null || duplicatePhoneRow != null) {
        status = ImportRowStatus.duplicate;
      } else if (match != null) {
        status = updateExisting
            ? ImportRowStatus.update
            : ImportRowStatus.duplicate;
      } else {
        status = ImportRowStatus.add;
      }

      if (status == ImportRowStatus.duplicate) {
        if (duplicateOfRow != null) {
          notes.add('الصف ده مكرر لسطر $duplicateOfRow في نفس الملف — '
              'مش هيتضاف تاني');
        } else if (duplicatePhoneRow != null) {
          notes.add('التليفون ده مكرر لسطر $duplicatePhoneRow في نفس الملف — '
              'الصف مش هيتضاف');
        }
      }

      final double currentBalance = match?.balance ?? 0;
      double balanceToWrite = 0;
      if (status == ImportRowStatus.add) {
        if (!balanceSupported && openingBalance != 0) {
          notes.add('التطبيق مبيحتفظش برصيد افتتاحي للموردين — الرصيد مش هيتسجل');
        } else {
          balanceToWrite = openingBalance;
        }
      } else if (status == ImportRowStatus.update && openingBalance != 0) {
        if (!balanceSupported) {
          notes.add('التطبيق مبيحتفظش برصيد افتتاحي للموردين — الرصيد مش هيتسجل');
        } else {
          switch (balanceMode) {
            case ImportQuantityMode.addToStock:
              balanceToWrite = openingBalance;
              notes.add('موجود — الرصيد هيتضاف: ${_signed(openingBalance)}');
            case ImportQuantityMode.setActual:
              balanceToWrite = openingBalance - currentBalance;
              notes.add('موجود — رصيده ${_number(currentBalance)}، '
                  'والملف بيقول ${_number(openingBalance)}، '
                  'الفرق ${_signed(balanceToWrite)}');
            case ImportQuantityMode.ignore:
              notes.add('موجود — الرصيد مش هيتسجل (اخترت تجاهل)');
          }
        }
      } else if (status == ImportRowStatus.duplicate && openingBalance != 0) {
        notes.add('موجود — مش هيتحدث، ورصيده مش هيتسجل. '
            'شغّل «تحديث الموجود» لو عايز تسجله');
      }

      rows.add(ContactImportRow(
        rowNumber: rowNumber,
        status: status,
        name: name,
        phone: phone,
        openingBalance: openingBalance,
        problems: problems,
        notes: notes,
        existingId: match?.id,
        existingBalance: currentBalance,
        balanceToWrite: balanceToWrite,
        fileDuplicate: duplicateOfRow != null || duplicatePhoneRow != null,
      ));
    }

    return ContactImportPlan(rows: rows, totalRows: table.rows.length);
  }
}

String _number(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(2);
}

String _signed(double value) => value > 0 ? '+${_number(value)}' : _number(value);
