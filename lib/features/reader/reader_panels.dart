import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../data/db/database.dart';
import 'annotation_utils.dart';

/// Table-of-contents sheet built from the PDF outline.
class OutlineSheet extends StatelessWidget {
  const OutlineSheet({super.key, required this.outline, required this.onJump});

  final List<PdfOutlineNode> outline;
  final void Function(PdfDest? dest) onJump;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child:
                Text('Contents', style: Theme.of(context).textTheme.titleMedium),
          ),
          Expanded(
            child: outline.isEmpty
                ? const Center(child: Text('No table of contents'))
                : ListView(
                    controller: scroll,
                    children: [
                      for (final node in outline)
                        _OutlineTile(node: node, depth: 0, onJump: onJump),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _OutlineTile extends StatelessWidget {
  const _OutlineTile(
      {required this.node, required this.depth, required this.onJump});

  final PdfOutlineNode node;
  final int depth;
  final void Function(PdfDest? dest) onJump;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.only(left: 16 + depth * 20, right: 16),
          title: Text(node.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          onTap: node.dest != null ? () => onJump(node.dest) : null,
        ),
        for (final c in node.children)
          _OutlineTile(node: c, depth: depth + 1, onJump: onJump),
      ],
    );
  }
}

/// Bookmarks list sheet.
class BookmarksSheet extends StatelessWidget {
  const BookmarksSheet({
    super.key,
    required this.bookmarks,
    required this.onJump,
    required this.onDelete,
  });

  final List<Bookmark> bookmarks;
  final void Function(int page) onJump;
  final void Function(int id) onDelete;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.5,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Bookmarks',
                style: Theme.of(context).textTheme.titleMedium),
          ),
          Expanded(
            child: bookmarks.isEmpty
                ? const Center(child: Text('No bookmarks yet'))
                : ListView(
                    controller: scroll,
                    children: [
                      for (final b in bookmarks)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.bookmark),
                          title: Text('Page ${b.page}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => onDelete(b.id),
                          ),
                          onTap: () => onJump(b.page),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Annotations list sheet.
class AnnotationsSheet extends StatelessWidget {
  const AnnotationsSheet({
    super.key,
    required this.annotations,
    required this.onJump,
    required this.onDelete,
    required this.onEdit,
  });

  final List<Annotation> annotations;
  final void Function(int page) onJump;
  final void Function(Annotation a) onDelete;
  final void Function(Annotation a) onEdit;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Annotations',
                style: Theme.of(context).textTheme.titleMedium),
          ),
          Expanded(
            child: annotations.isEmpty
                ? const Center(
                    child: Text('Select text in the document to annotate'))
                : ListView(
                    controller: scroll,
                    children: [
                      for (final a in annotations)
                        ListTile(
                          dense: true,
                          leading: Icon(
                            _iconFor(a.type),
                            color: Color(a.color),
                          ),
                          title: Text(
                            a.note.isNotEmpty ? a.note : a.selectedText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text('Page ${a.page} · ${a.type}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => onEdit(a),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => onDelete(a),
                              ),
                            ],
                          ),
                          onTap: () => onJump(a.page),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  IconData _iconFor(String type) => switch (type) {
        'highlight' => Icons.highlight,
        'underline' => Icons.format_underline,
        'strikeout' => Icons.strikethrough_s,
        'squiggly' => Icons.waves,
        'note' => Icons.sticky_note_2_outlined,
        _ => Icons.edit,
      };
}

/// Dialog to edit an annotation's color and note.
class AnnotationEditDialog extends StatefulWidget {
  const AnnotationEditDialog({super.key, required this.annotation});

  final Annotation annotation;

  @override
  State<AnnotationEditDialog> createState() => _AnnotationEditDialogState();
}

class _AnnotationEditDialogState extends State<AnnotationEditDialog> {
  late int _color = widget.annotation.color;
  late final TextEditingController _noteCtrl =
      TextEditingController(text: widget.annotation.note);

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Annotation'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.annotation.selectedText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '"${widget.annotation.selectedText}"',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          Wrap(
            spacing: 8,
            children: [
              for (final c in annotationColors)
                GestureDetector(
                  onTap: () => setState(() => _color = c),
                  child: CircleAvatar(
                    radius: 14,
                    backgroundColor: Color(c),
                    child: _color == c
                        ? const Icon(Icons.check, size: 16, color: Colors.black54)
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(
              labelText: 'Note',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            minLines: 1,
            maxLines: 3,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            (color: _color, note: _noteCtrl.text.trim()),
          ),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
