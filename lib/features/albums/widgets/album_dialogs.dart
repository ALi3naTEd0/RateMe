import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/services/logging.dart';
import '../../../core/services/user_data.dart';
import '../../../ui/widgets/dominant_color_picker.dart';
import '../../../ui/widgets/page_layout.dart';
import '../../../ui/widgets/share_widget.dart';
import '../../../core/models/custom_list.dart';

/// Lets the user write about an album. Returns null when cancelled.
Future<String?> showNoteDialog(BuildContext context, String note) =>
    showDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(note: note),
    );

class _NoteDialog extends StatefulWidget {
  final String note;

  const _NoteDialog({required this.note});

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _controller = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Note'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: _controller,
            autofocus: true,
            minLines: 6,
            maxLines: 12,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'What do you think of this album?',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_controller.text),
            child: const Text('Save'),
          ),
        ],
      );
}

/// Lets the user pick one of the colours of the cover, or go back to the
/// automatic one. Calls [onSelect] with null for automatic.
Future<void> showAlbumColorDialog(
  BuildContext context, {
  required List<Color> colors,
  required Color? selected,
  required ValueChanged<Color?> onSelect,
}) =>
    showDialog(
      context: context,
      builder: (context) {
        void choose(Color? color) {
          Navigator.of(context).pop();
          onSelect(color);
        }

        return AlertDialog(
          title: const Text('Album color'),
          content: colors.isEmpty
              ? const Text('No colors were found in this cover.')
              : DominantColorPicker(
                  colors: colors,
                  selected: selected,
                  onSelect: choose,
                ),
          actions: [
            if (selected != null)
              TextButton(
                onPressed: () => choose(null),
                child: const Text('Automatic'),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );

/// Shows every list with a check next to those holding [albumId]. Changes are
/// saved at once. [ensureSaved] puts the album in the collection first.
Future<void> showAddToListDialog(
  BuildContext context, {
  required String albumId,
  required Future<bool> Function() ensureSaved,
}) =>
    showDialog(
      context: context,
      builder: (_) =>
          _AddToListDialog(albumId: albumId, ensureSaved: ensureSaved),
    );

class _AddToListDialog extends StatefulWidget {
  final String albumId;
  final Future<bool> Function() ensureSaved;

  const _AddToListDialog({required this.albumId, required this.ensureSaved});

  @override
  State<_AddToListDialog> createState() => _AddToListDialogState();
}

class _AddToListDialogState extends State<_AddToListDialog> {
  final _filter = TextEditingController();
  List<CustomList>? _lists;
  String? _error;

  /// Changes are written one after another, in the order they were made.
  Future<void> _pending = Future.value();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  bool _holds(CustomList list) => list.albumIds.contains(widget.albumId);

  Future<void> _load() async {
    final lists = await UserData.getOrderedCustomLists();
    if (!mounted) return;
    setState(() => _lists = [
          ...lists.where(_holds),
          ...lists.where((list) => !_holds(list)),
        ]);
  }

  void _set(CustomList list, bool included) {
    setState(() {
      _error = null;
      included
          ? list.albumIds.add(widget.albumId)
          : list.albumIds.remove(widget.albumId);
    });
    _pending = _pending.then((_) async {
      final saved =
          await widget.ensureSaved() && await UserData.saveCustomList(list);
      if (saved || !mounted) return;
      setState(() {
        _error = 'That change could not be saved.';
        included
            ? list.albumIds.remove(widget.albumId)
            : list.albumIds.add(widget.albumId);
      });
    });
  }

  void _create(String name) {
    final list = CustomList(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name,
    );
    _lists!.insert(0, list);
    _filter.clear();
    _set(list, true);
  }

  @override
  Widget build(BuildContext context) {
    final lists = _lists;
    final text = _filter.text.trim();
    final visible = [
      for (final list in lists ?? <CustomList>[])
        if (list.name.toLowerCase().contains(text.toLowerCase())) list,
    ];
    final canCreate = lists != null &&
        text.isNotEmpty &&
        !lists.any((list) => list.name.toLowerCase() == text.toLowerCase());

    return AlertDialog(
      title: const Text('Add to list'),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _filter,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (canCreate) _create(text);
              },
              textCapitalization: TextCapitalization.sentences,
              decoration:
                  const InputDecoration(hintText: 'Find or create a list'),
            ),
            const SizedBox(height: 8),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            Expanded(
              child: lists == null
                  ? const Center(child: CircularProgressIndicator())
                  : Material(
                      color: Colors.transparent,
                      child: ListView(children: [
                        if (canCreate)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('Create “$text”'),
                            trailing: const Padding(
                              padding: EdgeInsets.all(12),
                              child: Icon(Icons.add),
                            ),
                            onTap: () => _create(text),
                          ),
                        for (final list in visible)
                          CheckboxListTile(
                            key: ValueKey(list.id),
                            contentPadding: EdgeInsets.zero,
                            title: Text(list.name),
                            subtitle: Text(list.albumIds.length == 1
                                ? '1 album'
                                : '${list.albumIds.length} albums'),
                            value: _holds(list),
                            onChanged: (value) => _set(list, value ?? false),
                          ),
                        if (lists.isEmpty && !canCreate)
                          const Padding(
                            padding: EdgeInsets.only(top: 12),
                            child: Text('Write a name to create your first '
                                'list.'),
                          ),
                      ]),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

/// Shows a picture that can be saved or shared. [build] makes it, dark or
/// light, with the given key.
Future<void> showShareDialog(
  BuildContext context,
  ShareWidget Function(Key key, bool dark) build,
) async {
  final imageKey = GlobalKey<ShareWidgetState>();
  var dark = true;

  final path = await showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Share as image'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: true, label: Text('Dark')),
                  ButtonSegment(value: false, label: Text('Light')),
                ],
                selected: {dark},
                onSelectionChanged: (value) =>
                    setState(() => dark = value.first),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: build(imageKey, dark),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final navigator = Navigator.of(context);
              final path = await imageKey.currentState?.saveAsImage();
              if (path != null) navigator.pop(path);
            },
            child: Text(Platform.isAndroid ? 'Continue' : 'Save image'),
          ),
        ],
      ),
    ),
  );
  if (path != null && Platform.isAndroid && context.mounted) {
    await _showImageOptions(context, path);
  }
}

Future<void> _showImageOptions(BuildContext context, String path) =>
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.ios_share),
              title: const Text('Share'),
              onTap: () {
                Navigator.of(sheet).pop();
                SharePlus.instance.share(ShareParams(files: [XFile(path)]));
              },
            ),
            ListTile(
              leading: const Icon(Icons.download),
              title: const Text('Save to Downloads'),
              onTap: () async {
                Navigator.of(sheet).pop();
                final name = path.split('/').last;
                String message;
                try {
                  final target = '/storage/emulated/0/Download/$name';
                  await File(path).copy(target);
                  await const MethodChannel('com.example.rateme/media_scanner')
                      .invokeMethod<void>('scanFile', {
                    'path': target
                  }).catchError((Object e) =>
                          Logging.severe('The gallery was not updated: $e'));
                  message = 'Saved to Downloads.';
                } catch (e, stack) {
                  Logging.severe('Error saving the image', e, stack);
                  message = 'The image could not be saved.';
                }
                if (context.mounted) showMessage(context, message);
              },
            ),
          ],
        ),
      ),
    );
