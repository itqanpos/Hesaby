// lib/core/printing/pdf_download_stub.dart
//
// Not the web: there is a real share sheet, so nothing to download here.
//
// بيرجّع false بدل ما يرمي استثناء. الاستثناء كان بيطلع من جوه onPressed
// بتاع زرار «تنزيل PDF» فبيتبلع في الكونسول: الديالوج بيفضل مفتوح، مفيش ملف
// بينزل، ومفيش أي رسالة للمستخدم. لما البناء مايكونش فيه `dart:html`
// (بناء WASM مثلاً) الاستيراد الشرطي بيوصل هنا، فالسلوك لازم يبقى مفهوم
// للكود اللي بينادي: «التنزيل مش متاح» مش انفجار.

import 'dart:typed_data';

bool downloadPdfBytes(Uint8List bytes, String filename) => false;
