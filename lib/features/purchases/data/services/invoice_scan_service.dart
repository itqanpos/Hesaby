// lib/features/purchases/data/services/invoice_scan_service.dart
//
// قراءة فاتورة من صورة. المحرك: Gemini Flash vision عبر Supabase Edge
// Function اسمها `invoice-scan`.
//
// ليه Edge Function وليه مش من التطبيق مباشرة: أي مفتاح بيتحط في بيلد
// الويب بيتكتب جوّه main.dart.js، وأي حد يفتح الملف ياخده ويستهلك حساب
// صاحب المفتاح. نفس الكلام في الـAPK. فالمفتاح قاعد في أسرار الـEdge
// Function (`GEMINI_API_KEY`) والتطبيق بيناديها بجلسة المستخدم بس.
//
// مفيش أي مفتاح في الكود ولا في `--dart-define`. لو الدالة مش منشورة أو
// المفتاح مش متظبّط، بترجع [InvoiceScanFailure] والشاشة بتقول
// «مقدرتش أقرا الفاتورة — كمّلها بإيدك».

import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/invoice_scan.dart';
import 'invoice_scan_parser.dart';

enum InvoiceScanFailureKind {
  /// الدالة مش منشورة / المفتاح مش متظبّط / مفيش جلسة.
  notConfigured,

  /// الشبكة أو السيرفر مردّش.
  network,

  /// المستخدم وصل حد الاستهلاك.
  rateLimited,

  /// الصورة كبيرة أو مش مفهومة أو الرد مش JSON.
  unreadable,
}

class InvoiceScanFailure implements Exception {
  const InvoiceScanFailure(this.kind, {this.detail});

  final InvoiceScanFailureKind kind;
  final String? detail;

  @override
  String toString() =>
      'InvoiceScanFailure(${kind.name}${detail == null ? '' : ': $detail'})';
}

/// أقصى حجم صورة بيتبعت للدالة — 4 ميجا بايت.
///
/// الصور بتتصغّر قبل الرفع (عرض 2000 بكسل)، وده سقف أمان للاستهلاك
/// ولحجم الطلب.
const int invoiceScanMaxImageBytes = 4 * 1024 * 1024;

/// اسم الـEdge Function — عقد بين التطبيق وديفوبس.
const String invoiceScanFunctionName = 'invoice-scan';

abstract interface class InvoiceScanService {
  /// جاهز للنداء؟ (في الحالة دي: في جلسة مستخدم.)
  bool get isConfigured;

  Future<ScannedInvoice> scan({
    required Uint8List imageBytes,
    required String mimeType,
  });
}

/// جسم الطلب للدالة — نقي عشان يتستر.
Map<String, Object?> buildInvoiceScanPayload({
  required Uint8List imageBytes,
  required String mimeType,
}) {
  return <String, Object?>{
    'image_base64': base64Encode(imageBytes),
    'mime_type': mimeType,
  };
}

/// الخدمة الحقيقية: تنادي الـEdge Function.
class SupabaseInvoiceScanService implements InvoiceScanService {
  SupabaseInvoiceScanService({required SupabaseClient? client})
      : _client = client;

  final SupabaseClient? _client;

  @override
  bool get isConfigured => _client != null;

  @override
  Future<ScannedInvoice> scan({
    required Uint8List imageBytes,
    required String mimeType,
  }) async {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const InvoiceScanFailure(InvoiceScanFailureKind.notConfigured);
    }
    if (imageBytes.isEmpty) {
      throw const InvoiceScanFailure(InvoiceScanFailureKind.unreadable);
    }
    if (imageBytes.length > invoiceScanMaxImageBytes) {
      throw const InvoiceScanFailure(
        InvoiceScanFailureKind.unreadable,
        detail: 'image too large',
      );
    }

    final FunctionResponse response;
    try {
      response = await client.functions.invoke(
        invoiceScanFunctionName,
        body: buildInvoiceScanPayload(
          imageBytes: imageBytes,
          mimeType: mimeType,
        ),
      );
    } on FunctionException catch (error) {
      throw InvoiceScanFailure(
        _kindForStatus(error.status),
        detail: 'function ${error.status}',
      );
    } on Object catch (error) {
      throw InvoiceScanFailure(
        InvoiceScanFailureKind.network,
        detail: error.toString(),
      );
    }

    final Object? data = response.data;
    if (data is! Map) {
      throw const InvoiceScanFailure(InvoiceScanFailureKind.unreadable);
    }
    final Map<String, Object?> body = data.map<String, Object?>(
      (Object? key, Object? value) => MapEntry<String, Object?>('$key', value),
    );

    // الدالة بترجّع `{ok: false, error: '...'}` لو القراءة نفسها فشلت.
    if (body['ok'] == false) {
      throw const InvoiceScanFailure(InvoiceScanFailureKind.unreadable);
    }
    final Object invoice = body['invoice'] ?? body;
    if (invoice is! Map) {
      throw const InvoiceScanFailure(InvoiceScanFailureKind.unreadable);
    }

    try {
      return parseInvoiceScan(
        jsonEncode(invoice.map<String, Object?>(
          (Object? key, Object? value) => MapEntry<String, Object?>('$key', value),
        )),
      );
    } on InvoiceScanFormatException catch (error) {
      throw InvoiceScanFailure(
        InvoiceScanFailureKind.unreadable,
        detail: error.toString(),
      );
    }
  }

  InvoiceScanFailureKind _kindForStatus(int status) {
    if (status == 401 || status == 403) {
      return InvoiceScanFailureKind.notConfigured;
    }
    if (status == 429) return InvoiceScanFailureKind.rateLimited;
    if (status == 404) return InvoiceScanFailureKind.notConfigured;
    return InvoiceScanFailureKind.network;
  }
}
