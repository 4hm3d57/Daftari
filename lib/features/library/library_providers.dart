import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart';
import '../../data/db/database_provider.dart';
import 'import_service.dart';

final importServiceProvider = Provider<ImportService>(
  (ref) => ImportService(ref.watch(databaseProvider)),
);

final booksProvider = StreamProvider<List<Book>>(
  (ref) => ref.watch(databaseProvider).watchBooks(),
);

final categoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(databaseProvider).watchCategories(),
);

final bookCategoryMapProvider = StreamProvider<Map<int, List<int>>>(
  (ref) => ref.watch(databaseProvider).watchBookCategoryMap(),
);

final historyProvider = StreamProvider<List<Book>>(
  (ref) => ref.watch(databaseProvider).watchHistory(),
);

final selectedCategoryProvider = NotifierProvider<_SelectedCategory, int>(
  _SelectedCategory.new,
);

/// -1 = "All" tab, otherwise a category id.
class _SelectedCategory extends Notifier<int> {
  @override
  int build() => -1;
  void set(int v) => state = v;
}

enum LibrarySort { lastRead, title, dateAdded, progress }

enum LibraryFilter { all, unread, started, finished }

final librarySortProvider =
    NotifierProvider<_LibrarySort, LibrarySort>(_LibrarySort.new);

class _LibrarySort extends Notifier<LibrarySort> {
  @override
  LibrarySort build() => LibrarySort.lastRead;
  void set(LibrarySort v) => state = v;
}

final libraryFilterProvider =
    NotifierProvider<_LibraryFilter, LibraryFilter>(_LibraryFilter.new);

class _LibraryFilter extends Notifier<LibraryFilter> {
  @override
  LibraryFilter build() => LibraryFilter.all;
  void set(LibraryFilter v) => state = v;
}

final libraryQueryProvider =
    NotifierProvider<_LibraryQuery, String>(_LibraryQuery.new);

class _LibraryQuery extends Notifier<String> {
  @override
  String build() => '';
  void set(String v) => state = v;
}

/// Books after category tab + search + filter + sort are applied.
final visibleBooksProvider = Provider<AsyncValue<List<Book>>>((ref) {
  final books = ref.watch(booksProvider);
  final catMap = ref.watch(bookCategoryMapProvider).value ?? const {};
  final catId = ref.watch(selectedCategoryProvider);
  final sort = ref.watch(librarySortProvider);
  final filter = ref.watch(libraryFilterProvider);
  final query = ref.watch(libraryQueryProvider).trim().toLowerCase();

  return books.whenData((list) {
    var result = list;
    if (catId != -1) {
      result =
          result.where((b) => (catMap[b.id] ?? const []).contains(catId)).toList();
    }
    if (query.isNotEmpty) {
      result = result
          .where((b) => b.title.toLowerCase().contains(query))
          .toList();
    }
    result = switch (filter) {
      LibraryFilter.all => result,
      LibraryFilter.unread => result.where((b) => b.lastPage <= 1 && b.lastReadAt == null).toList(),
      LibraryFilter.started => result.where((b) => b.lastPage > 1 && b.lastPage < b.pageCount).toList(),
      LibraryFilter.finished => result.where((b) => b.pageCount > 0 && b.lastPage >= b.pageCount).toList(),
    };
    result.sort(switch (sort) {
      LibrarySort.lastRead => (a, b) => (b.lastReadAt ?? 0).compareTo(a.lastReadAt ?? 0),
      LibrarySort.title => (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      LibrarySort.dateAdded => (a, b) => b.addedAt.compareTo(a.addedAt),
      LibrarySort.progress => (a, b) => _progress(b).compareTo(_progress(a)),
    });
    return result;
  });
});

double _progress(Book b) => b.pageCount == 0 ? 0 : b.lastPage / b.pageCount;
