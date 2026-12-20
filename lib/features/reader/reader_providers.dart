import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart';
import '../../data/db/database_provider.dart';

final bookProvider = FutureProvider.family<Book?, int>(
  (ref, id) => ref.watch(databaseProvider).getBook(id),
);

final bookmarksProvider = StreamProvider.family<List<Bookmark>, int>(
  (ref, bookId) => ref.watch(databaseProvider).watchBookmarks(bookId),
);

final annotationsProvider = StreamProvider.family<List<Annotation>, int>(
  (ref, bookId) => ref.watch(databaseProvider).watchAnnotations(bookId),
);
