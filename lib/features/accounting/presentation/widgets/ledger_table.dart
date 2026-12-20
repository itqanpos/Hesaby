// lib/features/accounting/presentation/widgets/ledger_table.dart

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/report_table_view.dart';
import '../../domain/entities/ledger.dart';
import '../../../../shared/theme/report_palette.dart';

/// جدول دفتر الأستاذ: حركة الحساب بالرصيد الجاري بعد كل سطر.
///
/// عام عن قصد: الهارنس بيرندره بالبيانات مباشرة من غير providers، والاختبار
/// بيقدر يشوف نفس الجدول اللي المستخدم بيشوفه.
class LedgerTable extends StatelessWidget {
  const LedgerTable({super.key, required this.ledger});

  final Ledger ledger;

  /// الحركة في خانة واحدة على الموبايل: المبلغ وطرفه.
  static String _movement(LedgerRow row) {
    if (!row.debit.isZero) return '${_money(row.debit)} مدين';
    if (!row.credit.isZero) return '${_money(row.credit)} دائن';
    return '';
  }

  static String _money(Money value) =>
      value.isZero ? '' : AppFormatters.money(value.toDouble());

  @override
  Widget build(BuildContext context) {
    // على الموبايل ٦ أعمدة مش بتدخل: رقم المستند بيتحط جوّه البيان، والجدول
    // بيفضل مقروء من غير تمرير أفقي. على الواسع كل عمود في حاله.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 520;
        if (compact) {
          // على الموبايل الجدول مش بيدخل، والرصيد هو اللي الدفتر موجود عشانه:
          // فالسطر بيتحوّل لكارت — التاريخ والبيان فوق، والحركة والرصيد تحت.
          // مفيش سحب أفقي خالص.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < ledger.rows.length; i++) ...<Widget>[
                if (i > 0)
                  const Divider(
                    height: 0.5,
                    thickness: 0.5,
                    color: ReportPalette.divider,
                  ),
                _CompactRow(
                  row: ledger.rows[i],
                  money: _money,
                  movement: _movement,
                ),
              ],
            ],
          );
        }
        return ReportTableView(
          headers: const <String>[
            'التاريخ',
            'مستند',
            'البيان',
            'مدين',
            'دائن',
            'الرصيد',
          ],
          flex: const <double>[1.2, 0.8, 3, 1.1, 1.1, 1.2],
          rows: <List<String>>[
            for (final LedgerRow row in ledger.rows)
              <String>[
                AppFormatters.date(row.date),
                '#${row.entryNo}',
                row.memo ?? ledgerSourceLabel(row.sourceType),
                _money(row.debit),
                _money(row.credit),
                _money(row.running),
              ],
          ],
        );
      },
    );
  }
}

/// اسم مقروء لنوع المستند اللي تولّد منه القيد.
String ledgerSourceLabel(String sourceType) {
  switch (sourceType) {
    case 'sale':
      return 'فاتورة بيع';
    case 'sale_return':
      return 'مرتجع بيع';
    case 'purchase':
      return 'فاتورة شراء';
    case 'purchase_return':
      return 'مرتجع شراء';
    case 'customer_payment':
      return 'تحصيل من عميل';
    case 'supplier_payment':
      return 'دفعة مورد';
    case 'expense':
      return 'مصروف';
    case 'payroll':
      return 'راتب';
    case 'opening':
      return 'رصيد افتتاحي';
    case 'stock_adjustment':
      return 'تسوية مخزون';
    case 'manual':
      return 'قيد يدوي';
    case 'cash_manual':
      return 'حركة خزنة يدوية';
    case 'custody_transfer':
      return 'عهدة موظف';
    case 'shift_opening':
      return 'رصيد افتتاحي للوردية';
    case 'shift_close':
      return 'إغلاق وردية';
    default:
      return sourceType;
  }
}

/// سطر حركة على الموبايل: التفاصيل فوق، والحركة والرصيد تحت — الرصيد
/// بيبان كامل من غير أي سحب.
class _CompactRow extends StatelessWidget {
  const _CompactRow({
    required this.row,
    required this.money,
    required this.movement,
  });

  final LedgerRow row;
  final String Function(Money) money;
  final String Function(LedgerRow) movement;

  @override
  Widget build(BuildContext context) {
    final String move = movement(row);
    final bool isDebit = move.endsWith('مدين');
    final bool negative = row.running.units < 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  row.memo ?? ledgerSourceLabel(row.sourceType),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: ReportPalette.valueSize,
                    fontWeight: FontWeight.w700,
                    color: ReportPalette.ink,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Text(
                move,
                textDirection: ui.TextDirection.ltr,
                style: TextStyle(
                  fontSize: ReportPalette.valueSize,
                  fontWeight: FontWeight.w800,
                  color: isDebit ? ReportPalette.ink : ReportPalette.gray,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s3),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'الرصيد ${money(row.running)}',
                  textDirection: ui.TextDirection.ltr,
                  textAlign: TextAlign.start,
                  style: TextStyle(
                    fontSize: ReportPalette.valueSize,
                    fontWeight: FontWeight.w800,
                    color: negative ? ReportPalette.red : ReportPalette.teal,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Text(
                '#${row.entryNo} · ${AppFormatters.date(row.date)}',
                style: const TextStyle(
                  fontSize: ReportPalette.codeSize,
                  color: ReportPalette.gray,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

}
