import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../data/db/database.dart';
import '../../data/db/database_provider.dart';
import '../../data/settings/app_settings.dart';
import 'annotation_utils.dart';
import 'reader_chrome.dart';
import 'reader_config.dart';
import 'reader_layouts.dart';
import 'reader_menu.dart';
import 'reader_panels.dart';
import 'reader_providers.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.bookId});

  final int bookId;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  final _controller = PdfViewerController();
  late final PdfTextSearcher _searcher;
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();

  PdfDocument? _doc;
  List<PdfOutlineNode>? _outline;
  bool _hasTextSelection = false;

  int _currentPage = 1;
  int _dragStartPage = 1;
  bool _chromeVisible = false;
  bool _searching = false;
  int _lastAnnotColor = 0xFFFFF176;
  double? _brightness;
  Timer? _progressDebounce;

  ReaderConfig get _config =>
      ref.read(readerConfigProvider(widget.bookId)) ?? const ReaderConfig();

  @override
  void initState() {
    super.initState();
    _searcher = PdfTextSearcher(_controller)..addListener(_onSearchChanged);
  }

  void _applyConfigSideEffects(ReaderConfig cfg) {
    if (cfg.keepScreenOn) {
      WakelockPlus.enable();
    } else {
      WakelockPlus.disable();
    }
    if (cfg.brightnessOverride != null) {
      _setBrightness(cfg.brightnessOverride!);
    }
  }

  Future<void> _setBrightness(double v) async {
    try {
      await ScreenBrightness.instance.setApplicationScreenBrightness(v);
      _brightness = v;
    } catch (_) {/* unsupported platform */}
  }

  @override
  void dispose() {
    _progressDebounce?.cancel();
    _searcher.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    WakelockPlus.disable();
    if (_config.brightnessOverride != null) {
      ScreenBrightness.instance
          .resetApplicationScreenBrightness()
          .catchError((_) {});
    }
    super.dispose();
  }

  // ---------- fit / zoom ----------

  /// The zoom level that implements the current [PageFit] for [rect].
  double _restZoom(Rect rect) {
    switch (_config.pageFit) {
      case PageFit.fitPage:
        return _controller.alternativeFitScale ?? _controller.coverScale;
      case PageFit.fitWidth:
        final margin = _controller.params.margin;
        return _controller.viewSize.width / (rect.width + margin * 2);
      case PageFit.fill:
        // coverScale = fill: fit-height for horizontal strips, fit-width for
        // vertical stacks.
        return _controller.coverScale;
    }
  }

  Rect _pageRect(int page) => _controller.layout.pageLayouts[page - 1];

  /// Navigate to [page] honoring the current [PageFit].
  /// `controller.goToPage` always zooms out to fit the whole page, which breaks
  /// fill/fit-width modes — for those we drive `goToPosition` ourselves.
  void _navToPage(int page, {Duration duration = const Duration(milliseconds: 200)}) {
    if (!_controller.isReady) return;
    final p = page.clamp(1, _controller.pageCount);
    if (_config.pageFit == PageFit.fitPage) {
      _controller.goToPage(pageNumber: p, duration: duration);
      return;
    }
    final rect = _pageRect(p);
    final view = _controller.viewSize;
    final zoom = _restZoom(rect);
    final Offset pos;
    if (_config.mode.isHorizontal) {
      if (_config.pageFit == PageFit.fill) {
        // Page fills the view height; center it horizontally (it may overflow
        // the width, which is the intended "cover" behavior).
        pos = Offset(rect.center.dx - view.width / (2 * zoom), 0);
      } else {
        // fitWidth: page fills width, centered vertically.
        final margin = _controller.params.margin;
        pos = Offset(
          rect.left - margin,
          rect.top - (view.height - rect.height * zoom) / (2 * zoom),
        );
      }
    } else {
      // Vertical layouts: fill == fit-width; jump to the page top, centered.
      pos = Offset(
        rect.center.dx - view.width / (2 * zoom),
        rect.top - _controller.params.margin,
      );
    }
    _controller.goToPosition(documentOffset: pos, zoom: zoom, duration: duration);
  }

  // ---------- viewer params ----------

  PdfViewerParams _buildParams() {
    final cfg = _config;
    return PdfViewerParams(
      margin: cfg.mode.isContinuous ? 4 : 8,
      backgroundColor: switch (cfg.background) {
        ReaderBackground.white => Colors.white,
        ReaderBackground.black => Colors.black,
        ReaderBackground.gray => const Color(0xFF4A4A4A),
        ReaderBackground.sepia => const Color(0xFFF5E9D3),
      },
      layoutPages: (pages, params) => buildLayout(pages, params, cfg),
      onPageChanged: _onPageChanged,
      onGeneralTap: _onGeneralTap,
      onInteractionStart: (_) =>
          _dragStartPage = _controller.pageNumber ?? _currentPage,
      onInteractionEnd: _onInteractionEnd,
      onViewerReady: (doc, _) {
        setState(() => _doc = doc);
        // The built-in initial goToPage zooms out to fit the whole page;
        // re-navigate so fill/fit-width modes open correctly.
        _navToPage(_controller.pageNumber ?? _currentPage,
            duration: Duration.zero);
      },
      pageOverlaysBuilder: _pageOverlays,
      customizeContextMenuItems: _customizeContextMenu,
      pageImageColorFilter: _colorFilter(cfg),
      textSelectionParams:
          PdfTextSelectionParams(onTextSelectionChange: _onTextSelectionChange),
      linkHandlerParams: PdfLinkHandlerParams(onLinkTap: _onLinkTap),
      keyHandlerParams: const PdfViewerKeyHandlerParams(autofocus: true),
      onKey: _onKey,
      matchTextColor: Colors.orange.withValues(alpha: 0.45),
      activeMatchTextColor: Colors.red.withValues(alpha: 0.55),
    );
  }

  ColorFilter? _colorFilter(ReaderConfig cfg) {
    if (cfg.invertColors && cfg.grayscale) {
      return ColorFilter.matrix(_multiplyColorMatrix(_invert, _gray));
    }
    if (cfg.invertColors) {
      return const ColorFilter.matrix(_invert);
    }
    if (cfg.grayscale) {
      return const ColorFilter.matrix(_gray);
    }
    return null;
  }

  /// Compose two 4x5 color matrices: applying [b] first, then [a].
  static List<double> _multiplyColorMatrix(List<double> a, List<double> b) {
    final m = List<double>.filled(20, 0);
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 4; c++) {
        for (var k = 0; k < 4; k++) {
          m[r * 5 + c] += a[r * 5 + k] * b[k * 5 + c];
        }
      }
      m[r * 5 + 4] = a[r * 5 + 4] +
          a[r * 5 + 0] * b[4] +
          a[r * 5 + 1] * b[9] +
          a[r * 5 + 2] * b[14] +
          a[r * 5 + 3] * b[19];
    }
    return m;
  }

  static const _invert = <double>[
    -1, 0, 0, 0, 255,
    0, -1, 0, 0, 255,
    0, 0, -1, 0, 255,
    0, 0, 0, 1, 0,
  ];
  static const _gray = <double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ];

  // ---------- navigation ----------

  void _onPageChanged(int? page) {
    if (page == null || page == _currentPage) return;
    setState(() => _currentPage = page);
    _progressDebounce?.cancel();
    _progressDebounce = Timer(const Duration(milliseconds: 400), () {
      ref.read(databaseProvider).updateProgress(
            widget.bookId,
            page,
            _controller.isReady ? _controller.pageCount : 0,
          );
    });
  }

  int _dirMultiplier() => _config.mode == ReadingMode.pagedRtl ? -1 : 1;

  void _pageForward() => _navToPage(_currentPage + 1 * _dirMultiplier());

  void _pageBack() => _navToPage(_currentPage - 1 * _dirMultiplier());

  /// ViewPager-style paging: a fling moves exactly one page from the
  /// page the drag started on; a slow release snaps to the most-visible page.
  /// If the page still has cropped content in the fling direction (fill mode),
  /// the first fling pans to the page edge; the next one turns the page.
  /// Runs post-frame because pdfrx starts its own fling inertia right after
  /// this callback — we kill it, then drive the transition ourselves.
  void _onInteractionEnd(ScaleEndDetails details) {
    if (_config.mode.isContinuous || !_controller.isReady) return;
    final rest = _restZoom(_pageRect(_currentPage));
    if (_controller.currentZoom > rest * 1.05) return; // zoomed: free pan
    final v = details.velocity.pixelsPerSecond;
    final horizontal = _config.mode.isHorizontal;
    final axisVelocity = horizontal ? v.dx : v.dy;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_controller.isReady) return;
      _controller.stopInteractiveViewerAnimation();
      if (axisVelocity.abs() >= 400) {
        // LTR/vertical: negative velocity reveals content after the page.
        var dir = axisVelocity < 0 ? 1 : -1;
        if (_config.mode == ReadingMode.pagedRtl) dir = -dir;
        if (_panWithinPage(dir)) return; // cropped page: pan to edge first
        _navToPage(_dragStartPage + dir,
            duration: const Duration(milliseconds: 200));
      } else {
        _navToPage(_controller.pageNumber ?? _dragStartPage,
            duration: const Duration(milliseconds: 200));
      }
    });
  }

  /// If the most-visible page still has content in the scroll direction
  /// ([dir] > 0 = toward next), animate the viewport to that page edge and
  /// return true. Otherwise return false → caller should turn the page.
  bool _panWithinPage(int dir) {
    final page = _controller.pageNumber ?? _currentPage;
    final rect = _pageRect(page);
    final vis = _controller.visibleRect;
    const eps = 2.0;
    if (_config.mode.isHorizontal) {
      if (dir > 0 && vis.right < rect.right - eps) {
        _panTo(Offset(rect.right - vis.width, vis.top));
        return true;
      }
      if (dir < 0 && vis.left > rect.left + eps) {
        _panTo(Offset(rect.left, vis.top));
        return true;
      }
    } else {
      if (dir > 0 && vis.bottom < rect.bottom - eps) {
        _panTo(Offset(vis.left, rect.bottom - vis.height));
        return true;
      }
      if (dir < 0 && vis.top > rect.top + eps) {
        _panTo(Offset(vis.left, rect.top));
        return true;
      }
    }
    return false;
  }

  void _panTo(Offset documentOffset) => _controller.goToPosition(
        documentOffset: documentOffset,
        zoom: _controller.currentZoom,
        duration: const Duration(milliseconds: 150),
      );

  bool _onGeneralTap(
    BuildContext context,
    PdfViewerController controller,
    PdfViewerGeneralTapHandlerDetails details,
  ) {
    if (details.type != PdfViewerGeneralTapType.tap) return false;
    if (details.tapOn == PdfViewerPart.selectedText) return false;

    // A tap anywhere while a selection is active just dismisses it —
    // don't let it fall through to the page-turn zones.
    if (_hasTextSelection) {
      _controller.textSelectionDelegate.clearTextSelection();
      return true;
    }

    // Annotation tap?
    final annots = ref.read(annotationsProvider(widget.bookId)).value;
    if (annots != null && annots.isNotEmpty) {
      final hit = controller.getPdfPageHitTestResult(details.localPosition,
          useDocumentLayoutCoordinates: false);
      if (hit != null) {
        for (final a in annots.where((a) => a.page == hit.page.pageNumber)) {
          for (final r in decodeRects(a.rectsJson)) {
            if (r.containsPoint(hit.offset, margin: 6)) {
              _openAnnotationEditor(a);
              return true;
            }
          }
        }
      }
    }

    final width = context.size?.width ?? 0;
    if (width <= 0) return false;
    final dx = details.localPosition.dx;
    final navLayout = ref.read(settingsProvider).navLayoutIndex;

    if (navLayout == 1) {
      // kindle-ish: top 25% + left 25% = back; right/bottom = forward.
      final dy = details.localPosition.dy;
      final height = context.size?.height ?? 0;
      if (dy < height * 0.25) {
        _toggleChrome();
        return true;
      }
      if (dx < width * 0.25) {
        _pageBack();
      } else {
        _pageForward();
      }
      return true;
    }

    if (dx < width * 0.33) {
      _pageBack();
    } else if (dx > width * 0.67) {
      _pageForward();
    } else {
      _toggleChrome();
    }
    return true;
  }

  void _onTextSelectionChange(PdfTextSelection selection) {
    _hasTextSelection = selection.hasSelectedText;
  }

  void _toggleChrome() => setState(() => _chromeVisible = !_chromeVisible);

  void _onLinkTap(PdfLink link) {
    if (link.dest != null) {
      _controller.goToDest(link.dest);
    } else if (link.url != null) {
      launchUrl(link.url!, mode: LaunchMode.externalApplication);
    }
  }

  // ---------- keyboard ----------

  bool? _onKey(
      PdfViewerKeyHandlerParams params, LogicalKeyboardKey key, bool isReal) {
    if (!isReal) return false;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    if (ctrl && key == LogicalKeyboardKey.keyF) {
      _openSearch();
      return true;
    }
    if (ctrl && key == LogicalKeyboardKey.keyB) {
      _toggleBookmark();
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_searching) {
        setState(() => _searching = false);
        _searcher.resetTextSearch();
        return true;
      }
      if (_chromeVisible) {
        _toggleChrome();
        return true;
      }
    }
    switch (key) {
      case LogicalKeyboardKey.arrowLeft:
        _config.mode == ReadingMode.pagedRtl ? _pageForward() : _pageBack();
        return true;
      case LogicalKeyboardKey.arrowRight:
        _config.mode == ReadingMode.pagedRtl ? _pageBack() : _pageForward();
        return true;
      case LogicalKeyboardKey.arrowUp:
      case LogicalKeyboardKey.pageUp:
        _pageBack();
        return true;
      case LogicalKeyboardKey.arrowDown:
      case LogicalKeyboardKey.pageDown:
      case LogicalKeyboardKey.space:
        _pageForward();
        return true;
      case LogicalKeyboardKey.home:
        _navToPage(1);
        return true;
      case LogicalKeyboardKey.end:
        if (_controller.isReady) _navToPage(_controller.pageCount);
        return true;
      case LogicalKeyboardKey.equal:
      case LogicalKeyboardKey.numpadAdd:
        _controller.zoomUp();
        return true;
      case LogicalKeyboardKey.minus:
      case LogicalKeyboardKey.numpadSubtract:
        _controller.zoomDown();
        return true;
    }
    return false;
  }

  // ---------- search ----------

  void _onSearchChanged() => setState(() {});

  void _openSearch() {
    setState(() {
      _searching = true;
      _chromeVisible = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _searchFocus.requestFocus());
  }

  // ---------- annotations ----------

  List<Widget> _pageOverlays(
      BuildContext context, Rect pageRect, PdfPage page) {
    final annots = ref
            .watch(annotationsProvider(widget.bookId))
            .value
            ?.where((a) => a.page == page.pageNumber)
            .toList() ??
        const [];
    if (annots.isEmpty) return const [];
    // pdfrx places the returned widgets inside a Stack already positioned and
    // sized to the page rect, so children are in page-local coordinates.
    return [
      if (annots.isNotEmpty)
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: AnnotationPainter(
                entries: [
                  for (final a in annots)
                    (
                      _typeOf(a.type),
                      Color(a.color),
                      decodeRects(a.rectsJson),
                    ),
                ],
                page: page,
                pageRect: pageRect,
              ),
            ),
          ),
        ),
    ];
  }

  AnnotationType _typeOf(String t) => switch (t) {
        'highlight' => AnnotationType.highlight,
        'underline' => AnnotationType.underline,
        'strikeout' => AnnotationType.strikeout,
        'squiggly' => AnnotationType.squiggly,
        'note' => AnnotationType.note,
        _ => AnnotationType.highlight,
      };

  void _customizeContextMenu(
    PdfViewerContextMenuBuilderParams params,
    List<ContextMenuButtonItem> items,
  ) {
    if (!params.isTextSelectionEnabled ||
        !params.textSelectionDelegate.hasSelectedText) {
      return;
    }
    items.addAll([
      ContextMenuButtonItem(
        label: 'Highlight',
        onPressed: () {
          params.dismissContextMenu();
          _annotate(params, AnnotationType.highlight);
        },
      ),
      ContextMenuButtonItem(
        label: 'Underline',
        onPressed: () {
          params.dismissContextMenu();
          _annotate(params, AnnotationType.underline);
        },
      ),
      ContextMenuButtonItem(
        label: 'Strikeout',
        onPressed: () {
          params.dismissContextMenu();
          _annotate(params, AnnotationType.strikeout);
        },
      ),
      ContextMenuButtonItem(
        label: 'Squiggly',
        onPressed: () {
          params.dismissContextMenu();
          _annotate(params, AnnotationType.squiggly);
        },
      ),
      ContextMenuButtonItem(
        label: 'Note',
        onPressed: () {
          params.dismissContextMenu();
          _annotate(params, AnnotationType.note, editAfter: true);
        },
      ),
    ]);
  }

  Future<void> _annotate(
    PdfViewerContextMenuBuilderParams params,
    AnnotationType type, {
    bool editAfter = false,
  }) async {
    final ranges =
        await params.textSelectionDelegate.getSelectedTextRanges();
    if (ranges.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    int? lastId;
    for (final range in ranges) {
      final rects = rectsFromRange(range);
      if (rects.isEmpty) continue;
      lastId = await ref.read(databaseProvider).insertAnnotation(
            AnnotationsCompanion(
              bookId: Value(widget.bookId),
              page: Value(range.pageNumber),
              type: Value(type.name),
              color: Value(_lastAnnotColor),
              rectsJson: Value(encodeRects(rects)),
              selectedText: Value(range.text.trim()),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
    }
    params.textSelectionDelegate.clearTextSelection();
    if (editAfter && lastId != null) {
      final a = await _findAnnotation(lastId);
      if (a != null) _openAnnotationEditor(a);
    }
  }

  Future<Annotation?> _findAnnotation(int id) async {
    final list =
        await ref.read(annotationsProvider(widget.bookId).future);
    for (final a in list) {
      if (a.id == id) return a;
    }
    return null;
  }

  Future<void> _openAnnotationEditor(Annotation a) async {
    final result = await showDialog<({int color, String note})>(
      context: context,
      builder: (_) => AnnotationEditDialog(annotation: a),
    );
    if (result == null) return;
    _lastAnnotColor = result.color;
    await ref
        .read(databaseProvider)
        .updateAnnotation(a.id, color: result.color, note: result.note);
  }

  // ---------- panels ----------

  Future<void> _showOutline() async {
    _outline ??= await _doc?.loadOutline() ?? const [];
    if (!mounted || _outline == null) return;
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => OutlineSheet(
        outline: _outline!,
        onJump: (dest) {
          Navigator.pop(context);
          if (dest != null) _controller.goToDest(dest);
        },
      ),
    );
  }

  void _showBookmarks() {
    final marks = ref.read(bookmarksProvider(widget.bookId)).value ?? const [];
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => BookmarksSheet(
        bookmarks: marks,
        onJump: (p) {
          Navigator.pop(context);
          _navToPage(p);
        },
        onDelete: (id) => ref.read(databaseProvider).deleteBookmark(id),
      ),
    );
  }

  void _showAnnotations() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => Consumer(
        builder: (context, ref, _) {
          final annots =
              ref.watch(annotationsProvider(widget.bookId)).value ?? const [];
          return AnnotationsSheet(
            annotations: annots,
            onJump: (p) {
              Navigator.pop(context);
              _navToPage(p);
            },
            onDelete: (a) =>
                ref.read(databaseProvider).deleteAnnotation(a.id),
            onEdit: _openAnnotationEditor,
          );
        },
      ),
    );
  }

  void _showSettings() {
    ReaderMenu.show(
      context,
      bookId: widget.bookId,
      brightness: _brightness,
      onBrightnessChanged: (v) {
        _setBrightness(v);
        ref
            .read(readerConfigProvider(widget.bookId).notifier)
            .update(_config.copyWith(brightnessOverride: () => v));
      },
    );
  }

  void _toggleBookmark() {
    ref.read(databaseProvider).toggleBookmark(widget.bookId, _currentPage);
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    ref.listen(readerConfigProvider(widget.bookId), (prev, next) {
      if (next == null) return;
      _applyConfigSideEffects(next);
      final changedLayout = prev != null &&
          (prev.mode != next.mode ||
              prev.dualPage != next.dualPage ||
              prev.pageFit != next.pageFit);
      if (changedLayout && _controller.isReady) {
        _controller.invalidate();
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _navToPage(_currentPage));
      }
    });
    final bookAsync = ref.watch(bookProvider(widget.bookId));
    final bookmarks =
        ref.watch(bookmarksProvider(widget.bookId)).value ?? const [];
    final config = ref.watch(readerConfigProvider(widget.bookId));
    final isBookmarked = bookmarks.any((b) => b.page == _currentPage);

    return Scaffold(
      body: bookAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Failed to open: $e')),
        data: (book) {
          if (book == null) {
            return const Center(child: Text('Book not found'));
          }
          if (config == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return Stack(
            children: [
              Positioned.fill(
                child: PdfViewer.file(
                  book.filePath,
                  controller: _controller,
                  initialPageNumber: book.lastPage,
                  params: _buildParams(),
                ),
              ),
              ReaderChrome(
                visible: _chromeVisible && !_searching,
                title: book.title,
                currentPage: _currentPage,
                pageCount: _controller.isReady ? _controller.pageCount : book.pageCount,
                isBookmarked: isBookmarked,
                onBack: () => context.pop(),
                onToggleBookmark: _toggleBookmark,
                onSearch: _openSearch,
                onSeek: (v) => _navToPage(v.round()),
                onShowOutline: _showOutline,
                onShowBookmarks: _showBookmarks,
                onShowAnnotations: _showAnnotations,
                onShowSettings: _showSettings,
              ),
              if (_searching) _buildSearchBar(),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSearchBar() {
    final matches = _searcher.matches.length;
    final current = (_searcher.currentIndex ?? -1) + 1;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Material(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.97),
        elevation: 4,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() {
                    _searching = false;
                    _searcher.resetTextSearch();
                  }),
                ),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    focusNode: _searchFocus,
                    decoration: const InputDecoration(
                      hintText: 'Search in document…',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onChanged: (q) {
                      if (q.trim().isEmpty) {
                        _searcher.resetTextSearch();
                      } else {
                        _searcher.startTextSearch(
                          q.trim(),
                          caseInsensitive: true,
                          goToFirstMatch: true,
                        );
                      }
                    },
                  ),
                ),
                Text(
                  matches == 0
                      ? (_searcher.isSearching ? '…' : '0/0')
                      : '$current/$matches',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                IconButton(
                  icon: const Icon(Icons.keyboard_arrow_up),
                  onPressed: matches > 0 ? _searcher.goToPrevMatch : null,
                ),
                IconButton(
                  icon: const Icon(Icons.keyboard_arrow_down),
                  onPressed: matches > 0 ? _searcher.goToNextMatch : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
