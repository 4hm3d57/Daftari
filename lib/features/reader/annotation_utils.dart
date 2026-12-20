import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

enum AnnotationType { highlight, underline, strikeout, squiggly, note }

const annotationColors = <int>[
  0xFFFFF176, // yellow
  0xFF81C784, // green
  0xFF64B5F6, // blue
  0xFFF48FB1, // pink
  0xFFFF8A65, // orange
  0xFFBA68C8, // purple
];

/// Group the character rects of a text range into one rect per line.
List<PdfRect> rectsFromRange(PdfPageTextRange range) {
  final rects = <PdfRect>[];
  PdfRect? cur;
  for (var i = range.start; i < range.end; i++) {
    final r = range.pageText.charRects[i];
    if (r.isEmpty) continue;
    if (cur == null) {
      cur = r;
    } else if ((r.top - cur.top).abs() < 1.5 &&
        (r.bottom - cur.bottom).abs() < 1.5) {
      cur = cur.merge(r);
    } else {
      rects.add(cur);
      cur = r;
    }
  }
  if (cur != null) rects.add(cur);
  return rects;
}

/// Serialize page-coordinate rects to JSON: `[[l,t,r,b], ...]`.
String encodeRects(List<PdfRect> rects) => jsonEncode([
      for (final r in rects) [r.left, r.top, r.right, r.bottom]
    ]);

List<PdfRect> decodeRects(String json) {
  try {
    final list = jsonDecode(json) as List;
    return [
      for (final e in list)
        PdfRect(
          (e[0] as num).toDouble(),
          (e[1] as num).toDouble(),
          (e[2] as num).toDouble(),
          (e[3] as num).toDouble(),
        ),
    ];
  } catch (_) {
    return const [];
  }
}

/// Map a PDF page-coordinate rect (origin bottom-left, y up) into the
/// viewer-space [pageRect] (origin top-left, y down). Assumes no rotation.
Rect pdfRectToViewer(PdfRect r, Rect pageRect, PdfPage page) {
  final sx = pageRect.width / page.width;
  final sy = pageRect.height / page.height;
  return Rect.fromLTRB(
    pageRect.left + r.left * sx,
    pageRect.top + (page.height - r.top) * sy,
    pageRect.left + r.right * sx,
    pageRect.top + (page.height - r.bottom) * sy,
  );
}

/// Paints markup annotations for a single page, in page-local coordinates.
class AnnotationPainter extends CustomPainter {
  AnnotationPainter({required this.entries, required this.page, required this.pageRect});

  /// (type, color, rects in page coords)
  final List<(AnnotationType, Color, List<PdfRect>)> entries;
  final PdfPage page;
  final Rect pageRect;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (type, color, rects) in entries) {
      for (final r in rects) {
        final vr = pdfRectToViewer(r, Rect.fromLTWH(0, 0, pageRect.width, pageRect.height), page);
        switch (type) {
          case AnnotationType.highlight:
            canvas.drawRect(
              vr.inflate(0.5),
              Paint()..color = color.withValues(alpha: 0.38),
            );
          case AnnotationType.underline:
            canvas.drawLine(
              vr.bottomLeft,
              vr.bottomRight,
              Paint()
                ..color = color
                ..strokeWidth = math.max(1.2, vr.height * 0.08),
            );
          case AnnotationType.strikeout:
            canvas.drawLine(
              Offset(vr.left, vr.center.dy),
              Offset(vr.right, vr.center.dy),
              Paint()
                ..color = color
                ..strokeWidth = math.max(1.2, vr.height * 0.08),
            );
          case AnnotationType.squiggly:
            _squiggle(canvas, vr, color);
          case AnnotationType.note:
            _note(canvas, vr, color);
        }
      }
    }
  }

  void _squiggle(Canvas canvas, Rect r, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, r.height * 0.06);
    final path = Path()..moveTo(r.left, r.bottom);
    const wave = 4.0;
    var x = r.left;
    var up = true;
    while (x < r.right) {
      path.lineTo(math.min(x + wave / 2, r.right), up ? r.bottom - wave / 2 : r.bottom);
      x += wave / 2;
      up = !up;
    }
    canvas.drawPath(path, paint);
  }

  void _note(Canvas canvas, Rect r, Color color) {
    final rect = Rect.fromLTWH(r.right, r.top - 12, 14, 14);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(3)),
      Paint()..color = color,
    );
    canvas.drawRect(
      Rect.fromLTWH(rect.left + 3, rect.top + 3, rect.width - 6, 2),
      Paint()..color = Colors.white,
    );
    canvas.drawRect(
      Rect.fromLTWH(rect.left + 3, rect.top + 7, rect.width - 6, 2),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(AnnotationPainter old) =>
      old.entries != entries || old.pageRect != pageRect;
}
