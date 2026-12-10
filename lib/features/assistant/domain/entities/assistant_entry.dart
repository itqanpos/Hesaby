// lib/features/assistant/domain/entities/assistant_entry.dart

import 'package:flutter/foundation.dart';

/// أقسام المساعد: كل قسم بيجمع أسئلة وظيفة واحدة من وظائف التطبيق.
enum AssistantCategory {
  invoices('الفواتير'),
  inventory('المخزون'),
  cash('الوردية والخزنة'),
  backup('النسخ الاحتياطي'),
  rep('المندوب'),
  notifications('الإشعارات'),
  subscription('الاشتراك'),
  settings('الإعدادات');

  const AssistantCategory(this.label);

  /// الاسم اللي بيظهر على الشيب وفي نتائج البحث.
  final String label;
}

/// سؤال واحد مع إجابته، زي ما بيتعرضوا في صفحة الإعدادات.
@immutable
class AssistantEntry {
  const AssistantEntry({
    required this.id,
    required this.category,
    required this.question,
    required this.answer,
  });

  /// معرّف ثابت، بيستخدم في الاختبارات ومش بيظهر للمستخدم.
  final String id;

  final AssistantCategory category;

  /// السؤال بصيغة المستخدم، مش بصيغة دليل استخدام.
  final String question;

  /// الإجابة بالعربي المصري، من غير كلام تقني.
  final String answer;
}
