import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart';
import '../../data/db/database_provider.dart';
import '../../data/settings/app_settings.dart';
import 'reader_config.dart';

final bookProvider = FutureProvider.family<Book?, int>(
  (ref, id) => ref.watch(databaseProvider).getBook(id),
);

final bookmarksProvider = StreamProvider.family<List<Bookmark>, int>(
  (ref, bookId) => ref.watch(databaseProvider).watchBookmarks(bookId),
);

final annotationsProvider = StreamProvider.family<List<Annotation>, int>(
  (ref, bookId) => ref.watch(databaseProvider).watchAnnotations(bookId),
);

final inkStrokesProvider = StreamProvider.family<List<InkStroke>, int>(
  (ref, bookId) => ref.watch(databaseProvider).watchInkStrokes(bookId),
);

/// Per-book reader configuration, shared between the reader screen and the
/// settings sheet so both rebuild instantly on change.
final readerConfigProvider =
    NotifierProvider.family<ReaderConfigNotifier, ReaderConfig?, int>(
        ReaderConfigNotifier.new);

class ReaderConfigNotifier extends Notifier<ReaderConfig?> {
  ReaderConfigNotifier(this.bookId);

  final int bookId;

  @override
  ReaderConfig? build() {
    _load();
    return null;
  }

  Future<void> _load() async {
    final book = await ref.read(databaseProvider).getBook(bookId);
    if (!ref.mounted) return;
    final defaults = ReaderConfig.fromJsonString(
            ref.read(settingsProvider).defaultReaderConfigJson) ??
        const ReaderConfig();
    state = (book != null
            ? ReaderConfig.fromJsonString(book.readerConfigJson)
            : null) ??
        defaults;
  }

  void update(ReaderConfig cfg) {
    state = cfg;
    ref.read(databaseProvider).updateReaderConfig(bookId, cfg.toJsonString());
  }
}
