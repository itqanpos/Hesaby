// lib/features/companies/domain/repositories/plans_catalog_repository.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../entities/plan_offer.dart';

/// أنواع الفشل اللي الواجهة بتترجمها لرسالة مفهومة.
enum PlansCatalogFailureType { network, unauthorized, invalidResponse, unknown }

/// استثناء المجال لكتالوج الباقات.
@immutable
class PlansCatalogException extends Equatable implements Exception {
  const PlansCatalogException({
    required this.type,
    this.cause,
    this.stackTrace,
  });

  final PlansCatalogFailureType type;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  List<Object?> get props => <Object?>[type];

  @override
  String toString() => 'PlansCatalogException(type: ${type.name})';
}

/// عقد قراءة كتالوج الباقات من جهة العميل.
///
/// القراءة بتمر على دالة `app_plans_catalog()` على السيرفر، ودي اللي بتحدد
/// الباقات النشطة والحقول المسموح عرضها. الجدول نفسه مش مفتوح للتطبيق.
abstract interface class PlansCatalogRepository {
  /// الباقات النشطة، مرتبة بترتيب المنصة.
  Future<List<PlanOffer>> loadCatalog();
}
