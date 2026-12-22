// lib/features/pos/data/services/pos_preferences.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/storage/preferences_storage.dart';
import 'pdf_receipt_builder.dart';

abstract final class PosPreferences {
  static const String paperSizeKey = 'pos.paper_size';
  static const String savedPrinterKey = 'pos.saved_printer';
  static const String autoPrintKey = 'pos.auto_print';

  /// ظهور زر «فتح الدرج» في نقطة البيع. مخفي افتراضيًا، والكاشير/المدير/
  /// المالك بيفعّلوه من الإعدادات على الجهاز اللي عليه الدرج.
  static const String drawerButtonKey = 'pos.drawer_button';

  static const ReceiptPaperSize defaultPaperSize = ReceiptPaperSize.mm80;

  /// 58 mm is retired in Hesaby: receipts print on 80 mm only. A device that
  /// still has 58 mm stored falls back to 80 mm instead of keeping a width the
  /// app no longer offers.
  static ReceiptPaperSize parsePaperSize(String? raw) {
    if (raw == null) {
      return defaultPaperSize;
    }
    for (final ReceiptPaperSize size in ReceiptPaperSize.values) {
      if (size.name == raw) {
        return size == ReceiptPaperSize.mm58 ? defaultPaperSize : size;
      }
    }
    return defaultPaperSize;
  }
}

class PosPaperSizeNotifier extends AsyncNotifier<ReceiptPaperSize> {
  bool _isDisposed = false;

  @override
  Future<ReceiptPaperSize> build() async {
    _isDisposed = false;
    ref.onDispose(() => _isDisposed = true);

    final PreferencesStorage storage =
        await ref.watch(preferencesStorageProvider.future);
    final String? raw = await storage.readString(key: PosPreferences.paperSizeKey);
    final ReceiptPaperSize parsed = PosPreferences.parsePaperSize(raw);
    if (raw != null && raw != parsed.name) {
      // One-time migration of a retired value (mm58 -> mm80) so the stored
      // preference matches what the app actually prints.
      try {
        await storage.writeString(
          key: PosPreferences.paperSizeKey,
          value: parsed.name,
        );
      } on Object {
        // A failed migration is harmless: parsePaperSize keeps returning 80 mm.
      }
    }
    return parsed;
  }

  Future<void> setPaperSize(ReceiptPaperSize size) async {
    final ReceiptPaperSize? previous = state.valueOrNull;
    if (!_isDisposed) {
      state = AsyncData<ReceiptPaperSize>(size);
    }

    final PreferencesStorage storage = await ref.read(preferencesStorageProvider.future);
    try {
      await storage.writeString(key: PosPreferences.paperSizeKey, value: size.name);
    } catch (error, stackTrace) {
      if (!_isDisposed) {
        if (previous != null) {
          state = AsyncData<ReceiptPaperSize>(previous);
        } else {
          state = AsyncError<ReceiptPaperSize>(error, stackTrace);
        }
      }
      rethrow;
    }
  }
}

final posPaperSizeProvider =
    AsyncNotifierProvider<PosPaperSizeNotifier, ReceiptPaperSize>(
  PosPaperSizeNotifier.new,
);

// ============================================================================
// مزود الطباعة التلقائية
// ============================================================================

class AutoPrintNotifier extends AsyncNotifier<bool> {
  bool _isDisposed = false;

  @override
  Future<bool> build() async {
    _isDisposed = false;
    ref.onDispose(() => _isDisposed = true);

    final PreferencesStorage storage =
        await ref.watch(preferencesStorageProvider.future);
    final String? raw = await storage.readString(key: PosPreferences.autoPrintKey);
    
    return raw == 'true';
  }

  Future<void> setAutoPrint(bool value) async {
    if (!_isDisposed) {
      state = AsyncData<bool>(value);
    }

    final PreferencesStorage storage = await ref.read(preferencesStorageProvider.future);
    await storage.writeString(key: PosPreferences.autoPrintKey, value: value.toString());
  }
}

final autoPrintProvider = AsyncNotifierProvider<AutoPrintNotifier, bool>(
  AutoPrintNotifier.new,
);

// ============================================================================
// زر فتح الدرج
// ============================================================================

/// بيحفظ ظهور زر «فتح الدرج» على الجهاز ده (زي الطباعة التلقائية بالظبط:
/// إعداد الجهاز، مش إعداد الشركة — كل جهاز وليه درجه).
class DrawerButtonNotifier extends AsyncNotifier<bool> {
  bool _isDisposed = false;

  @override
  Future<bool> build() async {
    _isDisposed = false;
    ref.onDispose(() => _isDisposed = true);

    final PreferencesStorage storage =
        await ref.watch(preferencesStorageProvider.future);
    final String? raw =
        await storage.readString(key: PosPreferences.drawerButtonKey);

    return raw == 'true';
  }

  Future<void> setEnabled(bool value) async {
    if (!_isDisposed) {
      state = AsyncData<bool>(value);
    }

    final PreferencesStorage storage =
        await ref.read(preferencesStorageProvider.future);
    await storage.writeString(
      key: PosPreferences.drawerButtonKey,
      value: value.toString(),
    );
  }
}

final drawerButtonProvider = AsyncNotifierProvider<DrawerButtonNotifier, bool>(
  DrawerButtonNotifier.new,
);
