import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/models/album_model.dart';
import '../../core/services/search_service.dart';
import '../../core/services/user_data.dart';
import '../../core/utils/album_identity.dart';
import '../../database/database_helper.dart';
import '../../platforms/platform_service_factory.dart';
import '../../ui/widgets/page_layout.dart';
import 'album_page_state.dart';

/// An album of the collection.
class SavedAlbumPage extends StatefulWidget {
  final String albumId;

  const SavedAlbumPage({super.key, required this.albumId});

  @override
  State<SavedAlbumPage> createState() => _SavedAlbumPageState();
}

class _SavedAlbumPageState extends AlbumPageState<SavedAlbumPage> {
  Map<String, dynamic> _data = {};

  @override
  String get albumId => widget.albumId;

  @override
  Map<String, dynamic> get exportData => {
        ..._data,
        'tracks': [for (final track in tracks) track.toJson()]
      };

  @override
  Future<bool> ensureSaved() async => true;

  @override
  Future<void> loadAlbum({bool fresh = false}) async {
    final db = DatabaseHelper.instance;
    final rows = await (await db.database)
        .query('albums', where: 'id = ?', whereArgs: [albumId]);
    if (rows.isEmpty) return;

    _data = _albumData(rows.first);
    var album = Album.fromJson(_data);
    if (!_data.containsKey('releaseDate')) {
      album = album.copyWith(releaseDate: DateTime(1));
    }
    final ratings = {
      for (final row in await db.getRatingsForAlbum(albumId))
        row['track_id'].toString(): (row['rating'] as num).toDouble(),
    };
    // Shows the cover and the title while the tracks load.
    setState(() {
      this.album = album;
      this.ratings = ratings;
    });

    final tracks = await _loadTracks(album, fresh: fresh);
    setState(() {
      this.tracks = tracks.isNotEmpty
          ? tracks
          : [
              // The ratings are all that is left of this album.
              for (final (i, id) in ratings.keys.indexed)
                Track(id: id, name: 'Track ${i + 1}', position: i + 1),
            ];
    });
  }

  static Map<String, dynamic> _albumData(Map<String, Object?> row) {
    Map<String, dynamic> extra = {};
    try {
      final decoded = jsonDecode('${row['data'] ?? '{}'}');
      if (decoded is Map<String, dynamic>) extra = decoded;
    } on FormatException {
      // Without it there is still enough to show the album.
    }
    String first(List<Object?> values) => values
        .map((value) => '${value ?? ''}')
        .firstWhere((value) => value.isNotEmpty, orElse: () => '');

    final artwork =
        first([row['artworkUrl100'], row['artworkUrl'], row['artwork_url']]);
    final date = first([
      row['release_date'],
      row['releaseDate'],
      extra['releaseDate'],
      extra['release_date'],
    ]);
    final id = serviceAlbumId('${row['id']}');
    return {
      'id': id,
      'collectionId': id,
      'name': row['name'],
      'collectionName': row['name'],
      'artist': row['artist'],
      'artistName': row['artist'],
      'artworkUrl': artwork,
      'artworkUrl100': artwork,
      'url': first([row['url'], extra['url'], extra['collectionViewUrl']]),
      'platform': row['platform'],
      if (date.isNotEmpty) ...{'releaseDate': date, 'release_date': date},
      'metadata': extra,
      if (extra['tracks'] case final List tracks when tracks.isNotEmpty)
        'tracks': tracks,
    };
  }

  /// The tracks from the database, or else from the album data, or else from
  /// the service.
  Future<List<Track>> _loadTracks(Album album, {required bool fresh}) async {
    final db = DatabaseHelper.instance;
    final platform = album.platform.toLowerCase();
    final stored =
        tracksFromAlbumData({'tracks': await db.getTracksForAlbum(albumId)});
    sortTracks(stored);

    // Without discs, an album with several of them would be out of order.
    final complete =
        stored.isNotEmpty && (platform != 'spotify' || knowsDiscs(stored));
    if (complete && !fresh) return stored;

    if (stored.isEmpty) {
      final known = tracksFromAlbumData(_data);
      if (known.isNotEmpty) {
        sortTracks(known);
        await db
            .insertTracks(albumId, [for (final track in known) track.toJson()]);
        if (!fresh && (platform != 'spotify' || knowsDiscs(known))) {
          return known;
        }
        stored.addAll(known);
      }
    }

    // The service can be slow; meanwhile show what there is.
    setState(() => tracks = stored);
    final found = await _fetchTracks(album, platform);
    if (found.isEmpty) return stored;
    // Tracks that already have ratings must keep the ids those are under.
    if (stored.isNotEmpty) {
      final ids = {for (final track in found) track.id.toString()};
      final lost = stored.any((track) =>
          (ratings[track.id.toString()] ?? 0) > 0 &&
          !ids.contains(track.id.toString()));
      if (lost) return stored;
    }
    sortTracks(found);
    await db.insertTracks(albumId, [for (final track in found) track.toJson()],
        replace: true);
    return found;
  }

  Future<List<Track>> _fetchTracks(Album album, String platform) async {
    if (platform == 'rateyourmusic') return [];
    if (platform == 'spotify') {
      final answer = await SearchService.fetchAlbumTracks(_data);
      return answer == null ? [] : tracksFromAlbumData(answer);
    }
    final services = PlatformServiceFactory();
    if (album.url.isEmpty || !services.isPlatformSupported(platform)) return [];
    final answer =
        await services.getService(platform).fetchAlbumDetails(album.url);
    return answer == null ? [] : tracksFromAlbumData(answer);
  }

  @override
  List<Widget> get extraMenuItems => [
        albumMenuItem(
            Icons.delete_outline, 'Remove from collection', _confirmDelete),
      ];

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this album?'),
        content: Text('“${album!.name}”, its ratings, its note and its place '
            'in your lists will be deleted. This cannot be undone.'),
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
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final deleted = await UserData.deleteAlbum({'id': albumId});
    if (!mounted) return;
    if (deleted) {
      Navigator.of(context).pop();
    } else {
      showMessage(context, 'The album could not be removed.');
    }
  }
}
