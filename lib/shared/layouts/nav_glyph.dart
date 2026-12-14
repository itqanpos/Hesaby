// lib/shared/layouts/nav_glyph.dart
//
// أيقونات السايد بار على الموبايل، منقولة زي ما هي من الموك أب المعتمد
// (viewBox 16×16، stroke مش fill). المسارات جوه [navGlyphShapes] هي نفس
// مسارات الـSVG اللي في m-drawer-open.html بالحرف؛ أي عنصر مش موجود هنا
// بيرجع لأيقونة Material القديمة.
//
// الرسم stroke بس (مفيش fill)، بحد 1.7 وحدة من الـviewBox، وبيتكبر مع الحجم.

import 'package:flutter/material.dart';

/// شكل أيقونة: مسارات SVG بصيغة `d` على viewBox 16×16.
@immutable
class NavGlyphShape {
  const NavGlyphShape(this.paths);

  final List<String> paths;
}

/// مسارات أيقونات القائمة، مفهرسة بنص العنصر زي ما هو في `_sections`.
const Map<String, NavGlyphShape> navGlyphShapes = <String, NavGlyphShape>{
  'لوحة التحكم': NavGlyphShape(<String>[
    'M3 3h4v4H3zM9 3h4v4H9zM3 9h4v4H3zM9 9h4v4H9z',
  ]),
  'نقطة البيع': NavGlyphShape(<String>[
    'M4 2.5h8v5H4zM3 9.5h10V13H3zM6 6h4',
  ]),
  'المنتجات': NavGlyphShape(<String>[
    'M8 2 3 4.6v6.8L8 14l5-2.6V4.6z',
    'M3 4.6 8 7.2l5-2.6M8 7.2V14',
  ]),
  'المخزون': NavGlyphShape(<String>[
    'M8 2 2 5l6 3 6-3zM2 8l6 3 6-3M2 11l6 3 6-3',
  ]),
  'الفواتير': NavGlyphShape(<String>[
    'M4 2h5l3 3v9H4z',
    'M9 2v3h3M6 8h4M6 10.5h4',
  ]),
  'المشتريات': NavGlyphShape(<String>[
    'M2 4h7v6H2zM9 6.5h2.5L14 9v1h-5z',
    'M3.2 12a1.3 1.3 0 1 0 2.6 0a1.3 1.3 0 1 0 -2.6 0',
    'M10.2 12a1.3 1.3 0 1 0 2.6 0a1.3 1.3 0 1 0 -2.6 0',
  ]),
  'المرتجعات': NavGlyphShape(<String>[
    'M3 7.5h7.5a3 3 0 1 1 0 6H7M3 7.5 6 4.5M3 7.5l3 3',
  ]),
  'الخزنة': NavGlyphShape(<String>[
    'M2 5h12v7.5H2z',
    'M2 5l1-2h9v2M11 8.6h2',
  ]),
  'العملاء': NavGlyphShape(<String>[
    'M2 13c0-2.3 1.8-3.6 4-3.6S10 10.7 10 13',
    'M11 5.6a2 2 0 0 1 0 3.6M12.4 12.6c0-1.4-.7-2.3-1.8-2.8',
    'M3.8 5.4a2.2 2.2 0 1 0 4.4 0a2.2 2.2 0 1 0 -4.4 0',
  ]),
  'الموردون': NavGlyphShape(<String>[
    'M2 6h8v6H2zM10 8h2l2 2v2h-4z',
    'M3.4 12.4a1.2 1.2 0 1 0 2.4 0a1.2 1.2 0 1 0 -2.4 0',
    'M10.2 12.4a1.2 1.2 0 1 0 2.4 0a1.2 1.2 0 1 0 -2.4 0',
  ]),
  'الفريق': NavGlyphShape(<String>[
    'M2 13c0-2.1 1.6-3.3 3.6-3.3S9.2 10.9 9.2 13',
    'M11 13c0-1.7-.7-2.6-1.8-3',
    'M3.6 5.6a2 2 0 1 0 4 0a2 2 0 1 0 -4 0',
    'M9.3 6.4a1.7 1.7 0 1 0 3.4 0a1.7 1.7 0 1 0 -3.4 0',
  ]),
  'المحاسبة': NavGlyphShape(<String>[
    'M5.4 5.2h5.2M5.4 8h1.4M8 8h1.4M10.6 8H12M5.4 10.6h1.4M8 10.6h1.4M10.6 10.6H12',
    'M4.6 2h6.8a1.6 1.6 0 0 1 1.6 1.6v8.8a1.6 1.6 0 0 1 -1.6 1.6H4.6a1.6 1.6 0 0 1 -1.6 -1.6V8.8a1.6 1.6 0 0 1 -1.6 -1.6z',
  ]),
  'التقارير': NavGlyphShape(<String>[
    'M2.5 13V3M2.5 13h11M5 10.4l2.8-3 2.2 2 3-4',
  ]),
  'الإعدادات': NavGlyphShape(<String>[
    'M8 1.8v1.7M8 12.5v1.7M2.2 8h1.7M12.1 8h1.7M3.9 3.9l1.2 1.2M10.9 10.9l1.2 1.2M12.1 3.9l-1.2 1.2M5.1 10.9l-1.2 1.2',
    'M5.8 8a2.2 2.2 0 1 0 4.4 0a2.2 2.2 0 1 0 -4.4 0',
  ]),
  // مش في الموك أب: صندوق داخل بسهم، من نفس عائلة الـstroke.
  'طلبات توريد البضاعة': NavGlyphShape(<String>[
    'M2.5 9h11v4.5h-11z',
    'M8 1.8v6',
    'M5.6 5.2 8 7.6l2.4-2.4',
  ]),
};

/// لوجو الهيدر جوه مربّع أبيض.
const NavGlyphShape navGlyphLogo = NavGlyphShape(<String>[
  'M4 2.5h8v5H4zM3 9.5h10V13H3zM6 6h4',
]);

/// علامة إغلاق السايد بار.
const NavGlyphShape navGlyphClose = NavGlyphShape(<String>[
  'M4 4l8 8M12 4l-8 8',
]);

/// زرار المنيو في شريط التطبيق.
const NavGlyphShape navGlyphMenu = NavGlyphShape(<String>[
  'M2.5 4h11M2.5 8h11M2.5 12h11',
]);

/// جرس الإشعارات في شريط التطبيق.
const NavGlyphShape navGlyphBell = NavGlyphShape(<String>[
  'M3.6 11.2h8.8l-1-2.1V6.9a3.4 3.4 0 0 0-6.8 0v2.2z',
  'M6.4 13.2h3.2',
]);

/// أيقونة SVG بتترسم stroke بس. [size] هو طول الضلع بالبكسل.
class NavGlyph extends StatelessWidget {
  const NavGlyph({
    super.key,
    required this.shape,
    required this.color,
    required this.size,
    this.strokeWidth = 1.7,
  });

  final NavGlyphShape shape;
  final Color color;
  final double size;

  /// سُمك الخط بوحدات الـviewBox (16) مش بالبكسل — بيتحجّم مع [size].
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _NavGlyphPainter(
          shape: shape,
          color: color,
          strokeWidth: strokeWidth,
        ),
      ),
    );
  }
}

class _NavGlyphPainter extends CustomPainter {
  const _NavGlyphPainter({
    required this.shape,
    required this.color,
    required this.strokeWidth,
  });

  final NavGlyphShape shape;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;

    canvas.save();
    canvas.scale(size.width / 16.0);
    for (final String data in shape.paths) {
      canvas.drawPath(_cachedSvgPath(data), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NavGlyphPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.shape != shape;
}

/// المسارات ثابتة، فبتتحوّل لـ[Path] مرة واحدة وبتتخزّن.
final Map<String, Path> _svgPathCache = <String, Path>{};

Path _cachedSvgPath(String data) {
  final Path? cached = _svgPathCache[data];
  if (cached != null) return cached;
  final Path built = _buildSvgPath(data);
  _svgPathCache[data] = built;
  return built;
}

/// قارئ بسيط لصيغة مسارات SVG: أوامر M/L/H/V/C/S/A/Z (كبيرة وصغيرة).
///
/// كفاية للمسارات اللي في الموك أب: كل الأقواس فيها دواير (rx == ry)، فبنتعامل
/// معاها بـ[Path.arcToPoint] بدل تحويلها لكيرفات.
Path _buildSvgPath(String data) {
  final Path path = Path();
  final _SvgReader reader = _SvgReader(data);

  double curX = 0;
  double curY = 0;
  double startX = 0;
  double startY = 0;
  double? lastCtrlX;
  double? lastCtrlY;
  String? command;

  void lineTo(double x, double y) {
    path.lineTo(x, y);
    curX = x;
    curY = y;
    lastCtrlX = null;
    lastCtrlY = null;
  }

  while (!reader.done) {
    final String? next = reader.commandOrNull();
    if (next != null) {
      command = next;
    }
    if (command == null) break;

    final bool rel = command == command.toLowerCase();
    final String upper = command.toUpperCase();

    if (upper == 'Z') {
      path.close();
      curX = startX;
      curY = startY;
      lastCtrlX = null;
      lastCtrlY = null;
      command = null;
      continue;
    }

    final double originX = rel ? curX : 0;
    final double originY = rel ? curY : 0;

    switch (upper) {
      case 'M':
        final double x = reader.number() + originX;
        final double y = reader.number() + originY;
        path.moveTo(x, y);
        curX = x;
        curY = y;
        startX = x;
        startY = y;
        lastCtrlX = null;
        lastCtrlY = null;
        // الإحداثيات اللي بعد M خطوط مستقيمة.
        command = rel ? 'l' : 'L';
        break;
      case 'L':
        lineTo(reader.number() + originX, reader.number() + originY);
        break;
      case 'H':
        lineTo(reader.number() + originX, curY);
        break;
      case 'V':
        lineTo(curX, reader.number() + originY);
        break;
      case 'C':
        final double c1x = reader.number() + originX;
        final double c1y = reader.number() + originY;
        final double c2x = reader.number() + originX;
        final double c2y = reader.number() + originY;
        final double x = reader.number() + originX;
        final double y = reader.number() + originY;
        path.cubicTo(c1x, c1y, c2x, c2y, x, y);
        curX = x;
        curY = y;
        lastCtrlX = c2x;
        lastCtrlY = c2y;
        break;
      case 'S':
        final double c2x = reader.number() + originX;
        final double c2y = reader.number() + originY;
        final double x = reader.number() + originX;
        final double y = reader.number() + originY;
        final double c1x = lastCtrlX == null ? curX : 2 * curX - lastCtrlX!;
        final double c1y = lastCtrlY == null ? curY : 2 * curY - lastCtrlY!;
        path.cubicTo(c1x, c1y, c2x, c2y, x, y);
        curX = x;
        curY = y;
        lastCtrlX = c2x;
        lastCtrlY = c2y;
        break;
      case 'A':
        final double rx = reader.number();
        final double ry = reader.number();
        reader.number(); // دوران المحور: كل أقواس الموك أب مش دوّارة
        final bool largeArc = reader.number() != 0;
        final bool clockwise = reader.number() != 0;
        final double x = reader.number() + originX;
        final double y = reader.number() + originY;
        final double radius = rx == ry ? rx : (rx + ry) / 2;
        path.arcToPoint(
          Offset(x, y),
          radius: Radius.circular(radius),
          largeArc: largeArc,
          clockwise: clockwise,
        );
        curX = x;
        curY = y;
        lastCtrlX = null;
        lastCtrlY = null;
        break;
      default:
        return path;
    }
  }

  return path;
}

class _SvgReader {
  _SvgReader(this.source);

  final String source;
  int index = 0;

  bool get done {
    skipSeparators();
    return index >= source.length;
  }

  void skipSeparators() {
    while (index < source.length) {
      final String ch = source[index];
      if (ch == ' ' || ch == ',' || ch == '\n' || ch == '\t' || ch == '\r') {
        index++;
      } else {
        break;
      }
    }
  }

  String? commandOrNull() {
    skipSeparators();
    if (index >= source.length) return null;
    final String ch = source[index];
    if (!_isLetter(ch)) return null;
    index++;
    return ch;
  }

  double number() {
    skipSeparators();
    final int start = index;
    if (index < source.length && (source[index] == '-' || source[index] == '+')) {
      index++;
    }
    while (index < source.length && _isDigit(source.codeUnitAt(index))) {
      index++;
    }
    if (index < source.length && source[index] == '.') {
      index++;
      while (index < source.length && _isDigit(source.codeUnitAt(index))) {
        index++;
      }
    }
    if (index < source.length &&
        (source[index] == 'e' || source[index] == 'E')) {
      index++;
      if (index < source.length &&
          (source[index] == '-' || source[index] == '+')) {
        index++;
      }
      while (index < source.length && _isDigit(source.codeUnitAt(index))) {
        index++;
      }
    }
    if (index == start) {
      throw FormatException('مسار SVG فيه رقم غير متوقع', source, index);
    }
    return double.parse(source.substring(start, index));
  }

  static bool _isDigit(int c) => c >= 48 && c <= 57;

  static bool _isLetter(String ch) {
    final int c = ch.codeUnitAt(0);
    return (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
  }
}
