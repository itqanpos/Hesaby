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

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/logger.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../data/services/invoice_scan_service.dart';
import '../../data/services/scan_image_pick.dart';
import '../../data/services/scan_image_pick_result.dart';
import '../../domain/entities/invoice_scan.dart';
import '../providers/purchase_scan_draft_provider.dart';
import 'purchase_scan_draft_page.dart';

/// رسالة الفشل الهادية — نفس النص اللي شاشة المسودة بتعرضه.
const String scanFailureMessage = 'مقدرتش أقرا الفاتورة — كمّلها بإيدك';

/// بينفّذ خطوة «صوّر فاتورة» كاملة من شاشة المشتريات.
Future<void> startPurchaseScanFlow(BuildContext context, WidgetRef ref) async {
  // الأول نسأل: كاميرا ولا صورة محفوظة ولا ملف؟
  final ScanImageSource? source = await showModalBottomSheet<ScanImageSource>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext _) => const _ScanSourceSheet(),
  );
  if (source == null || !context.mounted) return;

  // الاختيار نفسه في خدمة منفصلة: على الويب بتعمل input جديد كل مرة عشان
  // المنتقي يفتح مع كل ضغطة، وعلى الموبايل بتفتح الكاميرا أو المعرض.
  final PickedScanImage? picked;
  try {
    picked = await pickScanImage(source);
  } on Object catch (error, stackTrace) {
    AppLogger.error('invoice scan pick failed', error, stackTrace);
    return;
  }
  if (picked == null) return;
  final PickedScanImage image = picked;

  final Uint8List bytes = image.bytes;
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

  final String mimeType = image.mimeType;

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


/// شيت صغير لاختيار مصدر صورة الفاتورة: كاميرا / صور / ملفات.
class _ScanSourceSheet extends StatelessWidget {
  const _ScanSourceSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: const <Widget>[
          _ScanSourceTile(
            icon: Icons.photo_camera_outlined,
            label: 'الكاميرا',
            source: ScanImageSource.camera,
          ),
          _ScanSourceTile(
            icon: Icons.photo_library_outlined,
            label: 'من الصور',
            source: ScanImageSource.gallery,
          ),
          _ScanSourceTile(
            icon: Icons.folder_open_outlined,
            label: 'من الملفات',
            source: ScanImageSource.files,
          ),
          SizedBox(height: AppSpacing.s8),
        ],
      ),
    );
  }
}

class _ScanSourceTile extends StatelessWidget {
  const _ScanSourceTile({
    required this.icon,
    required this.label,
    required this.source,
  });

  final IconData icon;
  final String label;
  final ScanImageSource source;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, color: scheme.primary),
      title: Text(
        label,
        style: TextStyle(
          fontSize: AppFontSize.f14,
          fontWeight: FontWeight.w600,
        ),
      ),
      trailing: Icon(Icons.chevron_left, color: scheme.onSurfaceVariant),
      onTap: () => Navigator.of(context).pop(source),
    );
  }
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
