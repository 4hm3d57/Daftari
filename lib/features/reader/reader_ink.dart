import 'package:drift/drift.dart' show Value;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:perfect_freehand/perfect_freehand.dart';

import '../../data/db/database.dart';
import 'ink_utils.dart';

/// Gesture-recognizer that only accepts stylus/mouse drags, so it claims the
/// arena for pen input (blocking viewer pan) while leaving touch to the
/// InteractiveViewer — finger pans, pen draws.
class _InkPanRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.stylus ||
        event.kind == PointerDeviceKind.mouse) {
      super.addAllowedPointer(event);
    }
  }
}

/// Overlay that records pen strokes / eraser swipes on top of [PdfViewer].
///
/// Committed strokes are persisted by the parent via [onCommit]; the layer
/// only paints the live stroke + cursor.
class ReaderInkLayer extends StatefulWidget {
  const ReaderInkLayer({
    super.key,
    required this.controller,
    required this.bookId,
    required this.tool,
    required this.eraser,
    required this.color,
    required this.width,
    required this.strokesForBook,
    required this.onCommit,
    required this.onErase,
  });

  final PdfViewerController controller;
  final int bookId;
  final InkTool tool;
  final bool eraser;
  final Color color;
  final double width;

  /// Current committed strokes (for eraser hit-testing).
  final List<InkStroke> Function() strokesForBook;

  /// Called with one companion per contiguous page run of a finished stroke.
  final void Function(List<InkStrokesCompanion> strokes) onCommit;

  /// Called with all strokes erased during one eraser gesture.
  final void Function(List<InkStroke> erased) onErase;

  @override
  State<ReaderInkLayer> createState() => _ReaderInkLayerState();
}

class _ReaderInkLayerState extends State<ReaderInkLayer> {
  static const _eraserRadiusView = 20.0;

  /// Active pointer id (only one stroke at a time).
  int? _activePointer;
  bool _activeIsEraser = false;

  /// Live stroke, viewer coords (for painting) — kept parallel to [_samples].
  final List<PointVector> _livePoints = [];

  /// (page, x, y, pressure) in PDF page coords — for committing.
  final List<({int page, double x, double y, double p})> _samples = [];

  /// Strokes erased during the current eraser gesture.
  final Map<int, InkStroke> _pendingErased = {};

  /// Stroke width in view px, captured at stroke start.
  double _liveWidth = 8;

  Offset? _hover;

  bool _isInkPointer(PointerEvent e) =>
      e.kind == PointerDeviceKind.stylus ||
      (e.kind == PointerDeviceKind.mouse &&
          (e.buttons & kPrimaryButton) != 0) ||
      (e.kind == PointerDeviceKind.mouse && e is PointerDownEvent);

  bool _eraserFor(PointerEvent e) =>
      widget.eraser || (e.buttons & kSecondaryButton) != 0;

  /// Rendered scale: view px per PDF page unit for [page].
  double _scaleFor(int page) {
    if (!widget.controller.isReady) return 1;
    final rect = widget.controller.layout.pageLayouts[page - 1];
    final p = widget.controller.document.pages[page - 1];
    return rect.width * widget.controller.currentZoom / p.width;
  }

  void _onPointerDown(PointerDownEvent e) {
    if (_activePointer != null) return;
    final hit = widget.controller.getPdfPageHitTestResult(e.localPosition,
        useDocumentLayoutCoordinates: false);
    if (hit == null) return; // started off-page
    _activePointer = e.pointer;
    _activeIsEraser = _eraserFor(e);
    _pendingErased.clear();
    if (_activeIsEraser) {
      _eraseAt(e.localPosition);
    } else {
      _livePoints
        ..clear()
        ..add(PointVector(e.localPosition.dx, e.localPosition.dy, e.pressure));
      _samples
        ..clear()
        ..add((
          page: hit.page.pageNumber,
          x: hit.offset.x,
          y: hit.offset.y,
          p: e.pressure,
        ));
      _liveWidth = widget.width * _scaleFor(hit.page.pageNumber);
    }
    setState(() {});
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (e.pointer == _activePointer) {
      if (_activeIsEraser) {
        _eraseAt(e.localPosition);
      } else {
        _livePoints.add(
            PointVector(e.localPosition.dx, e.localPosition.dy, e.pressure));
        final hit = widget.controller.getPdfPageHitTestResult(e.localPosition,
            useDocumentLayoutCoordinates: false);
        if (hit != null) {
          _samples.add((
            page: hit.page.pageNumber,
            x: hit.offset.x,
            y: hit.offset.y,
            p: e.pressure,
          ));
        }
      }
      setState(() {});
    } else if (e.kind == PointerDeviceKind.stylus) {
      setState(() => _hover = e.localPosition);
    }
  }

  void _onPointerHover(PointerHoverEvent e) {
    if (e.kind == PointerDeviceKind.stylus ||
        e.kind == PointerDeviceKind.mouse) {
      setState(() => _hover = e.localPosition);
    }
  }

  void _onPointerUp(PointerEvent e) {
    if (e.pointer != _activePointer) return;
    _finish();
  }

  void _finish() {
    _activePointer = null;
    if (_activeIsEraser) {
      final erased = _pendingErased.values.toList();
      if (erased.isNotEmpty) widget.onErase(erased);
      _pendingErased.clear();
    } else if (_samples.isNotEmpty) {
      widget.onCommit(_buildCompanions());
    }
    _samples.clear();
    _livePoints.clear();
    setState(() {});
  }

  /// Split the stroke into one companion per contiguous page run.
  List<InkStrokesCompanion> _buildCompanions() {
    final out = <InkStrokesCompanion>[];
    final now = DateTime.now().millisecondsSinceEpoch;
    var run = <InkPoint>[];
    var runPage = -1;
    void flush() {
      if (run.isEmpty) return;
      out.add(InkStrokesCompanion(
        bookId: Value(widget.bookId),
        page: Value(runPage),
        tool: Value(widget.tool.name),
        color: Value(widget.color.toARGB32()),
        width: Value(widget.width),
        pointsJson: Value(encodeInkPoints(run)),
        createdAt: Value(now),
      ));
      run = [];
    }

    for (final s in _samples) {
      if (s.page != runPage) {
        flush();
        runPage = s.page;
      }
      run.add((x: s.x, y: s.y, pressure: s.p));
    }
    flush();
    return out;
  }

  void _eraseAt(Offset viewPos) {
    final hit = widget.controller.getPdfPageHitTestResult(viewPos,
        useDocumentLayoutCoordinates: false);
    if (hit == null) return;
    final scale = _scaleFor(hit.page.pageNumber);
    if (scale <= 0) return;
    final radius = _eraserRadiusView / scale;
    for (final s in widget.strokesForBook()) {
      if (s.page != hit.page.pageNumber || _pendingErased.containsKey(s.id)) {
        continue;
      }
      final pts = decodeInkPoints(s.pointsJson);
      final reach = radius + s.width / 2;
      if (strokeHitsPoint(pts, hit.offset.x, hit.offset.y, reach)) {
        _pendingErased[s.id] = s;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: {
        _InkPanRecognizer:
            GestureRecognizerFactoryWithHandlers<_InkPanRecognizer>(
          () => _InkPanRecognizer(),
          (_) {},
        ),
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          if (_isInkPointer(e)) _onPointerDown(e);
        },
        onPointerMove: (e) {
          if (e.pointer == _activePointer ||
              e.kind == PointerDeviceKind.stylus) {
            _onPointerMove(e);
          }
        },
        onPointerHover: _onPointerHover,
        onPointerUp: _onPointerUp,
        onPointerCancel: _onPointerUp,
        onPointerPanZoomEnd: _onPointerUp,
        child: IgnorePointer(
          child: CustomPaint(
            painter: LiveInkPainter(
              points: _livePoints,
              tool: widget.tool,
              color: widget.color,
              width: _liveWidth,
              hoverPos: _activePointer == null ? _hover : null,
              hoverRadius:
                  widget.width * 0.5 * (_scaleFor(_pageOf(_hover)) ),
              eraserMode: widget.eraser,
              eraserRadius: _eraserRadiusView,
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }

  int _pageOf(Offset? pos) {
    if (pos == null || !widget.controller.isReady) return 1;
    final hit = widget.controller
        .getPdfPageHitTestResult(pos, useDocumentLayoutCoordinates: false);
    return hit?.page.pageNumber ?? widget.controller.pageNumber ?? 1;
  }
}

/// Compact floating toolbar for ink mode.
class InkToolbar extends StatelessWidget {
  const InkToolbar({
    super.key,
    required this.tool,
    required this.eraser,
    required this.color,
    required this.width,
    required this.canUndo,
    required this.canRedo,
    required this.onChanged,
    required this.onUndo,
    required this.onRedo,
    required this.onClose,
  });

  final InkTool tool;
  final bool eraser;
  final Color color;
  final double width;
  final bool canUndo;
  final bool canRedo;

  /// Any of (tool, eraser, color, width) may be null = keep current.
  final void Function({
    InkTool? tool,
    bool? eraser,
    Color? color,
    double? width,
  }) onChanged;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 6,
      color: cs.surfaceContainerHigh.withValues(alpha: 0.97),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _toolBtn(context, InkTool.pen, Icons.gesture, 'Pen'),
              _toolBtn(context, InkTool.marker, Icons.brush, 'Marker'),
              _toolBtn(context, InkTool.highlighter, Icons.highlight, 'Highlighter'),
              _toolBtn(context, null, Icons.cleaning_services, 'Eraser',
                  eraser: true),
              const VerticalDivider(width: 16),
              for (final c in inkColors)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    onTap: () =>
                        onChanged(color: Color(c), eraser: false),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: color.toARGB32() == c && !eraser
                              ? cs.primary
                              : cs.outlineVariant,
                          width: color.toARGB32() == c && !eraser ? 2.5 : 1,
                        ),
                      ),
                    ),
                  ),
                ),
              const VerticalDivider(width: 16),
              for (final w in inkWidths)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    onTap: () => onChanged(width: w),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      child: Container(
                        width: w.clamp(3.0, 14.0),
                        height: w.clamp(3.0, 14.0),
                        decoration: BoxDecoration(
                          color: width == w ? cs.primary : cs.outline,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ),
              const VerticalDivider(width: 16),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.undo),
                tooltip: 'Undo',
                onPressed: canUndo ? onUndo : null,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.redo),
                tooltip: 'Redo',
                onPressed: canRedo ? onRedo : null,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close),
                tooltip: 'Exit pen mode',
                onPressed: onClose,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolBtn(BuildContext context, InkTool? t, IconData icon,
      String tooltip,
      {bool eraser = false}) {
    final selected =
        eraser ? this.eraser : (!this.eraser && tool == t);
    final cs = Theme.of(context).colorScheme;
    return IconButton(
      visualDensity: VisualDensity.compact,
      tooltip: tooltip,
      style: IconButton.styleFrom(
        backgroundColor:
            selected ? cs.primaryContainer : Colors.transparent,
        foregroundColor:
            selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
      ),
      icon: Icon(icon),
      onPressed: () => onChanged(
        eraser: eraser,
        tool: eraser ? null : t,
      ),
    );
  }
}
