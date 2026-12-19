// lib/features/product_import/domain/entities/contact_import.dart

import 'package:equatable/equatable.dart';

import 'import_plan.dart';

/// نوع الملف: عملاء ولا موردين.
enum ContactImportKind { customer, supplier }

/// أعمدة ملف العملاء/الموردين.
enum ContactImportField {
  /// اسم العميل أو المورد — الوحيد المطلوب.
  name,

  /// رقم التليفون — بيتطابق عليه الأول.
  phone,

  /// الرصيد الافتتاحي (موجب = عليه لنا للعميل).
  openingBalance,
}

extension ContactImportFieldInfo on ContactImportField {
  bool get isRequired => this == ContactImportField.name;
}

/// ربط أعمدة الملف بحقول العملاء/الموردين.
class ContactImportMapping extends Equatable {
  const ContactImportMapping(this.columns);

  const ContactImportMapping.empty() : columns = const <ContactImportField, int?>{};

  final Map<ContactImportField, int?> columns;

  int? columnFor(ContactImportField field) => columns[field];

  ContactImportMapping withColumn(ContactImportField field, int? column) =>
      ContactImportMapping(<ContactImportField, int?>{
        ...columns,
        field: column,
      });

  List<ContactImportField> get missingRequired => ContactImportField.values
      .where((ContactImportField f) => f.isRequired && columns[f] == null)
      .toList(growable: false);

  bool get isComplete => missingRequired.isEmpty;

  @override
  List<Object?> get props => <Object?>[columns];
}

/// صف واحد من ملف العملاء/الموردين بعد التفسير.
class ContactImportRow extends Equatable {
  const ContactImportRow({
    required this.rowNumber,
    required this.status,
    required this.name,
    required this.phone,
    required this.openingBalance,
    required this.problems,
    required this.notes,
    this.existingId,
    this.existingBalance = 0,
    this.balanceToWrite = 0,
    this.fileDuplicate = false,
  });

  final int rowNumber;
  final ImportRowStatus status;
  final String name;
  final String phone;
  final double openingBalance;
  final List<String> problems;
  final List<String> notes;
  final String? existingId;
  final double existingBalance;
  final double balanceToWrite;

  /// الصف مكرر جوه نفس الملف (مش موجود في النظام) — بيتعرض بلون وحالة
  /// مختلفين عشان ما يتلبسش بـ«موجود عندك».
  final bool fileDuplicate;

  bool get isWritable =>
      status == ImportRowStatus.add || status == ImportRowStatus.update;

  @override
  List<Object?> get props => <Object?>[
        rowNumber,
        status,
        name,
        phone,
        openingBalance,
        problems,
        notes,
        existingId,
        existingBalance,
        balanceToWrite,
        fileDuplicate,
      ];
}

/// خطة استيراد العملاء/الموردين.
class ContactImportPlan extends Equatable {
  const ContactImportPlan({required this.rows, required this.totalRows});

  final List<ContactImportRow> rows;
  final int totalRows;

  int _count(ImportRowStatus status) =>
      rows.where((ContactImportRow r) => r.status == status).length;

  int get addCount => _count(ImportRowStatus.add);
  int get updateCount => _count(ImportRowStatus.update);
  int get duplicateCount => _count(ImportRowStatus.duplicate);
  int get errorCount => _count(ImportRowStatus.error);
  int get emptyCount => _count(ImportRowStatus.empty);

  int get writeCount => addCount + updateCount;

  bool get canImport => writeCount > 0;

  /// الصفوف اللي ليها رصيد في الملف.
  int get withBalanceCount =>
      rows.where((ContactImportRow r) => r.openingBalance != 0).length;

  /// الأصناف الموجودة في الملف ومعاها رصيد.
  List<ContactImportRow> get existingWithBalance => rows
      .where((ContactImportRow r) =>
          (r.status == ImportRowStatus.update ||
              r.status == ImportRowStatus.duplicate) &&
          r.openingBalance != 0)
      .toList(growable: false);

  int get existingWithBalanceCount => existingWithBalance.length;

  double get existingTargetTotal => existingWithBalance.fold<double>(
      0, (double sum, ContactImportRow r) => sum + r.openingBalance);

  double get existingCurrentTotal => existingWithBalance.fold<double>(
      0, (double sum, ContactImportRow r) => sum + r.existingBalance);

  double get existingDeltaTotal => existingTargetTotal - existingCurrentTotal;

  /// مجموع أرصدة الصفوف الجديدة اللي هتتكتب.
  double get newBalanceTotal => rows
      .where((ContactImportRow r) => r.status == ImportRowStatus.add)
      .fold<double>(0, (double sum, ContactImportRow r) => sum + r.balanceToWrite);

  List<ContactImportRow> get errorRows => rows
      .where((ContactImportRow r) => r.status == ImportRowStatus.error)
      .toList(growable: false);

  List<ContactImportRow> get noteRows =>
      rows.where((ContactImportRow r) => r.notes.isNotEmpty).toList(growable: false);

  @override
  List<Object?> get props => <Object?>[rows, totalRows];
}

/// عميل/مورد موجود في الشركة، زي ما رجع من المطابقة.
class ExistingContact extends Equatable {
  const ExistingContact({
    required this.id,
    required this.name,
    required this.phone,
    this.balance = 0,
  });

  final String id;
  final String name;
  final String? phone;
  final double balance;

  @override
  List<Object?> get props => <Object?>[id, name, phone, balance];
}

/// نتيجة تنفيذ استيراد العملاء/الموردين.
class ContactImportResult extends Equatable {
  const ContactImportResult({
    required this.added,
    required this.updated,
    required this.balances,
    this.balancesSkipped = 0,
    required this.failures,
  });

  final int added;
  final int updated;
  final int balances;

  /// أرصدة كانت في الملف بس ماتسجلتش لأن العضو مش معاه `customers.manage`.
  final int balancesSkipped;

  final List<ImportFailure> failures;

  int get failed => failures.length;

  @override
  List<Object?> get props =>
      <Object?>[added, updated, balances, balancesSkipped, failures];
}
