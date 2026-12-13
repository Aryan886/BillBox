import 'package:flutter/material.dart';

/// Asks for a bill's new note, starting from [note].
///
/// Returns null if the user cancelled. Otherwise returns `(note: ...)`
/// with the trimmed text, or `(note: null)` if they cleared it.
Future<({String? note})?> showEditNoteDialog(
  BuildContext context, {
  required String? note,
}) {
  return showDialog<({String? note})>(
    context: context,
    builder: (_) => _EditNoteDialog(note: note),
  );
}

class _EditNoteDialog extends StatefulWidget {
  const _EditNoteDialog({required this.note});

  final String? note;

  @override
  State<_EditNoteDialog> createState() => _EditNoteDialogState();
}

class _EditNoteDialogState extends State<_EditNoteDialog> {
  late final _text = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final note = _text.text.trim();
    Navigator.pop(context, (note: note.isEmpty ? null : note));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit note'),
      content: TextField(
        controller: _text,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'e.g. Electricity'),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

/// Asks the user to confirm deleting [count] bills. True if they chose
/// Delete.
Future<bool> confirmDeleteBills(BuildContext context, {int count = 1}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(count == 1 ? 'Delete this bill?' : 'Delete $count bills?'),
      content: Text(
        count == 1
            ? "It's removed from BillBox for good. This can't be undone."
            : "They're removed from BillBox for good. This can't be undone.",
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
