import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/services/logging.dart';
import '../../core/services/user_data.dart';
import '../../database/database_helper.dart';
import '../../ui/widgets/album_cover.dart';
import '../../ui/widgets/page_layout.dart';
import '../albums/saved_album_page.dart';
import 'collection_album.dart';

/// How the collection is ordered. The position of each value is what gets
/// saved in the settings, so new ones go at the end.
enum CollectionSort {
  custom('My order'),
  nameAsc('Title A–Z'),
  nameDesc('Title Z–A'),
  artistAsc('Artist A–Z'),
  artistDesc('Artist Z–A'),
  ratingDesc('Highest rated'),
  ratingAsc('Lowest rated'),
  recent('Recently rated');

  const CollectionSort(this.label);
  final String label;

  static const _setting = 'ratings_sort_order';

  /// The order in which the options are offered.
  static const menu = [
    recent,
    ratingDesc,
    ratingAsc,
    artistAsc,
    artistDesc,
    nameAsc,
    nameDesc,
    custom,
  ];

  List<CollectionAlbum> apply(List<CollectionAlbum> albums) {
    int text(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
    // Albums without a rating always go last.
    int nullsLast<T extends Comparable<Object>>(T? a, T? b, int direction) =>
        switch ((a, b)) {
          (null, null) => 0,
          (null, _) => 1,
          (_, null) => -1,
          (final a?, final b?) => a.compareTo(b) * direction,
        };

    final compare = switch (this) {
      custom => null,
      nameAsc => (CollectionAlbum a, CollectionAlbum b) => text(a.name, b.name),
      nameDesc => (CollectionAlbum a, CollectionAlbum b) =>
          text(b.name, a.name),
      artistAsc => (CollectionAlbum a, CollectionAlbum b) =>
          text(a.artist, b.artist),
      artistDesc => (CollectionAlbum a, CollectionAlbum b) =>
          text(b.artist, a.artist),
      ratingDesc => (CollectionAlbum a, CollectionAlbum b) =>
          nullsLast<num>(a.rating, b.rating, -1),
      ratingAsc => (CollectionAlbum a, CollectionAlbum b) =>
          nullsLast<num>(a.rating, b.rating, 1),
      recent => (CollectionAlbum a, CollectionAlbum b) =>
          nullsLast<DateTime>(a.lastRated, b.lastRated, -1),
    };
    if (compare == null) return albums;

    // Equal albums keep the user's own order.
    final position = {for (final (i, a) in albums.indexed) a.id: i};
    return [...albums]..sort((a, b) {
        final result = compare(a, b);
        return result != 0 ? result : position[a.id]! - position[b.id]!;
      });
  }

  static Future<CollectionSort> load() async {
    final saved = await DatabaseHelper.instance.getSetting(_setting);
    final index = int.tryParse(saved ?? '') ?? -1;
    return index >= 0 && index < values.length ? values[index] : recent;
  }

  Future<void> save() =>
      DatabaseHelper.instance.saveSetting(_setting, '$index');
}

/// The home of the app: every saved album, as a wall of covers.
class CollectionPage extends StatefulWidget {
  /// Triggered when the saved albums may have changed.
  final Listenable refresh;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenSearch;

  const CollectionPage({
    super.key,
    required this.refresh,
    required this.onOpenSettings,
    required this.onOpenSearch,
  });

  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  final _search = TextEditingController();
  final _scroll = ScrollController();

  /// Every album, in the user's own order. Null while loading.
  List<CollectionAlbum>? _albums;
  List<CollectionAlbum> _sorted = [];
  CollectionSort _sort = CollectionSort.custom;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.refresh.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.refresh.removeListener(_load);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final sort = _albums == null ? await CollectionSort.load() : _sort;
      final albums = await CollectionAlbum.loadAll();
      if (!mounted) return;
      setState(() {
        _failed = false;
        _sort = sort;
        _albums = albums;
        _sorted = sort.apply(albums);
      });
    } catch (e, stack) {
      Logging.severe('Error loading the collection', e, stack);
      if (mounted) setState(() => _failed = _albums == null);
    }
  }

  void _useSort(CollectionSort sort) {
    setState(() {
      _sort = sort;
      _sorted = sort.apply(_albums!);
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    sort.save();
  }

  List<CollectionAlbum> get _visible {
    final words = _search.text.toLowerCase().split(' ');
    return [
      for (final album in _sorted)
        if (words.every('${album.name} ${album.artist}'.toLowerCase().contains))
          album,
    ];
  }

  void _open(CollectionAlbum album) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => SavedAlbumPage(albumId: album.id)),
      );

  Future<void> _rearrange() async {
    final order = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(builder: (_) => ReorderAlbumsPage(albums: _albums!)),
    );
    if (order == null) return;
    final saved = await UserData.saveAlbumOrder(order);
    if (!mounted) return;
    if (!saved) showMessage(context, 'The new order could not be saved.');
    _load();
  }

  static String _count(int albums) {
    final digits = '$albums'.replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'), (match) => '${match[1]},');
    return '$digits ${albums == 1 ? 'album' : 'albums'}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final desktop = isDesktopLayout(context);
    final gutter = EdgeInsets.symmetric(horizontal: pageGutter(context));
    final muted = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final albums = _albums;
    final visible = _visible;

    final search = TextField(
      controller: _search,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Album or artist',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Clear',
                onPressed: () => setState(_search.clear),
              ),
      ),
    );
    final sort = _SortButton(
      selected: _sort,
      onSelected: _useSort,
      onRearrange: _rearrange,
    );
    final count = Text(_count(visible.length), style: muted);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Scrollbar(
          controller: _scroll,
          child: CustomScrollView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: gutter.copyWith(top: 28),
                sliver: SliverList.list(
                  children: [
                    if (desktop)
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 24,
                        runSpacing: 12,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Collection',
                                style: theme.textTheme.headlineLarge,
                              ),
                              const SizedBox(width: 20),
                              if (albums != null && albums.isNotEmpty) count,
                            ],
                          ),
                          if (albums != null && albums.isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                sort,
                                const SizedBox(width: 20),
                                SizedBox(width: 280, child: search),
                              ],
                            ),
                        ],
                      )
                    else ...[
                      PageHeader(
                        title: 'Collection',
                        actions: [
                          IconButton(
                            icon: const Icon(Icons.tune),
                            tooltip: 'Settings',
                            onPressed: widget.onOpenSettings,
                          ),
                        ],
                      ),
                      if (albums != null && albums.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        search,
                        const SizedBox(height: 4),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [sort, count],
                        ),
                      ],
                    ],
                    SizedBox(height: desktop ? 28 : 8),
                  ],
                ),
              ),
              if (_failed)
                _message(
                    'Your collection could not be opened.', 'Try again', _load)
              else if (albums == null)
                const SliverToBoxAdapter()
              else if (albums.isEmpty)
                _message('Albums you rate will appear here.', 'Find an album',
                    widget.onOpenSearch)
              else if (visible.isEmpty)
                _message('No albums match your search.')
              else
                SliverPadding(
                  padding: gutter.copyWith(bottom: desktop ? 48 : 28),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) => SliverGrid.builder(
                      gridDelegate: _CoverGrid(
                        columns: desktop
                            ? ((constraints.crossAxisExtent + 24) / (168 + 24))
                                .floor()
                                .clamp(1, 12)
                            : (constraints.crossAxisExtent / 180)
                                .round()
                                .clamp(2, 6),
                        gap: desktop ? 24 : 16,
                        rowGap: desktop ? 32 : 24,
                        // Room for the two lines of text, larger if the
                        // person uses larger letters.
                        textHeight:
                            10 + MediaQuery.textScalerOf(context).scale(44),
                      ),
                      itemCount: visible.length,
                      itemBuilder: (context, index) => _AlbumTile(
                        key: ValueKey(visible[index].id),
                        album: visible[index],
                        onTap: () => _open(visible[index]),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _message(String text, [String? action, VoidCallback? onAction]) {
    final theme = Theme.of(context);
    return SliverPadding(
      padding:
          EdgeInsets.symmetric(horizontal: pageGutter(context), vertical: 24),
      sliver: SliverList.list(children: [
        Text(text,
            style: theme.textTheme.bodyLarge
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        if (action != null) ...[
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: onAction, child: Text(action)),
          ),
        ],
      ]),
    );
  }
}

/// Square covers with a fixed amount of room for text underneath.
class _CoverGrid extends SliverGridDelegate {
  final int columns;
  final double gap;
  final double rowGap;
  final double textHeight;

  const _CoverGrid({
    required this.columns,
    required this.gap,
    required this.rowGap,
    required this.textHeight,
  });

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final side = (constraints.crossAxisExtent - gap * (columns - 1)) / columns;
    return SliverGridRegularTileLayout(
      crossAxisCount: columns,
      crossAxisStride: side + gap,
      mainAxisStride: side + textHeight + rowGap,
      childCrossAxisExtent: side,
      childMainAxisExtent: side + textHeight,
      reverseCrossAxis: false,
    );
  }

  @override
  bool shouldRelayout(_CoverGrid old) =>
      old.columns != columns ||
      old.gap != gap ||
      old.rowGap != rowGap ||
      old.textHeight != textHeight;
}

class _AlbumTile extends StatelessWidget {
  final CollectionAlbum album;
  final VoidCallback onTap;

  const _AlbumTile({super.key, required this.album, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AlbumCover(url: album.artworkUrl),
            const SizedBox(height: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    album.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          album.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        album.ratingLabel,
                        style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 17,
                            height: 22 / 17,
                            fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SortButton extends StatelessWidget {
  final CollectionSort selected;
  final ValueChanged<CollectionSort> onSelected;
  final VoidCallback onRearrange;

  const _SortButton({
    required this.selected,
    required this.onSelected,
    required this.onRearrange,
  });

  @override
  Widget build(BuildContext context) => MenuAnchor(
        menuChildren: [
          for (final sort in CollectionSort.menu)
            MenuItemButton(
              trailingIcon: Icon(
                Icons.check,
                size: 20,
                color: sort == selected ? null : Colors.transparent,
              ),
              onPressed: () => onSelected(sort),
              child: Text(sort.label),
            ),
          if (selected == CollectionSort.custom) ...[
            const Divider(),
            MenuItemButton(
              onPressed: onRearrange,
              child: const Text('Change my order…'),
            ),
          ],
        ],
        builder: (context, menu, _) => TextButton.icon(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          icon: const Icon(Icons.swap_vert, size: 20),
          label: Text(selected.label),
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        ),
      );
}

/// Lets the user drag albums into their own order.
class ReorderAlbumsPage extends StatefulWidget {
  final List<CollectionAlbum> albums;

  const ReorderAlbumsPage({super.key, required this.albums});

  @override
  State<ReorderAlbumsPage> createState() => _ReorderAlbumsPageState();
}

class _ReorderAlbumsPageState extends State<ReorderAlbumsPage> {
  late final _albums = [...widget.albums];

  @override
  Widget build(BuildContext context) {
    final gutter = EdgeInsets.symmetric(horizontal: pageGutter(context));

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: gutter.copyWith(top: 28, bottom: 12),
              child: PageHeader(
                title: 'My order',
                onBack: Navigator.of(context).pop,
                actions: [
                  FilledButton(
                    onPressed: () => Navigator.of(context)
                        .pop([for (final album in _albums) album.id]),
                    child: const Text('Save'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ReorderableListView.builder(
                padding: gutter.copyWith(bottom: 28),
                buildDefaultDragHandles: false,
                itemCount: _albums.length,
                onReorderItem: (from, to) =>
                    setState(() => _albums.insert(to, _albums.removeAt(from))),
                itemBuilder: (context, index) {
                  final album = _albums[index];
                  return Material(
                    key: ValueKey(album.id),
                    color: Colors.transparent,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: AlbumCover(url: album.artworkUrl, size: 48),
                      title: Text(album.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(album.artist,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: ReorderableDragStartListener(
                        index: index,
                        child: const Padding(
                          padding: EdgeInsets.all(12),
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                    ),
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
