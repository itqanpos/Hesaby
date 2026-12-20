// lib/features/pos/presentation/widgets/printer_scan_sheet.dart

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_pos_printer_platform_image_3/flutter_pos_printer_platform_image_3.dart' as pos;

import '../../../../core/utils/logger.dart';
import '../../domain/entities/printer_device.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../app/theme/app_colors.dart';

Future<PrinterDevice?> showPrinterScanSheet({required BuildContext context}) {
  return showModalBottomSheet<PrinterDevice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext ctx) => const _PrinterScanSheet(),
  );
}

class _PrinterScanSheet extends StatefulWidget {
  const _PrinterScanSheet();

  @override
  State<_PrinterScanSheet> createState() => _PrinterScanSheetState();
}

class _PrinterScanSheetState extends State<_PrinterScanSheet> {
  bool _isLoading = true;
  String? _errorMessage;
  List<PrinterDevice> _devices = const [];

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      List<PrinterDevice> found = [];

      if (kIsWeb) {
        _errorMessage = L10n.current.directPrintingIsNotSupportedInAWebBrowser;
      } else if (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS) {
        // ⬇️ استخدام .toList() مع الـ Stream
        final List<pos.PrinterDevice> usbDevices = await pos.PrinterManager.instance
            .discovery(type: pos.PrinterType.usb)
            .toList();

        found = usbDevices.map((d) {
          return PrinterDevice(
            name: d.name.isEmpty ? L10n.current.usbPrinter : d.name,
            address: '${d.vendorId ?? "0"}:${d.productId ?? "0"}',
            connectionType: PrinterConnectionType.usb,
            vendorId: d.vendorId,
            productId: d.productId,
          );
        }).toList();
      } else {
        // ⬇️ استخدام .toList() مع الـ Stream
        final List<pos.PrinterDevice> btDevices = await pos.PrinterManager.instance
            .discovery(type: pos.PrinterType.bluetooth)
            .toList();

        found = btDevices.map((d) {
          return PrinterDevice(
            name: d.name.isEmpty ? L10n.current.bluetoothPrinter : d.name,
            address: d.address ?? '',
            connectionType: PrinterConnectionType.bluetoothClassic,
          );
        }).toList();
      }

      if (mounted) {
        setState(() {
          _devices = found;
          _isLoading = false;
        });
      }
    } catch (e, s) {
      AppLogger.error('Printer scan failed', e, s);
      if (mounted) {
        setState(() {
          _errorMessage = L10n.current.couldNotSearchForPrintersCheckThatBluetoothIsOnO;
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s0, AppSpacing.s16, AppSpacing.s16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.print_outlined, color: scheme.primary),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: Text(
                  L10n.current.chooseAPrinter,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s12),
          
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_errorMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s24),
              child: Column(
                children: [
                  Icon(Icons.error_outline, color: scheme.error, size: 40),
                  const SizedBox(height: AppSpacing.s12),
                  Text(
                    _errorMessage!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
                  ),
                ],
              ),
            )
          else if (_devices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s32),
              child: Column(
                children: [
                  Icon(Icons.print_disabled_outlined, size: 40, color: scheme.onSurfaceVariant),
                  const SizedBox(height: AppSpacing.s12),
                  Text(
                    L10n.current.noPrintersFound,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.s6),
                  Text(
                    defaultTargetPlatform == TargetPlatform.windows ||
                            defaultTargetPlatform == TargetPlatform.linux ||
                            defaultTargetPlatform == TargetPlatform.macOS
                        ? L10n.current.checkThatThePrinterIsConnectedByUsbAndInstalledO
                        : L10n.current.checkThatBluetoothIsOnAndThePrinterIsPaired,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _devices.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (BuildContext ctx, int index) {
                  final PrinterDevice device = _devices[index];
                  final bool isUsb = device.connectionType == PrinterConnectionType.usb;
                  
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      padding: const EdgeInsets.all(AppSpacing.s8),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        isUsb ? Icons.usb : Icons.bluetooth,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    title: Text(
                      device.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      isUsb ? 'USB' : 'Bluetooth',
                      style: theme.textTheme.bodySmall,
                    ),
                    onTap: () => Navigator.of(context).pop(device),
                  );
                },
              ),
            ),

          const SizedBox(height: AppSpacing.s16),
          
          if (!_isLoading)
            FilledButton.icon(
              onPressed: _scan,
              icon: const Icon(Icons.search),
              label: Text(L10n.current.searchAgain),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
        ],
      ),
    );
  }
}
