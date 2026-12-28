import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../learning/domain/lesson_progress.dart';
import '../data/note_repository.dart';

class LessonNotes extends ConsumerWidget {
  const LessonNotes({
    required this.lessonId,
    this.currentPosition,
    this.onSeek,
    super.key,
  });

  final String lessonId;
  final int? Function()? currentPosition;
  final ValueChanged<int>? onSeek;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(lessonNotesProvider(lessonId)).value ?? const [];
    final repository = ref.read(noteRepositoryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'My notes',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add note'),
              onPressed: () async {
                final position = currentPosition?.call();
                final body = await _openEditor(context);
                if (body == null) return;
                await repository.create(
                  lessonId: lessonId,
                  body: body,
                  atSeconds: position,
                );
              },
            ),
          ],
        ),
        if (notes.isEmpty)
          const Text('Write down what matters. Notes also work offline.'),
        for (final note in notes)
          ListTile(
            key: ValueKey(note.id),
            contentPadding: EdgeInsets.zero,
            leading: note.atSeconds == null
                ? const Icon(Icons.notes_rounded)
                : ActionChip(
                    label: Text(formatDuration(note.atSeconds!)),
                    onPressed: onSeek == null
                        ? null
                        : () => onSeek!(note.atSeconds!),
                  ),
            title: Text(note.body),
            onTap: () async {
              final body = await _openEditor(context, initial: note.body);
              if (body != null && body != note.body) {
                await repository.updateBody(note, body);
              }
            },
            trailing: IconButton(
              tooltip: 'Delete note',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => repository.delete(note),
            ),
          ),
      ],
    );
  }

  Future<String?> _openEditor(BuildContext context, {String initial = ''}) =>
      showDialog<String>(
        context: context,
        builder: (_) => _NoteEditor(initial: initial),
      );
}

class _NoteEditor extends StatefulWidget {
  const _NoteEditor({required this.initial});

  final String initial;

  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initial.isEmpty ? 'New note' : 'Edit note'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      minLines: 3,
      maxLines: 8,
      maxLength: 10000,
      decoration: const InputDecoration(counterText: ''),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final body = _controller.text.trim();
          return FilledButton(
            onPressed: body.isEmpty ? null : () => Navigator.pop(context, body),
            child: const Text('Save'),
          );
        },
      ),
    ],
  );
}
