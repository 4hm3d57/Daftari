import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../data/db/database.dart';

class ImportResult {
  const ImportResult({required this.imported, required this.failed});
  final int imported;
  final int failed;
}

class ImportService {
  ImportService(this._db);

  final DaftariDatabase _db;

  Future<Directory> booksDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'books'));
    await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> coversDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'covers'));
    await dir.create(recursive: true);
    return dir;
  }

  /// Pick PDF files and import them into the library. Returns counts.
  Future<ImportResult> pickAndImport() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (result.isEmpty) return const ImportResult(imported: 0, failed: 0);

    var imported = 0;
    var failed = 0;
    for (final file in result) {
      final path = file.path;
      if (path == null || !path.toLowerCase().endsWith('.pdf')) {
        failed++;
        continue;
      }
      try {
        await importFile(path);
        imported++;
      } catch (e) {
        debugPrint('Import failed for $path: $e');
        failed++;
      }
    }
    return ImportResult(imported: imported, failed: failed);
  }

  /// Copy [srcPath] into the app books directory, render a cover, insert a row.
  Future<int> importFile(String srcPath) async {
    final books = await booksDir();
    final covers = await coversDir();

    final baseName = p.basename(srcPath);
    final destName = '${DateTime.now().millisecondsSinceEpoch}_$baseName';
    final destPath = p.join(books.path, destName);
    await File(srcPath).copy(destPath);

    String? coverPath;
    var pageCount = 0;

    final doc = await PdfDocument.openFile(destPath);
    try {
      pageCount = doc.pages.length;
      if (pageCount > 0) {
        final page = doc.pages[0];
        const targetW = 320.0;
        final targetH = targetW * page.height / page.width;
        final image = await page.render(
          fullWidth: targetW,
          fullHeight: targetH,
        );
        if (image != null) {
          coverPath = p.join(covers.path, '${destName.hashCode}.png');
          final png = await _pdfImageToPng(image);
          image.dispose();
          await File(coverPath).writeAsBytes(png, flush: true);
        }
      }
    } finally {
      doc.dispose();
    }

    return _db.insertBook(
      BooksCompanion(
        title: Value(p.basenameWithoutExtension(baseName)),
        filePath: Value(destPath),
        coverPath: Value(coverPath),
        pageCount: Value(pageCount),
        lastPage: const Value(1),
        addedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<Uint8List> _pdfImageToPng(PdfImage image) async {
    final completer = await _decodeBgra(image);
    final byteData =
        await completer.toByteData(format: ui.ImageByteFormat.png);
    completer.dispose();
    return byteData!.buffer.asUint8List();
  }

  Future<ui.Image> _decodeBgra(PdfImage image) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      image.pixels,
      image.width,
      image.height,
      ui.PixelFormat.bgra8888,
      completer.complete,
    );
    return completer.future;
  }

  /// Remove the book row plus its imported file and cover image.
  Future<void> deleteBookAndFiles(Book book) async {
    await _db.deleteBook(book.id);
    final file = File(book.filePath);
    if (await file.exists()) await file.delete();
    if (book.coverPath != null) {
      final cover = File(book.coverPath!);
      if (await cover.exists()) await cover.delete();
    }
  }
}
