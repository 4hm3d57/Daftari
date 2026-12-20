import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../library/library_providers.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: history.when(
        data: (books) {
          if (books.isEmpty) {
            return const Center(child: Text('Nothing read yet'));
          }
          return ListView.builder(
            itemCount: books.length,
            itemBuilder: (context, i) {
              final b = books[i];
              final lastRead = b.lastReadAt != null
                  ? DateTime.fromMillisecondsSinceEpoch(b.lastReadAt!)
                  : null;
              return ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 42,
                    height: 56,
                    child: b.coverPath != null &&
                            File(b.coverPath!).existsSync()
                        ? Image.file(File(b.coverPath!), fit: BoxFit.cover)
                        : Container(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            child: const Icon(Icons.picture_as_pdf, size: 20),
                          ),
                  ),
                ),
                title: Text(b.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  'Page ${b.lastPage} of ${b.pageCount}'
                  '${lastRead != null ? ' · ${_rel(lastRead)}' : ''}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/reader/${b.id}'),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }

  String _rel(DateTime t) {
    final now = DateTime.now();
    final diff = now.difference(t);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat.yMMMd().format(t);
  }
}
