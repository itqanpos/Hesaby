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
import 'package:image/image.dart' as img;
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

  // الصورة بتتصغّر قبل الرفع: النداء بيبقى أسرع، والاستهلاك أقل، و٨٠ مم
  // بتتقرا كويس على عرض ١١٠٠ بكسل. لو التصغير فشل بنبعت الأصل.
  Uint8List uploadBytes = bytes;
  try {
    uploadBytes = await compute(_prepareForUpload, bytes);
  } on Object catch (error, stackTrace) {
    AppLogger.error('invoice scan prepare failed', error, stackTrace);
  }
  final String uploadMime =
      _looksLikeJpeg(uploadBytes) ? 'image/jpeg' : mimeType;

  // حلقة إعادة المحاولة: لو القراءة فشلت والمستخدم دوس «جرّب تاني»، بنقرا
  // نفس الصورة تاني من غير ما نرجّعه لاختيار صورة من الأول.
  while (true) {
    // القراءة بتاخد ثواني — شاشة الانتظار بتقفل في كل الحالات.
    bool busyOpen = true;
    bool cancelled = false;
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => _ScanProgressDialog(
        onCancel: () {
          cancelled = true;
          Navigator.of(dialogContext).pop();
        },
      ),
    ).whenComplete(() => busyOpen = false));

    ScannedInvoice scanned = const ScannedInvoice.empty();
    bool failed = false;
    try {
    // المفتاح قاعد على السيرفر في أسرار الـEdge Function — مفيش مفتاح هنا.
    final SupabaseInvoiceScanService service = SupabaseInvoiceScanService(
      client: ref.read(supabaseClientProvider),
    );
      scanned = await service.scan(
        imageBytes: uploadBytes,
        mimeType: uploadMime,
      );
      if (scanned.isEmpty) failed = true;
    } on Object catch (error, stackTrace) {
      AppLogger.error('invoice scan failed', error, stackTrace);
      failed = true;
    } finally {
      if (busyOpen && navigator.mounted) navigator.pop();
    }

    if (!context.mounted) return;

    // المستخدم ألغى وهو مستني: مفيش مسودة تفتح ومفيش أي حاجة تتحفظ.
    if (cancelled) return;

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

class _ScanProgressDialog extends StatefulWidget {
  const _ScanProgressDialog({required this.onCancel});

  final VoidCallback onCancel;

  @override
  State<_ScanProgressDialog> createState() => _ScanProgressDialogState();
}

class _ScanProgressDialogState extends State<_ScanProgressDialog> {
  Timer? _timer;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    // عدّاد ثواني صادق: القراءة بتاخد من ثواني لحد أكتر من دقيقة، والسكوت
    // من غير عدّاد بيخلي المستخدم يحس إن التطبيق اتعلّق.
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer _) {
      if (!mounted) return;
      setState(() => _seconds++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'بقرا الفاتورة…',
                  style: TextStyle(fontSize: AppFontSize.f14),
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  _seconds < 3 ? 'ثواني معدودة' : '$_seconds ثانية',
                  style: TextStyle(
                    fontSize: AppFontSize.f12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: widget.onCancel,
          child: const Text('إلغاء'),
        ),
      ],
    );
  }
}

/// تصغير الصورة قبل الرفع (بيتنفذ في isolate عشان الواجهة ما تتلخمش).
Uint8List _prepareForUpload(Uint8List bytes) {
  try {
    final img.Image? decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;
    const int maxWidth = 1100;
    final img.Image resized = decoded.width > maxWidth
        ? img.copyResize(
            decoded,
            width: maxWidth,
            interpolation: img.Interpolation.average,
          )
        : decoded;
    final Uint8List jpeg =
        Uint8List.fromList(img.encodeJpg(resized, quality: 82));
    return jpeg.length < bytes.length ? jpeg : bytes;
  } on Object catch (_) {
    return bytes;
  }
}

bool _looksLikeJpeg(Uint8List bytes) =>
    bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
