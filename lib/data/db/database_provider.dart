import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database.dart';

final databaseProvider = Provider<DaftariDatabase>((ref) {
  final db = DaftariDatabase();
  ref.onDispose(db.close);
  return db;
});
