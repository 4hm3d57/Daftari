import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/db/database.dart';
import '../../data/db/database_provider.dart';
import '../../data/settings/app_settings.dart';
import 'library_providers.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with SingleTickerProviderStateMixin {
  TabController? _tabController;
  bool _searching = false;
  final _searchCtrl = TextEditingController();
  final _selection = <int>{};

  @override
  void dispose() {
    _tabController?.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    final service = ref.read(importServiceProvider);
    final result = await service.pickAndImport();
    if (!mounted) return;
    if (result.imported + result.failed > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.failed == 0
              ? 'Imported ${result.imported} file(s)'
              : 'Imported ${result.imported}, failed ${result.failed}'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(visibleBooksProvider);
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final selectedCat = ref.watch(selectedCategoryProvider);
    final settings = ref.watch(settingsProvider);

    // +1 for the "All" tab
    final tabCount = 1 + categories.length;
    if (_tabController?.length != tabCount) {
      _tabController?.dispose();
      _tabController = TabController(
        length: tabCount,
        vsync: this,
        initialIndex: _tabIndexFor(selectedCat, categories),
      );
      _tabController!.addListener(() {
        if (!_tabController!.indexIsChanging) {
          final i = _tabController!.index;
          ref
              .read(selectedCategoryProvider.notifier)
              .set(i == 0 ? -1 : categories[i - 1].id);
        }
      });
    }

    final selecting = _selection.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search library…',
                  border: InputBorder.none,
                ),
                onChanged: (v) =>
                    ref.read(libraryQueryProvider.notifier).set(v),
              )
            : selecting
                ? Text('${_selection.length} selected')
                : const Text('Library'),
        actions: [
          if (selecting) ...[
            IconButton(
              tooltip: 'Set categories',
              icon: const Icon(Icons.label_outline),
              onPressed: () => _showCategoryPicker(context),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _deleteSelected(context),
            ),
            IconButton(
              tooltip: 'Clear selection',
              icon: const Icon(Icons.close),
              onPressed: () => setState(_selection.clear),
            ),
          ] else ...[
            IconButton(
              tooltip: 'Search',
              icon: Icon(_searching ? Icons.close : Icons.search),
              onPressed: () => setState(() {
                _searching = !_searching;
                if (!_searching) {
                  _searchCtrl.clear();
                  ref.read(libraryQueryProvider.notifier).set('');
                }
              }),
            ),
            IconButton(
              tooltip: 'Sort & filter',
              icon: const Icon(Icons.filter_list),
              onPressed: () => _showSortFilterSheet(context),
            ),
          ],
        ],
        bottom: categories.isEmpty
            ? null
            : TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  const Tab(text: 'All'),
                  ...categories.map((c) => Tab(text: c.name)),
                ],
              ),
      ),
      body: books.when(
        data: (list) => list.isEmpty
            ? _EmptyLibrary(onImport: _import)
            : _BookGrid(
                books: list,
                columnCount: settings.libraryColumnCount,
                selection: _selection,
                onToggleSelect: (book) => setState(() {
                  if (!_selection.remove(book.id)) _selection.add(book.id);
                }),
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
      floatingActionButton: selecting
          ? null
          : FloatingActionButton(
              onPressed: _import,
              tooltip: 'Import PDFs',
              child: const Icon(Icons.add),
            ),
    );
  }

  int _tabIndexFor(int selectedCat, List<Category> categories) {
    if (selectedCat == -1) return 0;
    final i = categories.indexWhere((c) => c.id == selectedCat);
    return i < 0 ? 0 : i + 1;
  }

  Future<void> _deleteSelected(BuildContext context) async {
    final db = ref.read(databaseProvider);
    final service = ref.read(importServiceProvider);
    final books = ref.read(booksProvider).value ?? const [];
    final targets = books.where((b) => _selection.contains(b.id)).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete selected?'),
        content: Text(
            'Remove ${targets.length} book(s) and their files from the library?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    for (final b in targets) {
      await service.deleteBookAndFiles(b);
    }
    setState(_selection.clear);
    db.hashCode; // keep db referenced
  }

  Future<void> _showCategoryPicker(BuildContext context) async {
    final db = ref.read(databaseProvider);
    final cats = ref.read(categoriesProvider).value ?? const [];
    if (cats.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create categories in Settings first')),
      );
      return;
    }
    final chosen = await showDialog<Set<int>>(
      context: context,
      builder: (ctx) => _CategoryDialog(categories: cats),
    );
    if (chosen == null) return;
    for (final id in _selection) {
      await db.setBookCategories(id, chosen);
    }
    if (mounted) setState(_selection.clear);
  }

  void _showSortFilterSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => const _SortFilterSheet(),
    );
  }
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({required this.categories});
  final List<Category> categories;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final _chosen = <int>{};

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Set categories'),
      content: SizedBox(
        width: 320,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final c in widget.categories)
              CheckboxListTile(
                title: Text(c.name),
                value: _chosen.contains(c.id),
                onChanged: (v) => setState(() {
                  v == true ? _chosen.add(c.id) : _chosen.remove(c.id);
                }),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _chosen),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

class _SortFilterSheet extends ConsumerWidget {
  const _SortFilterSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sort = ref.watch(librarySortProvider);
    final filter = ref.watch(libraryFilterProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sort by', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final (label, value) in [
                  ('Last read', LibrarySort.lastRead),
                  ('Title', LibrarySort.title),
                  ('Date added', LibrarySort.dateAdded),
                  ('Progress', LibrarySort.progress),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: sort == value,
                    onSelected: (_) =>
                        ref.read(librarySortProvider.notifier).set(value),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Filter', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final (label, value) in [
                  ('All', LibraryFilter.all),
                  ('Unread', LibraryFilter.unread),
                  ('Started', LibraryFilter.started),
                  ('Finished', LibraryFilter.finished),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: filter == value,
                    onSelected: (_) =>
                        ref.read(libraryFilterProvider.notifier).set(value),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.onImport});
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.asset('assets/icon/logo.png', width: 88, height: 88),
          ),
          const SizedBox(height: 16),
          Text('Your library is empty',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text('Import PDF files to get started'),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: onImport,
            icon: const Icon(Icons.add),
            label: const Text('Import PDFs'),
          ),
        ],
      ),
    );
  }
}

class _BookGrid extends StatelessWidget {
  const _BookGrid({
    required this.books,
    required this.columnCount,
    required this.selection,
    required this.onToggleSelect,
  });

  final List<Book> books;
  final int columnCount;
  final Set<int> selection;
  final void Function(Book) onToggleSelect;

  @override
  Widget build(BuildContext context) {
    final selecting = selection.isNotEmpty;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols =
            columnCount > 0 ? columnCount : (constraints.maxWidth / 150).floor().clamp(2, 12);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            childAspectRatio: 0.62,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: books.length,
          itemBuilder: (context, i) => _BookCard(
            book: books[i],
            selected: selection.contains(books[i].id),
            selecting: selecting,
            onTap: () {
              if (selecting) {
                onToggleSelect(books[i]);
              } else {
                context.push('/reader/${books[i].id}');
              }
            },
            onLongPress: () => onToggleSelect(books[i]),
          ),
        );
      },
    );
  }
}

class _BookCard extends StatelessWidget {
  const _BookCard({
    required this.book,
    required this.selected,
    required this.selecting,
    required this.onTap,
    required this.onLongPress,
  });

  final Book book;
  final bool selected;
  final bool selecting;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final progress =
        book.pageCount > 0 ? (book.lastPage / book.pageCount).clamp(0.0, 1.0) : 0.0;
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _cover(scheme),
                  if (progress > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        backgroundColor: Colors.black26,
                      ),
                    ),
                  if (book.pageCount > 0)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: _Badge(text: '${book.lastPage}/${book.pageCount}'),
                    ),
                  if (selecting)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Icon(
                        selected
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        color: selected ? scheme.primary : Colors.white70,
                      ),
                    ),
                  if (selected)
                    Container(color: scheme.primary.withValues(alpha: 0.25)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _cover(ColorScheme scheme) {
    if (book.coverPath != null && File(book.coverPath!).existsSync()) {
      return Image.file(
        File(book.coverPath!),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(scheme),
      );
    }
    return _placeholder(scheme);
  }

  Widget _placeholder(ColorScheme scheme) {
    return Container(
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.picture_as_pdf, size: 48, color: scheme.outline),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 11),
      ),
    );
  }
}
