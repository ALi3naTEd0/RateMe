import 'package:flutter/material.dart';

import '../../core/models/custom_list.dart';
import '../../core/services/logging.dart';
import '../../core/services/user_data.dart';
import '../../ui/widgets/album_cover.dart';
import '../../ui/widgets/page_layout.dart';
import '../collection/collection_album.dart';
import 'list_dialogs.dart';
import 'list_page.dart';

/// Every list the user has made.
class ListsPage extends StatefulWidget {
  /// Triggered when lists or albums may have changed.
  final Listenable refresh;

  const ListsPage({super.key, required this.refresh});

  @override
  State<ListsPage> createState() => _ListsPageState();
}

class _ListsPageState extends State<ListsPage> {
  final _search = TextEditingController();

  /// Every list in the user's order. Null while loading.
  List<CustomList>? _lists;
  Map<String, String> _covers = {};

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
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final lists = await UserData.getOrderedCustomLists();
      final albums = await CollectionAlbum.loadAll();
      if (!mounted) return;
      setState(() {
        _lists = lists;
        _covers = {for (final album in albums) album.id: album.artworkUrl};
      });
    } catch (e, stack) {
      Logging.severe('Error loading the lists', e, stack);
      if (mounted) setState(() => _lists ??= []);
    }
  }

  void _open(CustomList list) => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ListPage(list: list, refresh: widget.refresh)));

  Future<void> _create() async {
    final list = CustomList(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: '',
    );
    if (!await showEditListDialog(context, list, isNew: true)) return;
    if (!mounted) return;
    _search.clear();
    setState(() => _lists = [...?_lists, list]);
    _open(list);
  }

  Future<void> _edit(CustomList list) async {
    if (await showEditListDialog(context, list) && mounted) setState(() {});
  }

  Future<void> _delete(CustomList list) async {
    if (await confirmDeleteList(context, list)) _load();
  }

  void _move(int from, int to) {
    if (from == to) return;
    setState(() => _lists!.insert(to, _lists!.removeAt(from)));
    UserData.saveCustomListOrder([for (final list in _lists!) list.id]);
  }

  Future<void> _moveTo(CustomList list) async {
    final from = _lists!.indexOf(list);
    final to = await showPositionDialog(context,
        name: list.name, current: from + 1, last: _lists!.length);
    if (to != null) _move(from, to - 1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyLarge
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final gutter = EdgeInsets.symmetric(horizontal: pageGutter(context));
    final lists = _lists;
    final query = _search.text.trim().toLowerCase();
    final visible = [
      for (final list in lists ?? <CustomList>[])
        if ('${list.name} ${list.description}'.toLowerCase().contains(query))
          list,
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: gutter.copyWith(top: 28, bottom: 12),
              sliver: SliverList.list(children: [
                PageHeader(
                  title: 'Lists',
                  actions: [
                    FilledButton(
                      onPressed: lists == null ? null : _create,
                      child: const Text('New list'),
                    ),
                  ],
                ),
                if (lists != null && lists.length > 10) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: TextField(
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Find a list',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close),
                                  tooltip: 'Clear',
                                  onPressed: () => setState(_search.clear),
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (lists != null && visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Text(
                      lists.isEmpty
                          ? 'Group albums any way you like: a genre, a year, '
                              'your favourites.'
                          : 'No lists match your search.',
                      style: muted,
                    ),
                  ),
              ]),
            ),
            SliverPadding(
              padding: gutter.copyWith(bottom: 28),
              sliver: SliverReorderableList(
                itemCount: visible.length,
                onReorderItem: _move,
                itemBuilder: (context, index) {
                  final list = visible[index];
                  final count = list.albumIds.length;
                  return OrderedRow(
                    key: ValueKey(list.id),
                    index: index,
                    // Dragging only makes sense with every list in sight.
                    canDrag: query.isEmpty,
                    leading: _ListCover(urls: [
                      for (final id in list.albumIds)
                        if (_covers[id] case final url? when url.isNotEmpty)
                          url,
                    ]),
                    title: list.name,
                    subtitle: [
                      count == 1 ? '1 album' : '$count albums',
                      if (list.description.isNotEmpty) list.description,
                    ].join(' · '),
                    onTap: () => _open(list),
                    menu: [
                      MenuItemButton(
                        onPressed: () => _edit(list),
                        child: const Text('Edit'),
                      ),
                      MenuItemButton(
                        onPressed: () => _moveTo(list),
                        child: const Text('Move to position…'),
                      ),
                      MenuItemButton(
                        onPressed: () => _delete(list),
                        child: const Text('Delete'),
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

/// Four covers of a list, or one when it has fewer.
class _ListCover extends StatelessWidget {
  final List<String> urls;

  const _ListCover({required this.urls});

  @override
  Widget build(BuildContext context) {
    if (urls.length < 4) {
      return AlbumCover(url: urls.firstOrNull ?? '', size: 56);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox.square(
        dimension: 56,
        child: Wrap(children: [
          for (final url in urls.take(4))
            AlbumCover(url: url, size: 28, rounded: false),
        ]),
      ),
    );
  }
}

/// A row that can be opened, dragged to another place and has its own menu.
class OrderedRow extends StatelessWidget {
  final int index;
  final int? number;
  final bool canDrag;
  final Widget leading;
  final String title;
  final String subtitle;
  final String? value;
  final VoidCallback onTap;
  final List<Widget> menu;

  const OrderedRow({
    super.key,
    required this.index,
    this.number,
    this.canDrag = true,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.value,
    required this.onTap,
    required this.menu,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return Material(
      color: theme.colorScheme.surface,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 77),
          decoration: BoxDecoration(
            border: Border(bottom: Divider.createBorderSide(context)),
          ),
          child: Row(
            children: [
              if (number != null)
                SizedBox(
                  width: 32,
                  child: Text('$number',
                      maxLines: 1,
                      softWrap: false,
                      style:
                          theme.textTheme.bodyMedium?.copyWith(color: muted)),
                ),
              leading,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            theme.textTheme.bodyMedium?.copyWith(color: muted)),
                  ],
                ),
              ),
              if (value != null) ...[
                const SizedBox(width: 12),
                Text(value!,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontSize: 18, height: 22 / 18)),
              ],
              MenuAnchor(
                menuChildren: menu,
                builder: (context, controller, _) => IconButton(
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  tooltip: 'More',
                  color: muted,
                  icon: const Icon(Icons.more_horiz),
                ),
              ),
              if (canDrag)
                ReorderableDragStartListener(
                  index: index,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 12),
                      child: Icon(Icons.drag_handle,
                          color: muted, semanticLabel: 'Drag to move'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
