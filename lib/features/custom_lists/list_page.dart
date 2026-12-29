import 'package:flutter/material.dart';

import '../../core/models/custom_list.dart';
import '../../core/services/logging.dart';
import '../../core/services/user_data.dart';
import '../../ui/widgets/album_cover.dart';
import '../../ui/widgets/page_layout.dart';
import '../../ui/widgets/share_widget.dart';
import '../albums/saved_album_page.dart';
import '../albums/widgets/album_dialogs.dart';
import '../collection/collection_album.dart';
import 'list_dialogs.dart';
import 'lists_page.dart';

/// The albums of one list.
class ListPage extends StatefulWidget {
  final CustomList list;

  /// Triggered when lists or albums may have changed.
  final Listenable refresh;

  const ListPage({super.key, required this.list, required this.refresh});

  @override
  State<ListPage> createState() => _ListPageState();
}

class _ListPageState extends State<ListPage> {
  CustomList get _list => widget.list;

  /// Null while loading.
  List<CollectionAlbum>? _albums;

  @override
  void initState() {
    super.initState();
    widget.refresh.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.refresh.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    List<CollectionAlbum>? albums;
    try {
      // The list can change from the page of any album.
      final saved = (await UserData.getCustomLists())
          .where((list) => list.id == _list.id)
          .firstOrNull;
      if (saved != null) {
        _list
          ..name = saved.name
          ..description = saved.description
          ..albumIds = saved.albumIds;
      }
      albums = await CollectionAlbum.loadList(_list.id);
    } catch (e, stack) {
      Logging.severe('Error loading the list', e, stack);
    }
    if (mounted) setState(() => _albums = albums ?? _albums ?? []);
  }

  /// Saves the albums in the order they are on screen.
  Future<void> _save() async {
    final shown = {for (final album in _albums!) album.id};
    _list
      ..albumIds = [
        ...shown,
        // Albums that could not be loaded keep their place in the list.
        ..._list.albumIds.where((id) => !shown.contains(id) && id != _removed),
      ]
      ..updatedAt = DateTime.now();
    if (!await UserData.saveCustomList(_list) && mounted) {
      showMessage(context, 'That change could not be saved.');
    }
  }

  String? _removed;

  void _move(int from, int to) {
    if (from == to) return;
    setState(() => _albums!.insert(to, _albums!.removeAt(from)));
    _save();
  }

  Future<void> _moveTo(int index) async {
    final to = await showPositionDialog(context,
        name: _albums![index].name, current: index + 1, last: _albums!.length);
    if (to != null) _move(index, to - 1);
  }

  void _remove(int index) {
    final album = _albums![index];
    setState(() => _albums!.removeAt(index));
    _removed = album.id;
    _save();
    _removed = null;
    showMessage(context, 'Removed “${album.name}”.', onUndo: () {
      if (!mounted) return;
      setState(() => _albums!.insert(index.clamp(0, _albums!.length), album));
      _save();
    });
  }

  Future<void> _open(CollectionAlbum album) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SavedAlbumPage(albumId: album.id)),
    );
    _load();
  }

  void _share() => showShareDialog(
        context,
        (key, dark) => ShareWidget(
          key: key,
          // Names the file after the list.
          album: {'artistName': 'RateMe', 'collectionName': _list.name},
          title: _list.name,
          exportDarkTheme: dark,
          albums: [
            for (final album in _albums!)
              {
                'collectionName': album.name,
                'artistName': album.artist,
                'artworkUrl100': album.artworkUrl,
                'averageRating': album.rating,
              },
          ],
        ),
      );

  Future<void> _edit() async {
    if (await showEditListDialog(context, _list) && mounted) setState(() {});
  }

  Future<void> _delete() async {
    if (await confirmDeleteList(context, _list) && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyLarge
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final gutter = EdgeInsets.symmetric(horizontal: pageGutter(context));
    final albums = _albums;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: gutter.copyWith(top: 28, bottom: 12),
              sliver: SliverList.list(children: [
                PageHeader(
                  title: _list.name,
                  onBack: Navigator.of(context).pop,
                  actions: [
                    if (albums != null && albums.isNotEmpty)
                      IconButton(
                        onPressed: _share,
                        tooltip: 'Share as image',
                        icon: const Icon(Icons.ios_share),
                      ),
                    MenuAnchor(
                      menuChildren: [
                        MenuItemButton(
                          onPressed: _edit,
                          child: const Text('Edit list'),
                        ),
                        MenuItemButton(
                          onPressed: _delete,
                          child: const Text('Delete list'),
                        ),
                      ],
                      builder: (context, controller, _) => IconButton(
                        onPressed: () => controller.isOpen
                            ? controller.close()
                            : controller.open(),
                        tooltip: 'More',
                        icon: const Icon(Icons.more_horiz),
                      ),
                    ),
                  ],
                ),
                if (_list.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(_list.description, style: muted),
                ],
                if (albums != null && albums.isEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    'This list is empty. Open an album and choose '
                    '“Add to list”.',
                    style: muted,
                  ),
                ],
              ]),
            ),
            if (albums != null)
              SliverPadding(
                padding: gutter.copyWith(bottom: 28),
                sliver: SliverReorderableList(
                  itemCount: albums.length,
                  onReorderItem: _move,
                  itemBuilder: (context, index) {
                    final album = albums[index];
                    return OrderedRow(
                      key: ValueKey(album.id),
                      index: index,
                      number: index + 1,
                      leading: AlbumCover(url: album.artworkUrl, size: 56),
                      title: album.name,
                      subtitle: album.artist,
                      value: album.ratingLabel,
                      onTap: () => _open(album),
                      menu: [
                        MenuItemButton(
                          onPressed: () => _moveTo(index),
                          child: const Text('Move to position…'),
                        ),
                        MenuItemButton(
                          onPressed: () => _remove(index),
                          child: const Text('Remove from list'),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
