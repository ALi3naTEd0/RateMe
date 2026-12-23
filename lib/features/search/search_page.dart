import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/logging.dart';
import '../../core/services/search_service.dart';
import '../../core/services/service_failure.dart';
import '../../core/utils/clipboard_detector.dart';
import '../../database/database_helper.dart';
import '../../platforms/middleware/deezer_middleware.dart';
import '../../platforms/middleware/discogs_middleware.dart';
import '../../ui/widgets/album_cover.dart';
import '../../ui/widgets/page_layout.dart';
import '../albums/details_page.dart';
import '../albums/saved_album_page.dart';
import '../collection/collection_album.dart';
import '../settings/service_keys_dialog.dart';

typedef AlbumSearch = Future<Map<String, dynamic>?> Function(
    String query, SearchPlatform platform);

/// Finds albums to rate, by name or from a pasted link.
class SearchPage extends StatefulWidget {
  /// Triggered when the saved albums may have changed.
  final Listenable refresh;

  @visibleForTesting
  final AlbumSearch? search;

  const SearchPage({super.key, required this.refresh, this.search});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const _services = {
    SearchPlatform.itunes: 'Apple Music',
    SearchPlatform.spotify: 'Spotify',
    SearchPlatform.deezer: 'Deezer',
    SearchPlatform.discogs: 'Discogs',
  };

  final _controller = TextEditingController();
  Timer? _debounce;

  SearchPlatform _service = SearchPlatform.itunes;
  List<Map<String, dynamic>> _results = [];
  Map<String, CollectionAlbum> _savedById = {};
  Map<String, CollectionAlbum> _savedByName = {};
  bool _loading = false;

  /// Why the last search has no answer, when a service failed.
  ServiceFailure? _failure;

  /// The search on screen, so a slow older answer never replaces a newer one.
  String _query = '';
  int _request = 0;

  @override
  void initState() {
    super.initState();
    widget.refresh.addListener(_loadSaved);
    _loadService();
    _loadSaved();
  }

  @override
  void dispose() {
    widget.refresh.removeListener(_loadSaved);
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadService() async {
    final saved =
        await DatabaseHelper.instance.getSetting('default_search_platform');
    final index = int.tryParse(saved ?? '');
    if (!mounted || index == null || index >= SearchPlatform.values.length) {
      return;
    }
    final service = SearchPlatform.values[index];
    if (_services.containsKey(service)) setState(() => _service = service);
  }

  Future<void> _loadSaved() async {
    try {
      final albums = await CollectionAlbum.loadAll();
      if (!mounted) return;
      setState(() {
        _savedById = {for (final album in albums) album.id: album};
        _savedByName = {
          for (final album in albums)
            if (_year(album.releaseDate).isNotEmpty)
              _nameKey(album.name, album.artist, album.releaseDate): album,
        };
      });
    } catch (e, stack) {
      Logging.severe('Error loading saved albums for search', e, stack);
    }
  }

  static String _year(Object? date) {
    final text = '${date ?? ''}';
    return text.length >= 4 && int.tryParse(text.substring(0, 4)) != null
        ? text.substring(0, 4)
        : '';
  }

  static String _nameKey(String name, String artist, Object? date) =>
      '${name.trim()}|${artist.trim()}|${_year(date)}'.toLowerCase();

  static String _nameOf(Map<String, dynamic> album) =>
      '${album['collectionName'] ?? album['name'] ?? 'Unknown Album'}';

  static String _artistOf(Map<String, dynamic> album) =>
      '${album['artistName'] ?? album['artist'] ?? 'Unknown Artist'}';

  static Object? _dateOf(Map<String, dynamic> album) =>
      album['releaseDate'] ?? album['release_date'];

  /// The album already in the collection, even if it came from other service.
  CollectionAlbum? _savedMatch(Map<String, dynamic> album) =>
      _savedById['${album['collectionId'] ?? album['id']}'] ??
      (_year(_dateOf(album)).isEmpty
          ? null
          : _savedByName[
              _nameKey(_nameOf(album), _artistOf(album), _dateOf(album))]);

  void _useService(SearchPlatform service) {
    if (!mounted || service == _service) return;
    setState(() => _service = service);
    _submit(_controller.text);
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    setState(() {});
    final isLink = _isMusicLink(text);
    _debounce = Timer(
      Duration(milliseconds: isLink ? 200 : 500),
      () => _submit(text),
    );
  }

  void _submit(String text) {
    _debounce?.cancel();
    final query = text.trim();
    _isMusicLink(query) ? _openLink(query) : _search(query);
  }

  static bool _isMusicLink(String text) => const [
        'music.apple.com',
        'itunes.apple.com',
        'apple.co',
        'bandcamp.com',
        '.bandcamp.',
        'spotify.com',
        'open.spotify',
        'deezer.com',
        'discogs.com',
        'rateyourmusic.com',
      ].any(text.toLowerCase().contains);

  Future<void> _search(String query) async {
    final request = ++_request;
    setState(() {
      _query = query;
      _loading = query.isNotEmpty;
      _failure = null;
      if (query.isEmpty) _results = [];
    });
    if (query.isEmpty) return;

    var results = <Map<String, dynamic>>[];
    ServiceFailure? failure;
    try {
      final search = widget.search ??
          (query, service) => SearchService.searchAlbum(query, '',
              platform: service, throwOnFailure: true);
      final answer =
          await search(query, _service).timeout(const Duration(seconds: 30));
      results = List<Map<String, dynamic>>.from(answer?['results'] ?? []);
    } catch (e, stack) {
      Logging.severe('Error performing search', e, stack);
      failure = ServiceFailure.from(_services[_service]!, e);
    }
    if (!mounted || request != _request) return;
    setState(() {
      _results = results;
      _failure = failure;
      _loading = false;
    });
  }

  Future<void> _fixKeys(MusicService service) async {
    await showServiceKeysDialog(context, service);
    if (mounted) _search(_query);
  }

  void _openLink(String link) {
    ClipboardDetector.processManualUrl(
      link,
      onDetected: (text) {
        if (!mounted) return;
        _controller.text = text;
        _search(text);
      },
      onUrlDetected: (url, query) {
        if (!mounted) return;
        _controller.text = url;
        _search(query);
      },
      onSnackBarMessage: (_) {},
      onSearchCompleted: (_) {},
    );
  }

  Future<void> _pasteLink() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (!_isMusicLink(text)) {
      showMessage(context, 'Copy the link of an album first.');
      return;
    }
    _controller.text = text;
    _submit(text);
  }

  void _open(Map<String, dynamic> album) {
    final saved = _savedMatch(album);
    if (saved != null) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => SavedAlbumPage(albumId: saved.id),
      ));
    } else if (album['platform'] == 'discogs') {
      DiscogsMiddleware.showDetailPageWithPreload(context, album);
    } else if (album['platform'] == 'deezer' &&
        album['useDeezerMiddleware'] == true) {
      DeezerMiddleware.showDetailPageWithPreload(context, album);
    } else {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DetailsPage(album: album),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final desktop = isDesktopLayout(context);
    final gutter = EdgeInsets.symmetric(horizontal: pageGutter(context));
    final muted = theme.colorScheme.onSurfaceVariant;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: gutter.copyWith(top: 28),
              sliver: SliverList.list(children: [
                const PageHeader(title: 'Search'),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.search,
                      onChanged: _onChanged,
                      onSubmitted: _submit,
                      decoration: InputDecoration(
                        hintText: 'Album, artist or link',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _controller.text.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close),
                                tooltip: 'Clear',
                                onPressed: () {
                                  _controller.clear();
                                  _submit('');
                                },
                              ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final MapEntry(key: service, value: name)
                        in _services.entries)
                      _ServiceChip(
                        label: name,
                        selected: service == _service,
                        onTap: () {
                          _useService(service);
                          // The next search starts where this one left off.
                          DatabaseHelper.instance.saveSetting(
                              'default_search_platform', '${service.index}');
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 2,
                  child: _loading
                      ? LinearProgressIndicator(
                          color: theme.colorScheme.onSurface,
                          backgroundColor: Colors.transparent,
                        )
                      : null,
                ),
              ]),
            ),
            if (_results.isNotEmpty)
              SliverPadding(
                padding: gutter,
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: desktop ? 560 : 800,
                    mainAxisExtent: desktop ? 97 : 81,
                    crossAxisSpacing: 32,
                  ),
                  itemCount: _results.length,
                  itemBuilder: (context, index) {
                    final album = _results[index];
                    return _ResultRow(
                      title: _nameOf(album),
                      subtitle: [
                        _artistOf(album),
                        if (_year(_dateOf(album)) case final year
                            when year.isNotEmpty)
                          year,
                      ].join(' · '),
                      artworkUrl:
                          '${album['artworkUrl100'] ?? album['artworkUrl'] ?? ''}',
                      coverSize: desktop ? 76 : 60,
                      saved: _savedMatch(album),
                      onTap: () => _open(album),
                    );
                  },
                ),
              ),
            SliverPadding(
              padding: gutter.copyWith(top: 16, bottom: 28),
              sliver: SliverList.list(children: [
                if (_failure case final failure? when !_loading)
                  _FailureNotice(
                    failure: failure,
                    onRetry: () => _search(_query),
                    onFixKeys: _fixKeys,
                  )
                else if (_query.isNotEmpty && !_loading && _results.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 28),
                    child: Text(
                      'Nothing found. Try another service.',
                      style: theme.textTheme.bodyLarge?.copyWith(color: muted),
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: desktop ? 380 : 800),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: Divider.createBorderSide(context),
                      ),
                      leading: const Icon(Icons.link),
                      title: const Text('Paste a link'),
                      subtitle: const Text('Bandcamp, RateYourMusic and more'),
                      onTap: _pasteLink,
                    ),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ServiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
      shape: const StadiumBorder(),
      side: BorderSide(
          color: selected ? scheme.onSurface : scheme.outlineVariant),
      backgroundColor: Colors.transparent,
      selectedColor: scheme.onSurface,
      labelStyle: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: selected ? scheme.surface : scheme.onSurface,
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final String artworkUrl;
  final double coverSize;
  final CollectionAlbum? saved;
  final VoidCallback onTap;

  const _ResultRow({
    required this.title,
    required this.subtitle,
    required this.artworkUrl,
    required this.coverSize,
    required this.saved,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: Divider.createBorderSide(context)),
        ),
        child: Row(
          children: [
            AlbumCover(url: artworkUrl, size: coverSize),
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
            const SizedBox(width: 14),
            if (saved case final album?)
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (album.rating != null)
                    Text(album.ratingLabel,
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontSize: 18, height: 22 / 18)),
                  Text(album.rating == null ? 'Saved' : 'Rated',
                      style: theme.textTheme.bodySmall),
                ],
              )
            else
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: theme.colorScheme.surfaceContainerHighest,
                ),
                child: Text('Rate',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Says that a service failed, and offers the way out of it.
class _FailureNotice extends StatelessWidget {
  final ServiceFailure failure;
  final VoidCallback onRetry;
  final ValueChanged<MusicService> onFixKeys;

  const _FailureNotice({
    required this.failure,
    required this.onRetry,
    required this.onFixKeys,
  });

  @override
  Widget build(BuildContext context) {
    final service = failure.aboutKeys
        ? MusicService.values
            .where((service) => service.name == failure.service)
            .firstOrNull
        : null;

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(failure.message,
                style: Theme.of(context).textTheme.bodyLarge),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: service == null ? onRetry : () => onFixKeys(service),
            child: Text(service == null
                ? 'Try again'
                : failure.kind == FailureKind.noKeys
                    ? 'Add keys'
                    : 'Check keys'),
          ),
        ],
      ),
    );
  }
}
