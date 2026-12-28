import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/album_model.dart';
import '../../core/services/logging.dart';
import '../../core/services/theme_service.dart';
import '../../core/services/user_data.dart';
import '../../core/utils/color_utility.dart';
import '../../core/utils/dominant_color.dart';
import '../../database/database_helper.dart';
import '../../platforms/middleware/deezer_middleware.dart';
import '../../ui/widgets/page_layout.dart';
import '../../ui/widgets/share_widget.dart';
import '../search/platform_match_widget.dart';
import 'release_date_lookup.dart';
import 'widgets/album_dialogs.dart';
import 'widgets/album_view.dart';

/// What the page of a saved album and the page of a new one have in common.
abstract class AlbumPageState<T extends StatefulWidget> extends State<T> {
  Album? album;
  List<Track> tracks = [];

  /// Ratings by track id, as they are stored.
  Map<String, double> ratings = {};
  bool loading = true;
  String note = '';

  List<Color> _coverColors = [];
  Color? chosenColor;

  /// Inside the theme that takes its accent from the album, so that the
  /// dialogs opened from here take it too.
  final _tinted = GlobalKey();

  /// Changes are written one after another, in the order they were made.
  Future<void> _pending = Future.value();

  /// The id the album is stored under, known once [findAlbum] is done.
  String get albumId;

  Future<void> findAlbum() async {}

  /// Loads the album, its tracks and its ratings. [fresh] asks the service
  /// again instead of trusting what is stored.
  Future<void> loadAlbum({bool fresh = false});

  /// Puts the album in the collection if it is not there yet.
  Future<bool> ensureSaved();

  /// Entries that only one of the pages has.
  List<Widget> get extraMenuItems => const [];

  Widget? get noTracksAction => null;

  /// What an exported file contains.
  Map<String, dynamic> get exportData => album!.toJson();

  @override
  void setState(VoidCallback fn) {
    // Every page here waits for the database or the network, and the person
    // may have left in the meantime.
    if (mounted) super.setState(fn);
  }

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      await findAlbum();
      await Future.wait([loadAlbum(), _loadNote(), _loadChosenColor()]);
    } catch (e, stack) {
      Logging.severe('Error opening the album', e, stack);
    }
    setState(() => loading = false);
    await refreshColors();
  }

  Future<void> _loadNote() async {
    final saved = await UserData.getAlbumNote(albumId);
    setState(() => note = saved ?? '');
  }

  Future<void> _loadChosenColor() async {
    final saved = await DatabaseHelper.instance.getDominantColor(albumId);
    final value = int.tryParse((saved ?? '').replaceFirst('#', ''), radix: 16);
    if (value != null) {
      setState(() => chosenColor = Color(0xFF000000 | value));
    }
  }

  Future<void> refreshColors() async {
    final url = album?.artworkUrl ?? '';
    if (url.isEmpty) return;
    final colors =
        await getDominantColorsFromUrl(url.replaceAll('100x100', '600x600'));
    setState(() => _coverColors = colors);
  }

  /// The colour the person chose, or else the first lively one of the cover.
  Color get _color =>
      chosenColor ??
      _coverColors
          .where((color) => HSVColor.fromColor(color).saturation >= 0.3)
          .firstOrNull ??
      _coverColors.firstOrNull ??
      const Color(0xFF2A2A2F);

  double get average {
    final rated = ratings.values.where((rating) => rating > 0);
    return rated.isEmpty ? 0 : rated.reduce((a, b) => a + b) / rated.length;
  }

  /// Where the rating of [track] is stored. Old versions of the app used the
  /// position of the track instead of its id.
  String _ratingKey(Track track) {
    final id = track.id.toString();
    if (ratings.containsKey(id)) return id;
    final padded = '${track.position}'.padLeft(3, '0');
    final ids = {for (final track in tracks) track.id.toString()};
    return ratings.keys
            .where((key) =>
                !ids.contains(key) &&
                (key == '${track.position}' || key.endsWith(padded)))
            .firstOrNull ??
        id;
  }

  double _ratingOf(Track track) => ratings[_ratingKey(track)] ?? 0;

  void _rate(Track track, double rating) {
    final key = _ratingKey(track);
    if (ratings[key] == rating) return;
    setState(() => ratings[key] = rating);
    _pending = _pending.then((_) async {
      final saved = await ensureSaved() &&
          await UserData.saveRating(albumId, key, rating);
      if (!saved && mounted) {
        showMessage(context, 'That rating could not be saved.');
      }
    });
  }

  Future<void> _editNote() async {
    final text = await showNoteDialog(_tinted.currentContext!, note);
    if (text == null || text == note) return;
    // Without a note there is no reason to keep the album.
    final saved = (text.trim().isEmpty || await ensureSaved()) &&
        await UserData.saveAlbumNote(albumId, text);
    if (saved) {
      setState(() => note = text);
    } else if (mounted) {
      showMessage(context, 'The note could not be saved.');
    }
  }

  void _chooseColor() => showAlbumColorDialog(
        context,
        colors: _coverColors,
        selected: chosenColor,
        onSelect: (color) {
          setState(() => chosenColor = color);
          saveChosenColor();
        },
      );

  /// Does nothing while the album is not in the collection.
  Future<void> saveChosenColor() => DatabaseHelper.instance.saveDominantColor(
      albumId,
      switch (chosenColor) {
        null => '',
        final color => ColorUtility.colorToHex(color),
      });

  void _share() => showShareDialog(
        _tinted.currentContext!,
        (key, dark) => ShareWidget(
          key: key,
          album: album!.toJson(),
          tracks: [
            for (final track in tracks)
              Track(
                id: track.id,
                name: track.name,
                position: track.position,
                durationMs: track.durationMs,
                metadata: {...track.metadata, 'rating': _ratingOf(track)},
              ),
          ],
          averageRating: average,
          selectedDominantColor: _color,
          exportDarkTheme: dark,
        ),
      );

  Future<void> reload() async {
    setState(() => loading = true);
    await _pending;
    try {
      await loadAlbum(fresh: true);
    } catch (e, stack) {
      Logging.severe('Error refreshing the album', e, stack);
    }
    setState(() => loading = false);
    refreshColors();
  }

  Future<void> _refreshReleaseDate() async {
    showMessage(context, 'Checking the release date…');
    final date = await lookUpReleaseDate(album!, albumId);
    if (!mounted) return;
    if (date == null) {
      showMessage(context, 'No release date was found.');
      return;
    }
    setState(() => album = album!.copyWith(releaseDate: date));
    final db = await DatabaseHelper.instance.database;
    await db.update(
      'albums',
      {'release_date': DateFormat('yyyy-MM-dd').format(date)},
      where: 'id = ?',
      whereArgs: [albumId],
    );
    if (mounted) showMessage(context, 'Released $_releaseDate.');
  }

  Future<void> _fixCover() async {
    showMessage(context, 'Looking for the cover…');
    String? url;
    try {
      url = await DeezerMiddleware.fetchCoverArtWithFallback(
          '${album!.id}', album!.name, album!.artist);
    } catch (e, stack) {
      Logging.severe('Error looking for the cover', e, stack);
    }
    if (!mounted) return;
    if (url == null || url.isEmpty) {
      showMessage(context, 'No cover was found.');
      return;
    }
    setState(() => album = album!.copyWith(artworkUrl: url));
    final db = await DatabaseHelper.instance.database;
    await db.update('albums', {'artwork_url': url},
        where: 'id = ?', whereArgs: [albumId]);
    if (mounted) showMessage(context, 'Cover updated.');
    refreshColors();
  }

  Future<void> _openRateYourMusic() async {
    final uri = album!.url.contains('rateyourmusic.com')
        ? Uri.parse(album!.url)
        : Uri.https('rateyourmusic.com', '/search', {
            'searchterm': '${album!.artist} ${album!.name}',
            'searchtype': 'l',
          });
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e, stack) {
      Logging.severe('Error opening RateYourMusic', e, stack);
      if (mounted) showMessage(context, 'RateYourMusic could not be opened.');
    }
  }

  /// The release date, or null when all there is is a placeholder.
  DateTime? get _knownDate {
    final date = album?.releaseDate;
    return date == null || date.year <= 1 || date == DateTime(2000)
        ? null
        : date;
  }

  String get _releaseDate => switch (_knownDate) {
        null => '',
        // Services that only know the year say 1 January.
        DateTime(month: 1, day: 1, :final year) => '$year',
        final date => DateFormat('d MMMM yyyy').format(date),
      };

  static String _length(int milliseconds) {
    final minutes = (milliseconds / 60000).round();
    return minutes < 60
        ? '$minutes min'
        : '${minutes ~/ 60} h ${minutes % 60} min';
  }

  @override
  Widget build(BuildContext context) {
    final album = this.album;
    final length = tracks.fold(0, (sum, track) => sum + track.durationMs);

    final theme = Theme.of(context);

    final view = AlbumView(
      key: _tinted,
      color: _color,
      artworkUrl: album?.artworkUrl ?? '',
      title: album?.name ?? '',
      artist: album?.artist ?? '',
      facts: [
        if (_releaseDate.isNotEmpty) _releaseDate,
        if (tracks.isNotEmpty)
          tracks.length == 1 ? '1 track' : '${tracks.length} tracks',
        if (length > 0) _length(length),
      ],
      average: average,
      tracks: tracks,
      ratingOf: _ratingOf,
      onRate: _rate,
      loading: loading,
      emptyState: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(album == null
              ? 'This album could not be opened.'
              : 'No tracks were found.'),
          const SizedBox(height: 12),
          noTracksAction ??
              OutlinedButton(
                onPressed: reload,
                child: const Text('Try again'),
              ),
        ],
      ),
      hasNote: note.trim().isNotEmpty,
      onAddToList: () {
        if (album == null) return;
        showAddToListDialog(_tinted.currentContext!,
            albumId: albumId, ensureSaved: ensureSaved);
      },
      onNote: album == null ? () {} : _editNote,
      onShare: album == null ? () {} : _share,
      menu: album == null
          ? const []
          : [
              albumMenuItem(
                  Icons.palette_outlined, 'Album color', _chooseColor),
              albumMenuItem(Icons.refresh, 'Refresh album', reload),
              albumMenuItem(Icons.event_outlined, 'Check release date',
                  _refreshReleaseDate),
              if (album.platform.toLowerCase() == 'deezer')
                albumMenuItem(Icons.image_outlined, 'Fix cover', _fixCover),
              albumMenuItem(Icons.save_alt, 'Export album',
                  () => UserData.exportAlbum(exportData)),
              ...extraMenuItems,
            ],
      links: album == null || loading ? null : _links(album),
      footer: note.trim().isEmpty ? null : _note(),
    );
    return Theme(data: _tint(theme), child: view);
  }

  /// The app theme with the colour of the album as its accent.
  ThemeData _tint(ThemeData theme) => ThemeService.themeFor(theme.brightness,
      ColorUtility.readableOn(_color, theme.colorScheme.surface, 3));

  TextStyle? get _muted => Theme.of(context)
      .textTheme
      .bodyMedium
      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  Widget _note() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Note', style: _muted),
          const SizedBox(height: 4),
          SelectableText(note, style: Theme.of(context).textTheme.bodyLarge),
        ],
      );

  Widget _links(Album album) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The colours depend on where the links are shown.
          Builder(
            builder: (context) => Text('Listen on',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Transform.translate(
            // Lines the icons up with the text.
            offset: const Offset(-8, 0),
            child: PlatformMatchWidget(
                album: album,
                albumId: albumId,
                showTitle: false,
                buttonSize: 44),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _openRateYourMusic,
            child: const Text('Rate on RateYourMusic'),
          ),
        ],
      );
}

Widget albumMenuItem(IconData icon, String label, VoidCallback onTap) =>
    MenuItemButton(
      leadingIcon: Icon(icon, size: 20),
      onPressed: onTap,
      child: Text(label),
    );

/// The tracks inside the data of an album, whichever service it came from.
List<Track> tracksFromAlbumData(Map<String, dynamic> album) {
  final list = album['tracks'];
  if (list is! List) return [];
  final id = album['id'] ?? album['collectionId'];
  return [
    for (final (i, track) in list.indexed)
      if (track is Map<String, dynamic>)
        Track(
          id: track['trackId'] ??
              track['id'] ??
              (id is int
                  ? id * 1000 + i + 1
                  : '$id${'${i + 1}'.padLeft(3, '0')}'),
          name: track['trackName'] ??
              track['name'] ??
              track['title'] ??
              'Track ${i + 1}',
          position: _toInt(track['trackNumber'] ?? track['position']) ?? i + 1,
          durationMs: _toInt(track['trackTimeMillis'] ??
                  track['durationMs'] ??
                  track['duration_ms']) ??
              0,
          // Older versions kept the original data one level down.
          metadata: {
            ...track,
            if (track['metadata'] case final Map<String, dynamic> original)
              ...original,
          }
            ..remove('metadata')
            ..remove('rating'),
        ),
  ];
}

int? _toInt(Object? value) => switch (value) {
      num() => value.round(),
      String() => int.tryParse(value),
      _ => null,
    };

/// The disc a track belongs to, under the name each service gives it.
Object? _disc(Track track) =>
    track.metadata['disc_number'] ??
    track.metadata['discNumber'] ??
    track.metadata['disk_number'] ??
    track.metadata['disc'] ??
    track.metadata['diskNumber'];

bool knowsDiscs(List<Track> tracks) =>
    tracks.any((track) => _disc(track) != null);

/// Orders [tracks] by disc and position.
void sortTracks(List<Track> tracks) => tracks.sort((a, b) {
      final disc = (_toInt(_disc(a)) ?? 1).compareTo(_toInt(_disc(b)) ?? 1);
      return disc != 0 ? disc : a.position.compareTo(b.position);
    });
