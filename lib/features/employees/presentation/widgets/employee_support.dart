// lib/features/employees/presentation/widgets/employee_support.dart

import '../../domain/repositories/employee_repository.dart';
import '../../domain/repositories/sales_rep_repository.dart';

// ============================================================================
// Localization
// ============================================================================

String employeeFailureMessage(EmployeeFailureType type) => switch (type) {
      EmployeeFailureType.network =>
        'تعذّر الاتصال بالخادم. تحقق من اتصالك.',
      EmployeeFailureType.unauthorized =>
        'لا تملك صلاحية إدارة الموظفين.',
      EmployeeFailureType.notFound => 'الموظف غير موجود.',
      EmployeeFailureType.invalidInput => 'تحقق من البيانات المُدخلة.',
      EmployeeFailureType.codeConflict =>
        'كود الدخول مستخدم بالفعل. اختر كودًا آخر.',
      EmployeeFailureType.alreadyHasAccount =>
        'هذا الموظف لديه حساب دخول بالفعل.',
      EmployeeFailureType.invalidResponse =>
        'تعذّر قراءة البيانات من الخادم.',
      EmployeeFailureType.unknown => 'حدث خطأ غير متوقع. حاول مرة أخرى.',
    };

String salesRepFailureMessage(SalesRepFailureType type) => switch (type) {
      SalesRepFailureType.network =>
        'تعذّر الاتصال بالخادم. تحقق من اتصالك.',
      SalesRepFailureType.unauthorized =>
        'لا تملك صلاحية إدارة المندوبين.',
      SalesRepFailureType.permissionDenied =>
        'يتطلب دور مالك أو مدير أو مشرف.',
      SalesRepFailureType.validationFailed =>
        'تحقق من البيانات المُدخلة.',
      SalesRepFailureType.notFound => 'المندوب غير موجود.',
      SalesRepFailureType.invalidResponse =>
        'تعذّر قراءة البيانات من الخادم.',
      SalesRepFailureType.unknown =>
        'حدث خطأ غير متوقع. حاول مرة أخرى.',
    };
