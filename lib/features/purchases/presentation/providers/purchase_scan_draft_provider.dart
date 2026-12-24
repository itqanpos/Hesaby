// lib/features/purchases/presentation/providers/purchase_scan_draft_provider.dart
//
// المسودة اللي شاشة القراءة رجّعتها، مستنية فورم فاتورة الشراء يستهلكها.
//
// الفورم هو اللي بيقراها مرة واحدة في `initState` وبيفضّيها، عشان لو رجع
// للفورم تاني مايتكررش نفس السطور.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../pages/purchase_scan_draft_page.dart';

final StateProvider<ScannedPurchaseDraft?> pendingPurchaseScanDraftProvider =
    StateProvider<ScannedPurchaseDraft?>((Ref ref) => null);
