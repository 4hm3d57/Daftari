import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:perfect_freehand/perfect_freehand.dart';

/// Pen/stylus drawing tools. `eraser` is a mode, not a paint style.
enum InkTool { pen, marker, highlighter }

const inkColors = <int>[
  0xFF212121, // black
  0xFFE53935, // red
  0xFF1E88E5, // blue
  0xFF43A047, // green
  0xFF8E24AA, // purple
  0xFFFFB300, // amber
  0xFFFFFFFF, // white (for dark pages)
];

const inkWidths = <double>[3, 6, 10, 16];

/// One ink sample in PDF page coordinates (bottom-left origin).
typedef InkPoint = ({double x, double y, double pressure});

String encodeInkPoints(List<InkPoint> pts) => jsonEncode([
      for (final p in pts) [p.x, p.y, p.pressure]
    ]);

List<InkPoint> decodeInkPoints(String json) {
  try {
    final list = jsonDecode(json) as List;
    return [
      for (final e in list)
        (
          x: (e[0] as num).toDouble(),
          y: (e[1] as num).toDouble(),
          pressure: (e.length > 2 ? (e[2] as num).toDouble() : 0.5)
              .clamp(0.0, 1.0),
        ),
    ];
  } catch (_) {
    return const [];
  }
}

/// perfect_freehand options per tool. [size] is the stroke diameter in the
/// same coordinate units as the input points.
StrokeOptions _options(InkTool tool, double size, {required bool isComplete}) {
  switch (tool) {
    case InkTool.pen:
      return StrokeOptions(
        size: size,
        thinning: 0.7,
        smoothing: 0.5,
        streamline: 0.5,
        simulatePressure: false,
        isComplete: isComplete,
      );
    case InkTool.marker:
      return StrokeOptions(
        size: size,
        thinning: 0.3,
        smoothing: 0.6,
        streamline: 0.6,
        simulatePressure: false,
        isComplete: isComplete,
      );
    case InkTool.highlighter:
      return StrokeOptions(
        size: size * 2.6,
        thinning: 0.0,
        smoothing: 0.4,
        streamline: 0.6,
        simulatePressure: false,
        isComplete: isComplete,
      );
  }
}

/// Build the outline path of a stroke whose points are already in the target
/// coordinate space. [size] is the diameter in that space.
Path inkStrokePath(List<PointVector> points, InkTool tool, double size,
    {bool isComplete = true}) {
  if (points.isEmpty) return Path();
  if (points.length < 2) {
    final p = points.first;
    return Path()
      ..addOval(Rect.fromCircle(center: p, radius: size / 2));
  }
  final outline =
      getStroke(points, options: _options(tool, size, isComplete: isComplete));
  if (outline.isEmpty) return Path();
  final path = Path()..moveTo(outline.first.dx, outline.first.dy);
  for (var i = 1; i < outline.length; i++) {
    path.lineTo(outline[i].dx, outline[i].dy);
  }
  return path..close();
}

Paint inkPaint(InkTool tool, Color color) {
  switch (tool) {
    case InkTool.highlighter:
      return Paint()
        ..color = color.withValues(alpha: 0.45)
        ..blendMode = BlendMode.multiply
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
    case InkTool.marker:
      return Paint()
        ..color = color.withValues(alpha: 0.85)
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
    case InkTool.pen:
      return Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
  }
}

/// Paints committed ink strokes for a single page. Children of
/// `pageOverlaysBuilder` are page-local, so [pageRect]'s origin is unused —
/// only its size matters (rendered page size vs [PdfPage] size).
class CommittedInkPainter extends CustomPainter {
  CommittedInkPainter({
    required this.strokes,
    required this.page,
    required this.pageRect,
  });

  /// (tool, color, width, points in PDF page coords)
  final List<(InkTool, Color, double, List<InkPoint>)> strokes;
  final PdfPage page;
  final Rect pageRect;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = pageRect.width / page.width;
    final sy = pageRect.height / page.height;
    for (final (tool, color, width, pts) in strokes) {
      if (pts.isEmpty) continue;
      final local = [
        for (final p in pts)
          PointVector(p.x * sx, (page.height - p.y) * sy, p.pressure),
      ];
      final path = inkStrokePath(local, tool, width * sx);
      canvas.drawPath(path, inkPaint(tool, color));
    }
  }

  @override
  bool shouldRepaint(CommittedInkPainter old) =>
      old.strokes != strokes || old.pageRect != pageRect;
}

/// Paints the in-progress stroke plus the pen/eraser cursor, in viewer
/// (widget-local) coordinates.
class LiveInkPainter extends CustomPainter {
  LiveInkPainter({
    required this.points,
    required this.tool,
    required this.color,
    required this.width,
    this.hoverPos,
    this.hoverRadius = 0,
    this.eraserMode = false,
    this.eraserRadius = 20,
  });

  /// Current stroke points in viewer coords.
  final List<PointVector> points;
  final InkTool tool;
  final Color color;
  final double width;
  final Offset? hoverPos;
  final double hoverRadius;
  final bool eraserMode;
  final double eraserRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isNotEmpty && !eraserMode) {
      canvas.drawPath(
        inkStrokePath(points, tool, width, isComplete: false),
        inkPaint(tool, color),
      );
    }
    final h = hoverPos;
    if (h != null) {
      if (eraserMode) {
        canvas.drawCircle(
          h,
          eraserRadius,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.25)
            ..style = PaintingStyle.fill,
        );
        canvas.drawCircle(
          h,
          eraserRadius,
          Paint()
            ..color = Colors.grey.shade600
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      } else {
        canvas.drawCircle(
          h,
          math.max(1.5, hoverRadius),
          Paint()
            ..color = color.withValues(alpha: 0.8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
    }
  }

  @override
  bool shouldRepaint(LiveInkPainter old) =>
      old.points != points ||
      old.hoverPos != hoverPos ||
      old.eraserMode != eraserMode ||
      old.tool != tool ||
      old.color != color ||
      old.width != width;
}

/// Minimum page-coordinate distance from [p] to any stroke point under
/// `radius` (both in page units). Used for stroke-erase hit testing.
bool strokeHitsPoint(List<InkPoint> pts, double x, double y, double radius) {
  final r2 = radius * radius;
  for (final p in pts) {
    final dx = p.x - x;
    final dy = p.y - y;
    if (dx * dx + dy * dy <= r2) return true;
  }
  return false;
}
