import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:pdfrx/pdfrx.dart';

import 'reader_config.dart';

/// Build the page layout for the active [ReaderConfig.mode].
///
/// - [ReadingMode.pagedLtr]: pages in a horizontal strip, left → right.
/// - [ReadingMode.pagedRtl]: horizontal strip, page 1 rightmost.
/// - [ReadingMode.verticalPaged] / [ReadingMode.webtoon]: vertical stack
///   (continuous scroll; paging feel comes from snap-to-page in the viewer).
/// - [ReaderConfig.dualPage] pairs pages into two-column rows.
PdfPageLayout buildLayout(
  List<PdfPage> pages,
  PdfViewerParams params,
  ReaderConfig cfg,
) {
  final gap = cfg.mode.isContinuous ? params.margin.clamp(2.0, 8.0) : params.margin;
  if (cfg.mode.isHorizontal) {
    return _horizontal(pages, gap, rtl: cfg.mode == ReadingMode.pagedRtl);
  }
  return _vertical(pages, gap, dual: cfg.dualPage);
}

PdfPageLayout _horizontal(List<PdfPage> pages, double gap, {required bool rtl}) {
  final maxH = pages.fold(0.0, (m, p) => math.max(m, p.height));
  final height = maxH + gap * 2;
  final byPage = <int, Rect>{};
  double x = gap;
  for (final page in (rtl ? pages.reversed : pages)) {
    byPage[page.pageNumber] = Rect.fromLTWH(
      x,
      (height - page.height) / 2,
      page.width,
      page.height,
    );
    x += page.width + gap;
  }
  return PdfPageLayout(
    pageLayouts: [for (final p in pages) byPage[p.pageNumber]!],
    documentSize: Size(x, height),
  );
}

PdfPageLayout _vertical(List<PdfPage> pages, double gap, {required bool dual}) {
  if (!dual) {
    final maxW = pages.fold(0.0, (m, p) => math.max(m, p.width));
    final width = maxW + gap * 2;
    final rects = <Rect>[];
    double y = gap;
    for (final page in pages) {
      rects.add(Rect.fromLTWH((width - page.width) / 2, y, page.width, page.height));
      y += page.height + gap;
    }
    return PdfPageLayout(pageLayouts: rects, documentSize: Size(width, y));
  }

  final colW = pages.fold(0.0, (m, p) => math.max(m, p.width));
  final width = colW * 2 + gap * 3;
  final rects = List<Rect?>.filled(pages.length, null);
  double y = gap;
  for (var i = 0; i < pages.length; i += 2) {
    final a = pages[i];
    final b = i + 1 < pages.length ? pages[i + 1] : null;
    final rowH = math.max(a.height, b?.height ?? 0);
    rects[i] = Rect.fromLTWH(
      gap + (colW - a.width) / 2,
      y + (rowH - a.height) / 2,
      a.width,
      a.height,
    );
    if (b != null) {
      rects[i + 1] = Rect.fromLTWH(
        gap * 2 + colW + (colW - b.width) / 2,
        y + (rowH - b.height) / 2,
        b.width,
        b.height,
      );
    }
    y += rowH + gap;
  }
  return PdfPageLayout(
    pageLayouts: rects.cast<Rect>(),
    documentSize: Size(width, y),
  );
}
