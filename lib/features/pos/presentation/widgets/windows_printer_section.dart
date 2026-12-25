// lib/features/pos/presentation/widgets/windows_printer_section.dart
//
// اختيار طابعة ويندوز المتسطبة للطباعة بالدرايفر.
//
// ده المسار اللي بيشتغل على أي طابعة ٨٠ مم متسطبة (USB أو شبكة) من غير
// WinUSB. المسار الخام ESC/POS بيفضل موجود في نفس الشاشة كخيار تاني.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/printing/windows_printer_service.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../providers/printer_providers.dart';

class WindowsPrinterSection extends ConsumerStatefulWidget {
  const WindowsPrinterSection({super.key});

  @override
  ConsumerState<WindowsPrinterSection> createState() =>
      _WindowsPrinterSectionState();
}

class _WindowsPrinterSectionState
    extends ConsumerState<WindowsPrinterSection> {
  List<WindowsPrinter>? _printers;
  String? _selected;
  bool _loading = true;
  bool _saving = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final WindowsPrinterService service = ref.read(
        windowsPrinterServiceProvider,
      );
      final List<WindowsPrinter> printers = await service.available();
      final String? saved = await service.selected();
      if (!mounted) return;
      setState(() {
        _printers = printers;
        _selected = printers.any((WindowsPrinter p) => p.name == saved)
            ? saved
            : null;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _save(String? value) async {
    setState(() => _saving = true);
    await ref.read(windowsPrinterServiceProvider).select(value);
    if (!mounted) return;
    setState(() {
      _selected = value;
      _saving = false;
    });
    showAppMessage(
      context,
      value == null ? 'تم إلغاء اختيار طابعة الويندوز.' : 'تم حفظ الطابعة.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final ThemeData theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'طباعة بالدرايفر (ويندوز)',
          style: TextStyle(
            fontSize: AppFontSize.f14,
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: AppSpacing.s4),
        Text(
          'اختار طابعة متسطبة على الجهاز، والتطبيق يبعت لها الفاتورة ٨٠ مم '
          'بالـspooler — من غير WinUSB.',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
        ),
        const SizedBox(height: AppSpacing.s12),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.s12),
            child: Center(
              child: SizedBox(
                width: AppSpacing.s20,
                height: AppSpacing.s20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (_error != null)
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'مقدرناش نقرا طابعات الجهاز.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.error),
                ),
              ),
              TextButton(onPressed: _load, child: const Text('حاول تاني')),
            ],
          )
        else if ((_printers ?? const <WindowsPrinter>[]).isEmpty)
          Text(
            'مفيش طابعات متسطبة على الجهاز. سطّب الطابعة من ويندوز الأول.',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          )
        else
          DropdownButtonFormField<String?>(
            initialValue: _selected,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'الطابعة',
              border: OutlineInputBorder(),
            ),
            items: <DropdownMenuItem<String?>>[
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('بدون — استخدم المسار الخام'),
              ),
              for (final WindowsPrinter printer in _printers!)
                DropdownMenuItem<String?>(
                  value: printer.name,
                  child: Text(
                    printer.isDefault
                        ? '${printer.name} (الافتراضية)'
                        : printer.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _saving ? null : (String? value) => _save(value),
          ),
      ],
    );
  }
}
