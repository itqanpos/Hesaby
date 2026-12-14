// lib/features/reports/domain/entities/report_document.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// What a printed document shows above its content.
enum ReportHeaderStyle {
  /// Logo, company, branch, report title and the period / issue-date box.
  full,

  /// The company name and the report title only: no branch, no period, no
  /// issue date, no department count. Used by the price quote, which the owner
  /// wants to be a list of products with prices and nothing else.
  companyAndTitle,
}

/// A printable representation of any report.
@immutable
class ReportDocument extends Equatable {
  const ReportDocument({
    required this.title,
    required this.companyName,
    required this.generatedAt,
    required this.sections,
    this.kindLabel = 'تقرير',
    this.periodLabel,
    this.branchName,
    this.headerStyle = ReportHeaderStyle.full,
  });

  final String title;

  /// تصنيف المستند اللي بيظهر فوق العنوان في الهيدر («تقرير»، «سند»...).
  final String kindLabel;

  /// Localized period label (e.g. "هذا الشهر"). `null` for state reports
  /// like stock valuation or receivables.
  final String? periodLabel;

  final String companyName;
  final String? branchName;
  final DateTime generatedAt;
  final List<ReportSection> sections;
  final ReportHeaderStyle headerStyle;

  ReportDocument copyWith({
    String? title,
    String? kindLabel,
    String? periodLabel,
    String? companyName,
    String? branchName,
    DateTime? generatedAt,
    List<ReportSection>? sections,
    ReportHeaderStyle? headerStyle,
  }) {
    return ReportDocument(
      title: title ?? this.title,
      kindLabel: kindLabel ?? this.kindLabel,
      periodLabel: periodLabel ?? this.periodLabel,
      companyName: companyName ?? this.companyName,
      branchName: branchName ?? this.branchName,
      generatedAt: generatedAt ?? this.generatedAt,
      sections: sections ?? this.sections,
      headerStyle: headerStyle ?? this.headerStyle,
    );
  }

  @override
  List<Object?> get props => <Object?>[
        title,
        periodLabel,
        companyName,
        branchName,
        generatedAt,
        sections,
        headerStyle,
      ];
}

/// A logical block inside a report. May contain KPIs (small grid),
/// simple label/value lines, and/or a table.
@immutable
class ReportSection extends Equatable {
  const ReportSection({
    this.title,
    this.kpis,
    this.lines,
    this.table,
  });

  final String? title;
  final List<ReportKpi>? kpis;
  final List<ReportLine>? lines;
  final ReportTable? table;

  @override
  List<Object?> get props => <Object?>[title, kpis, lines, table];
}

/// A single KPI cell (label + value). Rendered as a small card.
@immutable
class ReportKpi extends Equatable {
  const ReportKpi({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  List<Object?> get props => <Object?>[label, value, emphasized];
}

/// A single label/value row (totals, breakdowns).
@immutable
class ReportLine extends Equatable {
  const ReportLine({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  List<Object?> get props => <Object?>[label, value, emphasized];
}

/// A tabular block (top products, receivables, payables, etc.).
///
/// [flex] gives the relative width of each column. When omitted, all
/// columns are given equal width.
@immutable
class ReportTable extends Equatable {
  const ReportTable({
    required this.headers,
    required this.rows,
    this.flex,
    this.thermalLabelColumn,
    this.thermalValueColumn,
    this.thermalDetailColumn,
    this.leftAlignedColumns = const <int>[],
  });

  final List<String> headers;
  final List<List<String>> rows;

  /// Optional per-column flex factors. Must have the same length as
  /// [headers] when provided.
  final List<double>? flex;

  /// Which columns an 80mm receipt prints as its label and its value. Defaults
  /// to the first and last column.
  final int? thermalLabelColumn;
  final int? thermalValueColumn;

  /// A column the 80mm receipt prints in brackets after the label, such as the
  /// unit of a quoted product.
  final int? thermalDetailColumn;

  /// Column indices whose body cells are drawn flush to the left edge of the
  /// cell, in the A4 and the 80mm documents alike. The text keeps its own
  /// direction and shaping; only its alignment changes. Empty means the usual
  /// right-aligned first column and centred remaining columns.
  final List<int> leftAlignedColumns;

  int get columnCount => headers.length;

  @override
  List<Object?> get props => <Object?>[
        headers,
        rows,
        flex,
        thermalLabelColumn,
        thermalValueColumn,
        thermalDetailColumn,
        leftAlignedColumns,
      ];
}
