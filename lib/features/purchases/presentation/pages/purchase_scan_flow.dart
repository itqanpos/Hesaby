// lib/features/purchases/presentation/pages/purchase_scan_flow.dart
//
// «صوّر فاتورة»: ياخد صورة، يقراها، يفتح شاشة المسودة، وبعدها يملا فورم
// فاتورة الشراء بالمسودة.
//
// القراءة عمرها ما بتنزل فاتورة: أقصى حاجة توصلها إنها تملّي الفورم،
// والمستخدم هو اللي بيحفظ.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/logger.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../data/services/invoice_scan_service.dart';
import '../../domain/entities/invoice_scan.dart';
import '../providers/purchase_scan_draft_provider.dart';
import 'purchase_scan_draft_page.dart';

/// رسالة الفشل الهادية — نفس النص اللي شاشة المسودة بتعرضه.
const String scanFailureMessage = 'مقدرتش أقرا الفاتورة — كمّلها بإيدك';

/// بينفّذ خطوة «صوّر فاتورة» كاملة من شاشة المشتريات.
Future<void> startPurchaseScanFlow(BuildContext context, WidgetRef ref) async {
  final ImagePicker picker = ImagePicker();
  final bool useCamera = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  XFile? file;
  try {
    file = await picker.pickImage(
      source: useCamera ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 88,
      maxWidth: 2000,
    );
  } on Object catch (error, stackTrace) {
    AppLogger.error('invoice scan pick failed', error, stackTrace);
    return;
  }
  if (file == null) return;

  Uint8List bytes;
  try {
    bytes = await file.readAsBytes();
  } on Object catch (error, stackTrace) {
    AppLogger.error('invoice scan read failed', error, stackTrace);
    return;
  }
  if (bytes.isEmpty) return;

  final List<Product> catalog;
  try {
    catalog = await ref.read(productsProvider.future);
  } on Object catch (error, stackTrace) {
    AppLogger.error('invoice scan catalog failed', error, stackTrace);
    return;
  }

  if (!context.mounted) return;
  final NavigatorState navigator = Navigator.of(context);

  final String mimeType = _mimeTypeOf(file.path, file.mimeType);

  // حلقة إعادة المحاولة: لو القراءة فشلت والمستخدم دوس «جرّب تاني»، بنقرا
  // نفس الصورة تاني من غير ما نرجّعه لاختيار صورة من الأول.
  while (true) {
    // القراءة بتاخد ثواني — شاشة الانتظار بتقفل في كل الحالات.
    bool busyOpen = true;
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => const _ScanProgressDialog(),
    ).whenComplete(() => busyOpen = false));

    ScannedInvoice scanned = const ScannedInvoice.empty();
    bool failed = false;
    try {
    // المفتاح قاعد على السيرفر في أسرار الـEdge Function — مفيش مفتاح هنا.
    final SupabaseInvoiceScanService service = SupabaseInvoiceScanService(
      client: ref.read(supabaseClientProvider),
    );
      scanned = await service.scan(
        imageBytes: bytes,
        mimeType: mimeType,
      );
      if (scanned.isEmpty) failed = true;
    } on Object catch (error, stackTrace) {
      AppLogger.error('invoice scan failed', error, stackTrace);
      failed = true;
    } finally {
      if (busyOpen && navigator.mounted) navigator.pop();
    }

    if (!context.mounted) return;

    final Map<String, Object?>? result =
        await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute<Map<String, Object?>>(
        builder: (BuildContext _) => PurchaseScanDraftPage(
          scanned: scanned,
          imageBytes: bytes,
          catalog: catalog,
          readFailure: failed,
        ),
      ),
    );

    // «جرّب تاني» من شاشة المسودة: نقرا نفس الصورة تاني.
    if (result != null && result[PurchaseScanDraftPage.retryKey] == true) {
      continue;
    }

    final ScannedPurchaseDraft? draft =
        result == null ? null : result['draft'] as ScannedPurchaseDraft?;
    if (draft == null) return;

    ref.read(pendingPurchaseScanDraftProvider.notifier).state = draft;
    if (!context.mounted) return;
    context.goNamed(AppRouter.purchaseNewName);
    return;
  }
}

String _mimeTypeOf(String path, String? reported) {
  final String lower = path.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.heic')) return 'image/heic';
  final String? value = reported?.trim();
  if (value != null && value.startsWith('image/')) return value;
  return 'image/jpeg';
}

class _ScanProgressDialog extends StatelessWidget {
  const _ScanProgressDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      content: Row(
        children: <Widget>[
          const SizedBox(
            width: AppSpacing.s20,
            height: AppSpacing.s20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: AppSpacing.s16),
          Text(
            'بقرا الفاتورة…',
            style: TextStyle(fontSize: AppFontSize.f14),
          ),
        ],
      ),
    );
  }
}
