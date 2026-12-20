import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

class Books extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get filePath => text()();
  TextColumn get coverPath => text().nullable()();
  IntColumn get pageCount => integer().withDefault(const Constant(0))();
  IntColumn get lastPage => integer().withDefault(const Constant(1))();
  IntColumn get addedAt => integer()();
  IntColumn get lastReadAt => integer().nullable()();
  TextColumn get readerConfigJson => text().nullable()();
}

class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

class BookCategories extends Table {
  IntColumn get bookId =>
      integer().references(Books, #id, onDelete: KeyAction.cascade)();
  IntColumn get categoryId =>
      integer().references(Categories, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column> get primaryKey => {bookId, categoryId};
}

class Bookmarks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get bookId =>
      integer().references(Books, #id, onDelete: KeyAction.cascade)();
  IntColumn get page => integer()();
  IntColumn get createdAt => integer()();
}

class Annotations extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get bookId =>
      integer().references(Books, #id, onDelete: KeyAction.cascade)();
  IntColumn get page => integer()();
  TextColumn get type => text()();
  IntColumn get color => integer()();
  TextColumn get rectsJson => text()();
  TextColumn get selectedText => text().withDefault(const Constant(''))();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
}

/// Freehand pen/stylus strokes drawn on a page.
///
/// [pointsJson] is `[[x, y, pressure], ...]` in PDF page coordinates
/// (bottom-left origin), like annotation rects.
class InkStrokes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get bookId =>
      integer().references(Books, #id, onDelete: KeyAction.cascade)();
  IntColumn get page => integer()();
  TextColumn get tool => text()(); // pen | marker | highlighter
  IntColumn get color => integer()();
  RealColumn get width => real()();
  TextColumn get pointsJson => text()();
  IntColumn get createdAt => integer()();
}

@DriftDatabase(
    tables: [Books, Categories, BookCategories, Bookmarks, Annotations, InkStrokes])
class DaftariDatabase extends _$DaftariDatabase {
  DaftariDatabase() : super(driftDatabase(name: 'daftari'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) await m.createTable(inkStrokes);
        },
      );

  // ---- Books ----

  Stream<List<Book>> watchBooks() => select(books).watch();

  Future<Book?> getBook(int id) =>
      (select(books)..where((b) => b.id.equals(id))).getSingleOrNull();

  Future<int> insertBook(BooksCompanion book) => into(books).insert(book);

  Future<void> updateProgress(int bookId, int lastPage, int pageCount) {
    return (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(
        lastPage: Value(lastPage),
        pageCount: Value(pageCount),
        lastReadAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> updateReaderConfig(int bookId, String? json) {
    return (update(books)..where((b) => b.id.equals(bookId)))
        .write(BooksCompanion(readerConfigJson: Value(json)));
  }

  Future<void> updateTitle(int bookId, String title) {
    return (update(books)..where((b) => b.id.equals(bookId)))
        .write(BooksCompanion(title: Value(title)));
  }

  Future<void> deleteBook(int id) =>
      (delete(books)..where((b) => b.id.equals(id))).go();

  Stream<List<Book>> watchHistory() {
    final q = select(books)
      ..where((b) => b.lastReadAt.isNotNull())
      ..orderBy([(b) => OrderingTerm.desc(b.lastReadAt)]);
    return q.watch();
  }

  // ---- Categories ----

  Stream<List<Category>> watchCategories() {
    final q = select(categories)
      ..orderBy([(c) => OrderingTerm.asc(c.sortOrder), (c) => OrderingTerm.asc(c.name)]);
    return q.watch();
  }

  Future<int> insertCategory(String name) => into(categories).insert(
        CategoriesCompanion(name: Value(name)),
      );

  Future<void> renameCategory(int id, String name) =>
      (update(categories)..where((c) => c.id.equals(id)))
          .write(CategoriesCompanion(name: Value(name)));

  Future<void> deleteCategory(int id) =>
      (delete(categories)..where((c) => c.id.equals(id))).go();

  // ---- Book <-> Category ----

  Stream<List<int>> watchCategoryIdsForBook(int bookId) {
    final q = select(bookCategories)..where((bc) => bc.bookId.equals(bookId));
    return q.watch().map((rows) => rows.map((r) => r.categoryId).toList());
  }

  Stream<Map<int, List<int>>> watchBookCategoryMap() {
    return select(bookCategories).watch().map((rows) {
      final map = <int, List<int>>{};
      for (final r in rows) {
        map.putIfAbsent(r.bookId, () => []).add(r.categoryId);
      }
      return map;
    });
  }

  Future<void> setBookCategories(int bookId, Set<int> categoryIds) async {
    await transaction(() async {
      await (delete(bookCategories)..where((bc) => bc.bookId.equals(bookId)))
          .go();
      for (final cid in categoryIds) {
        await into(bookCategories).insert(
          BookCategoriesCompanion(bookId: Value(bookId), categoryId: Value(cid)),
        );
      }
    });
  }

  // ---- Bookmarks ----

  Stream<List<Bookmark>> watchBookmarks(int bookId) {
    final q = select(bookmarks)
      ..where((b) => b.bookId.equals(bookId))
      ..orderBy([(b) => OrderingTerm.asc(b.page)]);
    return q.watch();
  }

  Future<bool> isBookmarked(int bookId, int page) async {
    final row = await (select(bookmarks)
          ..where((b) => b.bookId.equals(bookId) & b.page.equals(page)))
        .getSingleOrNull();
    return row != null;
  }

  Future<void> toggleBookmark(int bookId, int page) async {
    final existing = await (select(bookmarks)
          ..where((b) => b.bookId.equals(bookId) & b.page.equals(page)))
        .getSingleOrNull();
    if (existing != null) {
      await (delete(bookmarks)..where((b) => b.id.equals(existing.id))).go();
    } else {
      await into(bookmarks).insert(BookmarksCompanion(
        bookId: Value(bookId),
        page: Value(page),
        createdAt: Value(DateTime.now().millisecondsSinceEpoch),
      ));
    }
  }

  Future<void> deleteBookmark(int id) =>
      (delete(bookmarks)..where((b) => b.id.equals(id))).go();

  // ---- Annotations ----

  Stream<List<Annotation>> watchAnnotations(int bookId) {
    final q = select(annotations)
      ..where((a) => a.bookId.equals(bookId))
      ..orderBy([(a) => OrderingTerm.asc(a.page), (a) => OrderingTerm.asc(a.createdAt)]);
    return q.watch();
  }

  Future<int> insertAnnotation(AnnotationsCompanion a) =>
      into(annotations).insert(a);

  Future<void> updateAnnotation(int id, {int? color, String? note}) {
    return (update(annotations)..where((a) => a.id.equals(id))).write(
      AnnotationsCompanion(
        color: color != null ? Value(color) : const Value.absent(),
        note: note != null ? Value(note) : const Value.absent(),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> deleteAnnotation(int id) =>
      (delete(annotations)..where((a) => a.id.equals(id))).go();

  // ---- Ink strokes ----

  Stream<List<InkStroke>> watchInkStrokes(int bookId) {
    final q = select(inkStrokes)
      ..where((s) => s.bookId.equals(bookId))
      ..orderBy([(s) => OrderingTerm.asc(s.id)]);
    return q.watch();
  }

  Future<int> insertInkStroke(InkStrokesCompanion s) =>
      into(inkStrokes).insert(s);

  Future<void> deleteInkStroke(int id) =>
      (delete(inkStrokes)..where((s) => s.id.equals(id))).go();

  Future<void> deleteInkStrokesById(Set<int> ids) =>
      (delete(inkStrokes)..where((s) => s.id.isIn(ids))).go();
}
