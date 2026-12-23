// test/contact_import_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/product_import/data/contact_import_executor.dart';
import 'package:hesabi/features/product_import/data/services/table_file_reader.dart';
import 'package:hesabi/features/product_import/domain/entities/contact_import.dart';
import 'package:hesabi/features/product_import/domain/entities/import_plan.dart';
import 'package:hesabi/features/product_import/domain/entities/parsed_table.dart';
import 'package:hesabi/features/product_import/domain/services/contact_import_planner.dart';
import 'package:hesabi/features/product_import/domain/services/contact_match_source.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier.dart';
import 'package:hesabi/features/suppliers/domain/repositories/supplier_repository.dart';

ParsedTable _table(String csv) =>
    const TableFileReader().fromDelimitedText(csv, fileName: 'عملاء.csv');

void main() {
  group('ربط أعمدة العملاء', () {
    test('عناوين عربية', () {
      final ContactImportMapping mapping = guessContactMapping(<String>[
        'اسم العميل',
        'الموبايل',
        'الرصيد الافتتاحي',
      ]);
      expect(mapping.columnFor(ContactImportField.name), 0);
      expect(mapping.columnFor(ContactImportField.phone), 1);
      expect(mapping.columnFor(ContactImportField.openingBalance), 2);
      expect(mapping.isComplete, isTrue);
    });

    test('عناوين إنجليزية وأعمدة زيادة', () {
      final ContactImportMapping mapping = guessContactMapping(<String>[
        'Code',
        'Customer Name',
        'Phone',
        'Balance',
      ]);
      expect(mapping.columnFor(ContactImportField.name), 1);
      expect(mapping.columnFor(ContactImportField.phone), 2);
      expect(mapping.columnFor(ContactImportField.openingBalance), 3);
    });

    test('من غير عمود اسم الربط ناقص', () {
      final ContactImportMapping mapping =
          guessContactMapping(<String>['الهاتف', 'الرصيد']);
      expect(mapping.isComplete, isFalse);
    });
  });

  group('مفتاح التليفون', () {
    test('نفس الرقم بأشكال مختلفة', () {
      expect(phoneMatchKey('01001234567'), '1001234567');
      expect(phoneMatchKey('+201001234567'), phoneMatchKey('01001234567'));
      expect(phoneMatchKey('00201001234567'), phoneMatchKey('01001234567'));
      expect(phoneMatchKey('0100 123 4567'), phoneMatchKey('01001234567'));
      expect(phoneMatchKey('٠١٠٠١٢٣٤٥٦٧'), phoneMatchKey('01001234567'));
      // رقمين مختلفين مش بيتطابقوا لمجرد إن آخر ٩ أرقام زي بعض
      expect(phoneMatchKey('01555667788'),
          isNot(phoneMatchKey('01155667788')));
    });
  });

  group('خطة استيراد العملاء', () {
    const ContactImportPlanner planner = ContactImportPlanner();

    ParsedTable table() => _table(
          'اسم العميل,الموبايل,الرصيد الافتتاحي\n'
          'أحمد علي,01001234567,150\n'
          'منى حسن,01112223344,0\n'
          'سامي فؤاد,,75.50\n'
          'أحمد علي,01009998877,10\n'
          ',01007778888,20\n',
        );

    ContactImportMapping mapping() => guessContactMapping(
          <String>['اسم العميل', 'الموبايل', 'الرصيد الافتتاحي'],
        );

    test('جديد وموجود بالأرقام: التليفون الأول وبعده الاسم', () {
      final ContactImportPlan plan = planner.buildPlan(
        table: table(),
        mapping: mapping(),
        existing: <ExistingContact>[
          const ExistingContact(
            id: 'c1',
            name: 'أحمد علي',
            phone: '01001234567',
            balance: 50,
          ),
          const ExistingContact(
            id: 'c2',
            name: 'سامي فؤاد',
            phone: '01005556666',
            balance: 0,
          ),
        ],
        updateExisting: true,
        balanceMode: ImportQuantityMode.setActual,
      );

      // الصف 1 موجود بالتليفون، الصف 2 جديد، الصف 3 موجود بالاسم (تليفونه مختلف)،
      // الصف 4 اسم مكرر في الملف، الصف 5 اسمه فاضي.
      expect(plan.rows[0].status, ImportRowStatus.update);
      expect(plan.rows[0].existingId, 'c1');
      expect(plan.rows[0].balanceToWrite, 100); // 150 − 50
      expect(plan.rows[1].status, ImportRowStatus.add);
      expect(plan.rows[1].balanceToWrite, 0);
      expect(plan.rows[2].status, ImportRowStatus.update);
      expect(plan.rows[2].existingId, 'c2');
      expect(plan.rows[2].balanceToWrite, 75.5);
      // المكرر جوه الملف تحذير (صف مستبعد) مش خطأ.
      expect(plan.rows[3].status, ImportRowStatus.duplicate);
      expect(plan.rows[3].problems, isEmpty);
      expect(plan.rows[3].notes.join(' '), contains('مكرر لسطر'));
      expect(plan.rows[4].status, ImportRowStatus.error);
      expect(plan.addCount, 1);
      expect(plan.updateCount, 2);
      expect(plan.duplicateCount, 1);
      expect(plan.errorCount, 1);
    });

    test('المكرر في الملف بيتعلّم كـfileDuplicate مش موجود عندك', () {
      final ContactImportPlan plan = planner.buildPlan(
        table: _table('اسم العميل,الموبايل,الرصيد الافتتاحي\n'
            'أحمد علي,01001234567,0\n'
            'أحمد علي,01009999999,0\n'),
        mapping: guessContactMapping(
          <String>['اسم العميل', 'الموبايل', 'الرصيد الافتتاحي'],
        ),
        existing: const <ExistingContact>[],
        updateExisting: true,
      );

      expect(plan.rows[0].status, ImportRowStatus.add);
      expect(plan.rows[0].fileDuplicate, isFalse);
      expect(plan.rows[1].status, ImportRowStatus.duplicate);
      expect(plan.rows[1].fileDuplicate, isTrue);
      expect(plan.rows[1].notes.join(' '), contains('مكرر لسطر'));
    });

    test('من غير تحديث: الموجود هيتخطى ورصيده مش هيتسجل', () {
      final ContactImportPlan plan = planner.buildPlan(
        table: table(),
        mapping: mapping(),
        existing: <ExistingContact>[
          const ExistingContact(
            id: 'c1',
            name: 'أحمد علي',
            phone: '01001234567',
            balance: 50,
          ),
        ],
        updateExisting: false,
      );
      expect(plan.rows[0].status, ImportRowStatus.duplicate);
      expect(plan.rows[0].balanceToWrite, 0);
      expect(plan.rows[0].notes.join(' '), contains('مش هيتسجل'));
    });

    test('المورد: الرصيد مش هيتسجل والملاحظة بتقول كده', () {
      final ContactImportPlan plan = planner.buildPlan(
        table: table(),
        mapping: mapping(),
        existing: const <ExistingContact>[],
        updateExisting: true,
        balanceMode: ImportQuantityMode.setActual,
        balanceSupported: false,
      );
      final ContactImportRow row = plan.rows[0];
      expect(row.status, ImportRowStatus.add);
      expect(row.balanceToWrite, 0);
      expect(row.notes.join(' '), contains('مبيحتفظش'));
    });

    test('رصيد سالب مقبول (رصيد ليه عندنا)', () {
      final ContactImportPlan plan = planner.buildPlan(
        table: _table('اسم العميل,الموبايل,الرصيد الافتتاحي\n'
            'شركة النور,01000000000,-250\n'),
        mapping: mapping(),
        existing: const <ExistingContact>[],
        updateExisting: true,
      );
      expect(plan.rows.first.status, ImportRowStatus.add);
      expect(plan.rows.first.openingBalance, -250);
      expect(plan.rows.first.balanceToWrite, -250);
    });
  });

  group('تنفيذ استيراد العملاء والموردين', () {
    test('من غير صلاحية أرصدة: السجل يتكتب والرصيد يتخطى بتحذير', () async {
      final _FakeCustomers customers = _FakeCustomers();
      final _FakeBalances balances = _FakeBalances();
      final SupabaseContactImportExecutor executor =
          SupabaseContactImportExecutor(
        customers: customers,
        suppliers: _FakeSuppliers(),
        balances: balances,
      );
      final ContactImportPlan plan = const ContactImportPlanner().buildPlan(
        table: _table('اسم العميل,الموبايل,الرصيد الافتتاحي\n'
            'أحمد علي,01001234567,150\n'),
        mapping: guessContactMapping(
          <String>['اسم العميل', 'الموبايل', 'الرصيد الافتتاحي'],
        ),
        existing: const <ExistingContact>[],
        updateExisting: true,
      );

      final ContactImportResult result = await executor.execute(
        companyId: 'co1',
        kind: ContactImportKind.customer,
        plan: plan,
        fileName: 'عملاء.csv',
        canWriteBalances: false,
      );

      expect(result.added, 1);
      expect(result.balances, 0);
      expect(result.balancesSkipped, 1);
      expect(result.failures, isEmpty);
      expect(customers.created, hasLength(1));
      expect(balances.written, isEmpty);
    });

    test('عميل جديد + رصيده كتسوية، ومورد جديد من غير رصيد', () async {
      final _FakeCustomers customers = _FakeCustomers();
      final _FakeSuppliers suppliers = _FakeSuppliers();
      final _FakeBalances balances = _FakeBalances();
      final SupabaseContactImportExecutor executor =
          SupabaseContactImportExecutor(
        customers: customers,
        suppliers: suppliers,
        balances: balances,
      );

      const ContactImportPlanner planner = ContactImportPlanner();
      final ContactImportMapping mapping = guessContactMapping(
        <String>['اسم العميل', 'الموبايل', 'الرصيد الافتتاحي'],
      );

      final ContactImportPlan customerPlan = planner.buildPlan(
        table: _table('اسم العميل,الموبايل,الرصيد الافتتاحي\n'
            'أحمد علي,01001234567,150\n'
            'منى حسن,,0\n'),
        mapping: mapping,
        existing: const <ExistingContact>[],
        updateExisting: true,
      );
      final ContactImportResult result = await executor.execute(
        companyId: 'co1',
        kind: ContactImportKind.customer,
        plan: customerPlan,
        fileName: 'عملاء.csv',
      );
      expect(result.added, 2);
      expect(result.balances, 1);
      expect(customers.created.length, 2);
      expect(customers.created.first.phone, '01001234567');
      expect(balances.written.single.amount, 150);
      expect(balances.written.single.reason, 'opening_balance');

      final ContactImportPlan supplierPlan = planner.buildPlan(
        table: _table('اسم المورد,الموبايل,الرصيد الافتتاحي\n'
            'شركة النور,01000000000,500\n'),
        mapping: guessContactMapping(
          <String>['اسم المورد', 'الموبايل', 'الرصيد الافتتاحي'],
        ),
        existing: const <ExistingContact>[],
        updateExisting: true,
        balanceSupported: false,
      );
      final ContactImportResult supplierResult = await executor.execute(
        companyId: 'co1',
        kind: ContactImportKind.supplier,
        plan: supplierPlan,
        fileName: 'موردين.csv',
      );
      expect(supplierResult.added, 1);
      expect(supplierResult.balances, 0);
      expect(suppliers.created.single.name, 'شركة النور');
      expect(balances.written.length, 1);
    });
  });
}

class _FakeCustomers implements CustomerRepository {
  final List<Customer> created = <Customer>[];

  @override
  Future<Customer> createCustomer({
    required String companyId,
    required String name,
    String? code,
    String? phone,
    String? email,
    String? address,
    String? notes,
    double? latitude,
    double? longitude,
    double? creditLimit,
  }) async {
    final Customer customer = Customer(
      id: 'c-${created.length + 1}',
      companyId: companyId,
      name: name,
      phone: phone,
      balance: 0,
      isActive: true,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    created.add(customer);
    return customer;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeSuppliers implements SupplierRepository {
  final List<Supplier> created = <Supplier>[];

  @override
  Future<Supplier> createSupplier({
    required String companyId,
    required String name,
    String? code,
    String? phone,
    String? email,
    String? address,
    String? notes,
  }) async {
    final Supplier supplier = Supplier(
      id: 's-${created.length + 1}',
      companyId: companyId,
      name: name,
      phone: phone,
      isActive: true,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    created.add(supplier);
    return supplier;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _WrittenBalance {
  _WrittenBalance({
    required this.customerId,
    required this.amount,
    required this.reason,
  });

  final String customerId;
  final double amount;
  final String reason;
}

class _FakeBalances implements ContactBalanceWriter {
  final List<_WrittenBalance> written = <_WrittenBalance>[];

  @override
  Future<void> addCustomerBalance({
    required String companyId,
    required String customerId,
    required double amount,
    required String reason,
    required String notes,
  }) async {
    written.add(_WrittenBalance(
      customerId: customerId,
      amount: amount,
      reason: reason,
    ));
  }
}
