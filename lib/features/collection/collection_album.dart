import 'dart:convert';

import '../../core/utils/album_identity.dart';
import '../../database/database_helper.dart';

/// The few fields the app needs to show a saved album in a grid or a list.
class CollectionAlbum {
  final String id;

  /// See [albumIdentity].
  final String identity;
  final String name;
  final String artist;
  final String artworkUrl;
  final String releaseDate;

  /// Average of the rated tracks, or null when nothing is rated yet.
  final double? rating;

  /// When a track of this album was last rated, or null.
  final DateTime? lastRated;

  const CollectionAlbum({
    required this.id,
    required this.identity,
    required this.name,
    required this.artist,
    this.artworkUrl = '',
    this.releaseDate = '',
    this.rating,
    this.lastRated,
  });

  String get ratingLabel => rating?.toStringAsFixed(2) ?? '–';

  /// Loads the whole collection, in the user's own order, with one query.
  static Future<List<CollectionAlbum>> loadAll() => _load(
        'LEFT JOIN album_order o ON o.album_id = a.id',
      );

  /// Loads the albums of one list, in the order of the list.
  static Future<List<CollectionAlbum>> loadList(String listId) => _load(
        'JOIN album_lists o ON o.album_id = a.id AND o.list_id = ?',
        [listId],
      );

  static Future<List<CollectionAlbum>> _load(String order,
      [List<Object?>? arguments]) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery('''
      SELECT a.id, a.name, a.artist, a.artwork_url, a.release_date,
             a.platform, a.url,
             r.average, r.last_rated
      FROM albums a
      LEFT JOIN (
        SELECT album_id,
               AVG(CASE WHEN rating > 0 THEN rating END) AS average,
               MAX(CASE WHEN rating > 0 THEN timestamp END) AS last_rated
        FROM ratings GROUP BY album_id
      ) r ON r.album_id = a.id
      $order
      ORDER BY o.position IS NULL, o.position, a.rowid
    ''', arguments);
    final covers = await _missingCovers();

    return [
      for (final row in rows)
        CollectionAlbum(
          id: '${row['id']}',
          identity: albumIdentity(row),
          name: '${row['name'] ?? 'Unknown Album'}',
          artist: '${row['artist'] ?? 'Unknown Artist'}',
          artworkUrl: switch (row['artwork_url']) {
            final String url when url.isNotEmpty => url,
            _ => covers['${row['id']}'] ?? '',
          },
          releaseDate: '${row['release_date'] ?? ''}',
          rating: (row['average'] as num?)?.toDouble(),
          lastRated: DateTime.tryParse('${row['last_rated'] ?? ''}'),
        ),
    ];
  }

  /// Older albums keep their cover only inside the raw data they came with.
  static Future<Map<String, String>> _missingCovers() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'albums',
      columns: ['id', 'data'],
      where: "artwork_url IS NULL OR artwork_url = ''",
    );
    final covers = <String, String>{};
    for (final row in rows) {
      try {
        final data = jsonDecode('${row['data']}');
        final url = data['artworkUrl'] ?? data['artworkUrl100'];
        if (url != null) covers['${row['id']}'] = '$url';
      } catch (_) {
        // No readable data: the placeholder cover is shown instead.
      }
    }
    return covers;
  }
}
