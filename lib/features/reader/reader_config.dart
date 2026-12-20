import 'dart:convert';

enum ReadingMode {
  pagedLtr,
  pagedRtl,
  verticalPaged,
  webtoon;

  String get label => switch (this) {
        ReadingMode.pagedLtr => 'Left to right',
        ReadingMode.pagedRtl => 'Right to left',
        ReadingMode.verticalPaged => 'Vertical',
        ReadingMode.webtoon => 'Webtoon (continuous)',
      };

  bool get isHorizontal =>
      this == ReadingMode.pagedLtr || this == ReadingMode.pagedRtl;
  bool get isContinuous => this == ReadingMode.webtoon;
}

enum ReaderBackground { white, black, gray, sepia }

/// How pages are fitted in the viewport.
///
/// - [fill]: fill the viewport (fit height in horizontal modes, fit width in
///   vertical modes) — content may be cropped on the other axis.
/// - [fitWidth]: page width always fits the viewport.
/// - [fitPage]: the whole page fits (may leave space around it).
enum PageFit { fill, fitWidth, fitPage }

/// Per-book reader settings; unset fields fall back to global defaults.
class ReaderConfig {
  const ReaderConfig({
    this.mode = ReadingMode.pagedLtr,
    this.pageFit = PageFit.fill,
    this.dualPage = false,
    this.invertColors = false,
    this.grayscale = false,
    this.keepScreenOn = false,
    this.background = ReaderBackground.white,
    this.brightnessOverride,
  });

  final ReadingMode mode;
  final PageFit pageFit;
  final bool dualPage;
  final bool invertColors;
  final bool grayscale;
  final bool keepScreenOn;

  /// Viewer background (the canvas behind pages).
  final ReaderBackground background;

  /// 0.0 - 1.0, null = system brightness.
  final double? brightnessOverride;

  ReaderConfig copyWith({
    ReadingMode? mode,
    PageFit? pageFit,
    bool? dualPage,
    bool? invertColors,
    bool? grayscale,
    bool? keepScreenOn,
    ReaderBackground? background,
    double? Function()? brightnessOverride,
  }) {
    return ReaderConfig(
      mode: mode ?? this.mode,
      pageFit: pageFit ?? this.pageFit,
      dualPage: dualPage ?? this.dualPage,
      invertColors: invertColors ?? this.invertColors,
      grayscale: grayscale ?? this.grayscale,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      background: background ?? this.background,
      brightnessOverride: brightnessOverride != null
          ? brightnessOverride()
          : this.brightnessOverride,
    );
  }

  ReaderConfig mergeDefaults(ReaderConfig defaults) => this;

  Map<String, dynamic> toJson() => {
        'mode': mode.index,
        'pageFit': pageFit.index,
        'dualPage': dualPage,
        'invertColors': invertColors,
        'grayscale': grayscale,
        'keepScreenOn': keepScreenOn,
        'background': background.index,
        'brightnessOverride': brightnessOverride,
      };

  String toJsonString() => jsonEncode(toJson());

  factory ReaderConfig.fromJson(Map<String, dynamic> j) {
    return ReaderConfig(
      mode: ReadingMode.values[j['mode'] as int? ?? 0],
      pageFit: PageFit.values[j['pageFit'] as int? ?? 0],
      dualPage: j['dualPage'] as bool? ?? false,
      invertColors: j['invertColors'] as bool? ?? false,
      grayscale: j['grayscale'] as bool? ?? false,
      keepScreenOn: j['keepScreenOn'] as bool? ?? false,
      background: ReaderBackground.values[j['background'] as int? ?? 0],
      brightnessOverride: (j['brightnessOverride'] as num?)?.toDouble(),
    );
  }

  static ReaderConfig? fromJsonString(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      return ReaderConfig.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}
