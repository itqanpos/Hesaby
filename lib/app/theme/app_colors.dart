// lib/app/theme/app_colors.dart
import 'package:flutter/material.dart';

/// Brand and semantic colour tokens for HESABI.
abstract final class AppColors {
  /// Primary brand colour of the HESABI identity.
  static const Color brandPrimary = Color(0xFF0F7B6C);

  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFED6C02);
  static const Color danger = Color(0xFFD32F2F);
  static const Color info = Color(0xFF0288D1);

  static const Color lightBackground = Color(0xFFF5F7F7);
  static const Color lightSurface = Color(0xFFFFFFFF);

  static const Color darkBackground = Color(0xFF0F1413);
  static const Color darkSurface = Color(0xFF171D1C);

  // ---------------------------------------------------------------------------
  // Semantic tokens for money and document state.
  //
  // Each token is named for the meaning it carries, never for its hue, so a
  // screen picks a token by asking "what does this figure mean here?" instead
  // of "which colour do I feel like?". The same meaning then keeps the same
  // colour on the invoice list, the detail panel and the printed copy.
  //
  // Every text pair below was measured against WCAG 2.1 AA (4.5:1 for text
  // under 18.66px bold / 24px): [settled] on [settledSurface] 4.67,
  // [owedStrong] on [owedSurface] 4.62, [voidedStrong] on [voidedSurface]
  // 5.72, [electronicStrong] on [electronicSurface] 6.59, white on
  // [electronicStrong] 7.56, [invoice] on [invoiceSurface] 7.98, [neutral] on
  // [neutralSurface] 5.64, [helperText] on white 5.34. [owed] and [voided] are
  // fills and marks only: as small text they measure 3.11 and 4.35 on white,
  // so text uses [owedStrong] and [voidedStrong] instead.
  // ---------------------------------------------------------------------------

  /// Money settled, or a document confirmed. Text on [settledSurface].
  static const Color settled = success;
  static const Color settledSurface = Color(0xFFEDF7EE);

  /// Money still owed, or a document still waiting for a decision.
  static const Color owed = warning;

  /// The same meaning as [owed], tuned for small text (AA on white and on
  /// [owedSurface]).
  static const Color owedStrong = Color(0xFFB45309);
  static const Color owedSurface = Color(0xFFFEF4E8);

  /// A cancelled document, or a destructive action.
  static const Color voided = danger;

  /// [voided] tuned for small text on [voidedSurface].
  static const Color voidedStrong = Color(0xFFB3261E);
  static const Color voidedSurface = Color(0xFFFDECEA);

  /// Electronic money: cards, wallets, transfers. [electronic] is the fill,
  /// [electronicStrong] the AA text (and a dark fill that carries white).
  static const Color electronic = Color(0xFF0284C7);
  static const Color electronicStrong = Color(0xFF075985);
  static const Color electronicSurface = Color(0xFFE0F2FE);

  /// Invoice identity: the number, matching the invoices destination in the
  /// navigation rail.
  static const Color invoice = Color(0xFF6A1B9A);
  static const Color invoiceSurface = Color(0xFFF4E9F7);

  /// Secondary, neutral information: drafts, previous balances, unknowns.
  static const Color neutral = Color(0xFF55625F);
  static const Color neutralSurface = Color(0xFFEEF2F1);

  /// Small explanatory text that must stay quiet but still pass AA.
  static const Color helperText = Color(0xFF5F6E6B);
}
