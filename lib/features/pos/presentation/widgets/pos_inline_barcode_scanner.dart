// lib/features/pos/presentation/widgets/pos_inline_barcode_scanner.dart
//
// كاميرا المسح كبانر جوه شاشة نقطة البيع على الموبايل (قرار محمد ٣١/١٢):
// قبل كده زرار المسح كان بيفتح شاشة كاملة، فالسلة والبنود كانوا بيختفوا
// والكاشير مايشوفش اللي بيتضاف. دلوقتي البانر بياخد ~٣٣٪ من أعلى الشاشة
// والسلة والإجماليات تحته ظاهرة ومتفاعلة.
//
// البانر بيفضل مفتوح بعد كل صنف: القراءة بتتنضف بحارس تكرار
// ([BarcodeRepeatGuard]) عشان نفس الباركود ما يتضافش مرتين في نص ثانية،
// والكاميرا بتكمّل للصنف اللي بعده.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/logger.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/services/barcode_beep.dart';
import '../../domain/services/barcode_repeat_guard.dart';

/// بانر الكاميرا اللي بيفضل أعلى شاشة البيع.
class PosInlineBarcodeScanner extends StatefulWidget {
  const PosInlineBarcodeScanner({
    super.key,
    required this.onDetected,
    required this.onClose,
    this.height,
    this.cameraPreview,
  });

  /// بيتنادى مع كل باركود جديد — الكاميرا بتفضل شغالة بعده.
  final ValueChanged<String> onDetected;

  /// X: يقفل الكاميرا ويرجّع الشاشة لشكلها العادي.
  final VoidCallback onClose;

  /// ارتفاع البانر. الافتراضي ~٣٣٪ من الشاشة (قرار محمد).
  final double? height;

  /// معاينة بديلة للكاميرا — للاختبار والرندر بس، مش للشاشة الحقيقية.
  final Widget? cameraPreview;

  @override
  State<PosInlineBarcodeScanner> createState() =>
      _PosInlineBarcodeScannerState();
}

class _PosInlineBarcodeScannerState extends State<PosInlineBarcodeScanner>
    with WidgetsBindingObserver {
  late final MobileScannerController _controller;
  final BarcodeRepeatGuard _guard = BarcodeRepeatGuard();
  final TextEditingController _manualController = TextEditingController();
  final FocusNode _manualFocus = FocusNode();

  bool _starting = false;
  bool _isRetrying = false;
  MobileScannerException? _cameraError;

  /// في الرندر والاختبار بنحط معاينة بديلة بدل الكاميرا الحقيقية.
  bool get _hasInjectedPreview => widget.cameraPreview != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _controller = MobileScannerController(
      autoStart: false,
      detectionSpeed: DetectionSpeed.unrestricted,
      facing: CameraFacing.back,
      torchEnabled: false,
      formats: const <BarcodeFormat>[
        BarcodeFormat.ean13,
        BarcodeFormat.ean8,
        BarcodeFormat.upcA,
        BarcodeFormat.upcE,
        BarcodeFormat.code128,
        BarcodeFormat.code39,
      ],
    );

    if (!_hasInjectedPreview) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startCamera());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _manualController.dispose();
    _manualFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final MobileScannerException? error = _cameraError;
      if (error == null) {
        _startCamera();
      } else if (error.errorCode == MobileScannerErrorCode.permissionDenied) {
        _retry();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _controller.stop().ignore();
    }
  }

  Future<void> _startCamera() async {
    if (_starting || !mounted || _hasInjectedPreview) return;
    if (_controller.value.isStarting || _controller.value.isRunning) return;
    _starting = true;
    try {
      await _controller.start();
    } on MobileScannerException catch (error) {
      if (error.errorCode ==
          MobileScannerErrorCode.controllerAlreadyInitialized) {
        return;
      }
      if (mounted) _recordError(error);
    } on Object catch (error, stackTrace) {
      AppLogger.error('Barcode camera start failed', error, stackTrace);
      if (mounted && _cameraError == null) {
        setState(() {
          _cameraError = MobileScannerException(
            errorCode: MobileScannerErrorCode.genericError,
            errorDetails: const MobileScannerErrorDetails(
              message: 'Unknown camera error',
            ),
          );
        });
      }
    } finally {
      _starting = false;
    }
  }

  void _recordError(MobileScannerException error) {
    AppLogger.error(
      'Inline barcode scanner error: code=${error.errorCode.name} '
      'details=${error.errorDetails?.message ?? "n/a"}',
      error,
    );
    if (mounted && _cameraError == null) {
      setState(() => _cameraError = error);
    }
  }

  Future<void> _retry() async {
    if (_isRetrying) return;
    setState(() {
      _isRetrying = true;
      _cameraError = null;
    });
    try {
      await _controller.stop();
    } on Object {
      // تجاهل — المحاولة الجديدة بتبدأ من الأول.
    }
    if (!mounted) return;
    await _startCamera();
    if (mounted) setState(() => _isRetrying = false);
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
    } on Object catch (error, stackTrace) {
      AppLogger.error('Torch toggle failed', error, stackTrace);
    }
  }

  void _handleDetection(BarcodeCapture capture) {
    for (final Barcode barcode in capture.barcodes) {
      final String? raw = barcode.rawValue;
      if (raw == null) continue;
      final String value = raw.trim();
      if (!_guard.shouldAccept(value)) continue;
      _emit(value);
      return;
    }
  }

  /// صوت خفيف + اهتزاز + تسليم القيمة للشاشة — والكاميرا سايبة شغالة.
  void _emit(String value) {
    BarcodeBeep.instance.play();
    HapticFeedback.mediumImpact().ignore();
    widget.onDetected(value);
  }

  void _submitManual() {
    final String value = _manualController.text.trim();
    if (value.isEmpty) return;
    _manualController.clear();
    // نسجّل القيمة في الحارس كمان: لو نفس الصنف عدّى قصاد الكاميرا بعد
    // الإدخال اليدوي بلحظة، ما يتضافش مرتين.
    _guard.shouldAccept(value);
    _emit(value);
    _manualFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final double height =
        widget.height ?? MediaQuery.sizeOf(context).height * 0.33;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s8,
        AppSpacing.s8,
        AppSpacing.s8,
        AppSpacing.s0,
      ),
      child: Container(
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          // لون الهوية (التركواز) — مش أزرق.
          color: AppColors.tealAction,
          borderRadius: BorderRadius.circular(AppColors.radiusCard),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildHeader(context),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s8,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.r8),
                  child: _buildPreview(),
                ),
              ),
            ),
            _buildManualRow(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final bool hasError = _cameraError != null;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.s12,
        AppSpacing.s2,
        AppSpacing.s4,
        AppSpacing.s2,
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.qr_code_scanner,
            color: AppColors.onBrand,
            size: AppFontSize.f16,
          ),
          const SizedBox(width: AppSpacing.s6),
          Text(
            L10n.current.scanBarcode,
            style: const TextStyle(
              color: AppColors.onBrand,
              fontSize: AppFontSize.f13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder: (BuildContext context, MobileScannerState state, _) {
              final bool unavailable =
                  state.torchState == TorchState.unavailable ||
                      _hasInjectedPreview;
              final bool on = state.torchState == TorchState.on;
              return IconButton(
                tooltip: 'الفلاش',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  on ? Icons.flash_on : Icons.flash_off_outlined,
                  color: AppColors.onBrand,
                  size: AppFontSize.f18,
                ),
                onPressed: (hasError || unavailable) ? null : _toggleTorch,
              );
            },
          ),
          IconButton(
            tooltip: 'إغلاق الكاميرا',
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.close,
              color: AppColors.onBrand,
              size: AppFontSize.f18,
            ),
            onPressed: widget.onClose,
          ),
        ],
      ),
    );
  }

  Widget _buildPreview() {
    final Widget injected = widget.cameraPreview ?? const SizedBox.shrink();
    final MobileScannerException? error = _cameraError;

    if (_hasInjectedPreview) {
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          injected,
          const IgnorePointer(child: CustomPaint(painter: _ScanOverlay())),
        ],
      );
    }

    if (error != null) {
      return ColoredBox(
        color: AppColors.ink,
        child: _InlineCameraError(
          error: error,
          isRetrying: _isRetrying,
          onRetry: _retry,
          onManualEntry: _manualFocus.requestFocus,
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        MobileScanner(
          controller: _controller,
          onDetect: _handleDetection,
          errorBuilder: (
            BuildContext context,
            MobileScannerException error,
          ) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _cameraError == null) _recordError(error);
            });
            return const ColoredBox(
              color: AppColors.ink,
              child: Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(
                    AppColors.onBrand,
                  ),
                ),
              ),
            );
          },
          placeholderBuilder: (BuildContext context) => const ColoredBox(
            color: AppColors.ink,
            child: Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.onBrand),
              ),
            ),
          ),
        ),
        const IgnorePointer(child: CustomPaint(painter: _ScanOverlay())),
      ],
    );
  }

  Widget _buildManualRow(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s8),
      child: Container(
        height: AppPosBar.rowHeight,
        padding: const EdgeInsetsDirectional.only(
          start: AppSpacing.s12,
          end: AppSpacing.s4,
        ),
        decoration: BoxDecoration(
          color: AppColors.page,
          borderRadius: BorderRadius.circular(AppRadius.r8),
        ),
        child: Row(
          children: <Widget>[
            const Icon(
              Icons.keyboard,
              color: AppColors.meta,
              size: AppFontSize.f18,
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: TextField(
                controller: _manualController,
                focusNode: _manualFocus,
                textInputAction: TextInputAction.done,
                keyboardType: TextInputType.text,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.deny(RegExp(r'\s')),
                ],
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: AppFontSize.f13,
                ),
                decoration: const InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText: 'أدخل الباركود يدويًا',
                  hintStyle: TextStyle(
                    color: AppColors.faint,
                    fontSize: AppFontSize.f13,
                  ),
                ),
                onSubmitted: (_) => _submitManual(),
              ),
            ),
            // زرار صغير مظبوط على ارتفاع الصف — IconButton الافتراضي ٤٨
            // بيطلع بره الصف ويقص.
            SizedBox(
              width: AppSpacing.s32,
              height: AppSpacing.s32,
              child: Material(
                color: AppColors.tealAction,
                borderRadius: BorderRadius.circular(AppRadius.r8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.r8),
                  onTap: _submitManual,
                  child: const Icon(
                    Icons.keyboard_return,
                    color: AppColors.onAction,
                    size: AppFontSize.f16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// إطار المسح + خط الليزر فوق المعاينة
// ============================================================================

class _ScanOverlay extends CustomPainter {
  const _ScanOverlay();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final double width = (size.width * 0.62).clamp(160.0, 260.0).toDouble();
    final double height = width * 0.5;
    final Rect rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: width,
      height: height,
    );
    final RRect hole = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(AppRadius.r12),
    );

    // تعتيم حوالين الإطار عشان العين تروح على المنطقة اللي فيها الباركود.
    canvas.drawDRRect(
      RRect.fromRectXY(Offset.zero & size, 0, 0),
      hole,
      Paint()..color = AppColors.scrim.withValues(alpha: 0.35),
    );
    canvas.drawRRect(
      hole,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppSpacing.s2
        ..color = AppColors.onBrand.withValues(alpha: 0.5),
    );

    // أركان الإطار.
    const double corner = 22;
    final Paint corners = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppSpacing.s4
      ..strokeCap = StrokeCap.round
      ..color = AppColors.onBrand;
    canvas.drawPath(
      Path()
        ..moveTo(rect.left, rect.top + corner)
        ..lineTo(rect.left, rect.top)
        ..lineTo(rect.left + corner, rect.top)
        ..moveTo(rect.right, rect.top + corner)
        ..lineTo(rect.right, rect.top)
        ..lineTo(rect.right - corner, rect.top)
        ..moveTo(rect.left, rect.bottom - corner)
        ..lineTo(rect.left, rect.bottom)
        ..lineTo(rect.left + corner, rect.bottom)
        ..moveTo(rect.right, rect.bottom - corner)
        ..lineTo(rect.right, rect.bottom)
        ..lineTo(rect.right - corner, rect.bottom),
      corners,
    );

    // خط الليزر في نص الإطار.
    canvas.drawLine(
      Offset(rect.left + AppSpacing.s8, rect.center.dy),
      Offset(rect.right - AppSpacing.s8, rect.center.dy),
      Paint()
        ..color = AppColors.laser
        ..strokeWidth = AppSpacing.s2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ScanOverlay oldDelegate) => false;
}

// ============================================================================
// حالة الخطأ — جوه البانر، والسلة تفضل تحته زي ما هي
// ============================================================================

class _InlineCameraError extends StatelessWidget {
  const _InlineCameraError({
    required this.error,
    required this.isRetrying,
    required this.onRetry,
    required this.onManualEntry,
  });

  final MobileScannerException error;
  final bool isRetrying;
  final VoidCallback onRetry;
  final VoidCallback onManualEntry;

  @override
  Widget build(BuildContext context) {
    final (String title, String hint) = _describe(error);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          const Icon(
            Icons.no_photography_outlined,
            color: AppColors.onBrandMuted,
            size: AppFontSize.f20,
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.onBrand,
              fontSize: AppFontSize.f12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.s2),
          Text(
            hint,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.onBrandMuted,
              fontSize: AppFontSize.f10,
            ),
          ),
          const SizedBox(height: AppSpacing.s6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              TextButton.icon(
                onPressed: isRetrying ? null : onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.onBrand,
                  visualDensity: VisualDensity.compact,
                ),
                icon: isRetrying
                    ? const SizedBox(
                        width: AppSpacing.s12,
                        height: AppSpacing.s12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            AppColors.onBrand,
                          ),
                        ),
                      )
                    : const Icon(Icons.refresh, size: AppFontSize.f14),
                label: const Text(
                  'إعادة المحاولة',
                  style: TextStyle(fontSize: AppFontSize.f11),
                ),
              ),
              const SizedBox(width: AppSpacing.s4),
              TextButton.icon(
                onPressed: onManualEntry,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.onBrand,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.keyboard, size: AppFontSize.f14),
                label: const Text(
                  'إدخال يدوي',
                  style: TextStyle(fontSize: AppFontSize.f11),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static (String, String) _describe(MobileScannerException error) {
    switch (error.errorCode) {
      case MobileScannerErrorCode.permissionDenied:
        return (
          'لم يتم منح صلاحية الكاميرا',
          'افتح إعدادات الجهاز ← التطبيقات ← هذا التطبيق ← الأذونات ← الكاميرا.',
        );
      case MobileScannerErrorCode.unsupported:
        return (
          'المسح بالكاميرا غير مدعوم',
          'استخدم قارئ باركود خارجي أو أدخل الرقم يدويًا.',
        );
      default:
        return ('تعذّر تشغيل الكاميرا', 'حاول مرة أخرى أو أدخل الرقم يدويًا.');
    }
  }
}
