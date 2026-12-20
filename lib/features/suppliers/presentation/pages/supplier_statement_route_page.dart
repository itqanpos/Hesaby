// كشف حساب العميل كراوت حقيقي: بياخد الـid من المسار ويجيب العميل بنفسه،
// فالتحديث واللينك المباشر بيفضلوا على نفس الطرف.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../domain/entities/supplier.dart';
import '../providers/supplier_providers.dart';
import '../../../../app/theme/app_colors.dart';
import 'supplier_statement_page.dart';

class SupplierStatementRoutePage extends ConsumerWidget {
  const SupplierStatementRoutePage({super.key, required this.supplierId});

  final String supplierId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Supplier>> customersAsync =
        ref.watch(suppliersProvider);

    return customersAsync.when(
      loading: () => _shell(
        context,
        const Center(child: CircularProgressIndicator()),
      ),
      error: (Object error, StackTrace _) => _shell(
        context,
        const _Message(text: 'تعذّر تحميل بيانات العميل.'),
      ),
      data: (List<Supplier> customers) {
        final Supplier? customer = customers
            .cast<Supplier?>()
            .firstWhere((Supplier? c) => c?.id == supplierId, orElse: () => null);
        if (customer == null) {
          return _shell(
            context,
            const _Message(text: 'الطرف مش موجود.'),
          );
        }
        return SupplierStatementPage(supplier: customer);
      },
    );
  }

  Widget _shell(BuildContext context, Widget body) {
    return AppShell(
      appBar: AppBar(
        title: const Text('كشف حساب'),
        leading: BackButton(
          onPressed: () => context.go(AppRouter.suppliersPath),
        ),
      ),
      body: body,
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s24),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }
}
