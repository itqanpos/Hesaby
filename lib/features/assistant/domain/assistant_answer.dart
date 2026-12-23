// lib/features/assistant/domain/assistant_answer.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// إجابة المساعد: رقم واحد + سطر سياق واحد.
///
/// `value == null` معناها «مفيش بيانات» — الشاشة بتعرض «—» مش صفر. الصفر
/// الحقيقي (فترة فيها فواتير بصفر) بيتبعت كـ"0" مش null.
@immutable
class AssistantAnswer extends Equatable {
  const AssistantAnswer({
    required this.title,
    required this.value,
    this.unit,
    required this.contextLine,
    this.hasData = true,
  });

  /// إجابة «مفيش بيانات».
  const AssistantAnswer.empty({
    required this.title,
    required this.contextLine,
  })  : value = null,
        unit = null,
        hasData = false;

  final String title;

  /// الرقم جاهز للعرض، أو `null` لو مفيش بيانات.
  final String? value;

  /// «ج.م» أو «فاتورة»… بتيجي من نفس الوحدة اللي التقارير بتستخدمها.
  final String? unit;

  /// سطر واحد: عدد الفواتير، أو اسم المندوب، أو الفترة.
  final String contextLine;

  final bool hasData;

  /// النص اللي بيتعرض لو مفيش بيانات.
  String get displayValue => value ?? '—';

  @override
  List<Object?> get props => <Object?>[title, value, unit, contextLine, hasData];
}
