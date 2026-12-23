import 'package:flutter/material.dart';

import '../../core/models/custom_list.dart';
import '../../core/services/user_data.dart';
import '../../ui/widgets/page_layout.dart';

/// Lets the user name [list] and saves it. Returns whether it was saved.
Future<bool> showEditListDialog(BuildContext context, CustomList list,
    {bool isNew = false}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _EditListDialog(list: list, isNew: isNew),
  );
  return saved ?? false;
}

class _EditListDialog extends StatefulWidget {
  final CustomList list;
  final bool isNew;

  const _EditListDialog({required this.list, required this.isNew});

  @override
  State<_EditListDialog> createState() => _EditListDialogState();
}

class _EditListDialogState extends State<_EditListDialog> {
  late final _name = TextEditingController(text: widget.list.name);
  late final _description =
      TextEditingController(text: widget.list.description);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give the list a name.');
      return;
    }
    final list = widget.list;
    final before = (list.name, list.description);
    list
      ..name = name
      ..description = _description.text.trim()
      ..updatedAt = DateTime.now();
    final saved = await UserData.saveCustomList(list);
    if (!saved) {
      list
        ..name = before.$1
        ..description = before.$2;
    }
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = 'The list could not be saved.');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.isNew ? 'New list' : 'Edit list'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: (_) => _save(),
                  decoration:
                      InputDecoration(hintText: 'Name', errorText: _error),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _description,
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: (_) => _save(),
                  decoration:
                      const InputDecoration(hintText: 'Description (optional)'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _save,
            child: Text(widget.isNew ? 'Create' : 'Save'),
          ),
        ],
      );
}

/// Asks before deleting [list]. Returns whether it was deleted.
Future<bool> confirmDeleteList(BuildContext context, CustomList list) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete this list?'),
      content: Text('“${list.name}” will be deleted. Its albums stay in your '
          'collection.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  final deleted = await UserData.deleteCustomList(list.id);
  if (!deleted && context.mounted) {
    showMessage(context, 'The list could not be deleted.');
  }
  return deleted;
}

/// Asks for a place between 1 and [last], to move something far without
/// dragging it all the way. Returns null when cancelled.
Future<int?> showPositionDialog(
  BuildContext context, {
  required String name,
  required int current,
  required int last,
}) =>
    showDialog<int>(
      context: context,
      builder: (context) {
        var text = '$current';
        void submit() => Navigator.of(context)
            .pop(int.tryParse(text.trim())?.clamp(1, last));

        return AlertDialog(
          title: Text('Move “$name”',
              maxLines: 2, overflow: TextOverflow.ellipsis),
          content: TextFormField(
            initialValue: text,
            autofocus: true,
            keyboardType: TextInputType.number,
            onChanged: (value) => text = value,
            onFieldSubmitted: (_) => submit(),
            decoration: InputDecoration(helperText: 'From 1 to $last'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('Move')),
          ],
        );
      },
    );
