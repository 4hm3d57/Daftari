import 'package:flutter/material.dart';

/// Auto-hiding reader chrome: a top bar and a bottom seek bar that float over
/// the viewer, Mihon-style.
class ReaderChrome extends StatelessWidget {
  const ReaderChrome({
    super.key,
    required this.visible,
    required this.title,
    required this.currentPage,
    required this.pageCount,
    required this.isBookmarked,
    required this.onBack,
    required this.onToggleBookmark,
    required this.onSearch,
    required this.onSeek,
    required this.onShowOutline,
    required this.onShowBookmarks,
    required this.onShowAnnotations,
    required this.onShowSettings,
    required this.inkMode,
    required this.onToggleInkMode,
  });

  final bool visible;
  final String title;
  final int currentPage;
  final int pageCount;
  final bool isBookmarked;
  final VoidCallback onBack;
  final VoidCallback onToggleBookmark;
  final VoidCallback onSearch;
  final ValueChanged<double> onSeek;
  final VoidCallback onShowOutline;
  final VoidCallback onShowBookmarks;
  final VoidCallback onShowAnnotations;
  final VoidCallback onShowSettings;
  final bool inkMode;
  final VoidCallback onToggleInkMode;

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).colorScheme.surface.withValues(alpha: 0.94);
    return Stack(
      children: [
        // Top bar
        AnimatedPositioned(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          top: visible ? 0 : -(kToolbarHeight + 40),
          left: 0,
          right: 0,
          child: Material(
            color: bg,
            elevation: 2,
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: kToolbarHeight,
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back),
                      onPressed: onBack,
                    ),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Bookmark page',
                      icon: Icon(
                          isBookmarked ? Icons.bookmark : Icons.bookmark_border),
                      onPressed: onToggleBookmark,
                    ),
                    IconButton(
                      tooltip: inkMode ? 'Exit pen mode' : 'Draw (pen mode)',
                      icon: Icon(inkMode ? Icons.draw : Icons.edit_note),
                      onPressed: onToggleInkMode,
                    ),
                    IconButton(
                      tooltip: 'Search in document',
                      icon: const Icon(Icons.search),
                      onPressed: onSearch,
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) => switch (v) {
                        'outline' => onShowOutline(),
                        'bookmarks' => onShowBookmarks(),
                        'annotations' => onShowAnnotations(),
                        'settings' => onShowSettings(),
                        _ => null,
                      },
                      itemBuilder: (ctx) => const [
                        PopupMenuItem(
                            value: 'outline',
                            child: Text('Table of contents')),
                        PopupMenuItem(
                            value: 'bookmarks', child: Text('Bookmarks')),
                        PopupMenuItem(
                            value: 'annotations',
                            child: Text('Annotations')),
                        PopupMenuItem(
                            value: 'settings', child: Text('Reader settings')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Bottom seek bar
        AnimatedPositioned(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          bottom: visible ? 0 : -(kToolbarHeight + 60),
          left: 0,
          right: 0,
          child: Material(
            color: bg,
            elevation: 2,
            child: SafeArea(
              top: false,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(
                  children: [
                    Text(
                      '$currentPage / $pageCount',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    Expanded(
                      child: Slider(
                        value: currentPage.toDouble().clamp(
                            1.0, pageCount < 1 ? 1.0 : pageCount.toDouble()),
                        min: 1,
                        max: pageCount < 1 ? 1 : pageCount.toDouble(),
                        onChanged: pageCount > 1 ? onSeek : null,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Reader settings',
                      icon: const Icon(Icons.tune),
                      onPressed: onShowSettings,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
