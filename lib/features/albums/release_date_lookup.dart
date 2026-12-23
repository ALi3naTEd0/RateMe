import '../../core/models/album_model.dart';
import '../../core/services/logging.dart';
import '../../core/services/search_service.dart';
import '../../database/database_helper.dart';
import '../../platforms/platform_service_factory.dart';

typedef _Source = ({
  String service,
  String savedAs,
  Future<Map<String, dynamic>?> Function(String query) search,
  String urlKey,
});

/// Asks Spotify, Apple Music and Deezer when [album] came out.
///
/// Uses the date two of them agree on, or the first one found, in that order.
/// Returns null when none of them knows.
Future<DateTime?> lookUpReleaseDate(Album album, String albumId) async {
  final sources = <_Source>[
    (
      service: 'spotify',
      savedAs: 'spotify',
      search: SearchService.searchSpotify,
      urlKey: 'url',
    ),
    (
      service: 'itunes',
      savedAs: 'apple_music',
      search: SearchService.searchITunes,
      urlKey: 'collectionViewUrl',
    ),
    (
      service: 'deezer',
      savedAs: 'deezer',
      search: SearchService.searchDeezer,
      urlKey: 'url',
    ),
  ];
  final dates = (await Future.wait(
    sources.map((source) => _askSource(source, album, albumId)),
  ))
      .nonNulls
      .toList();

  for (final date in dates) {
    if (dates.where((other) => other == date).length > 1) return date;
  }
  return dates.firstOrNull;
}

Future<DateTime?> _askSource(
    _Source source, Album album, String albumId) async {
  try {
    final db = await DatabaseHelper.instance.database;
    final saved = await db.query(
      'platform_matches',
      columns: ['url'],
      where: 'album_id = ? AND platform = ?',
      whereArgs: [albumId, source.savedAs],
      limit: 1,
    );
    var url = saved.firstOrNull?['url'] as String?;
    if (url == null || url.isEmpty) {
      final answer = await source.search('${album.artist} ${album.name}');
      final results = answer?['results'];
      if (results is! List || results.isEmpty) return null;
      url = results.first[source.urlKey] as String?;
    }
    if (url == null || url.isEmpty) return null;

    final details = await PlatformServiceFactory()
        .getService(source.service)
        .fetchAlbumDetails(url);
    final text = '${details?['release_date'] ?? details?['releaseDate'] ?? ''}';
    if (RegExp(r'^\d{4}$').hasMatch(text)) return DateTime(int.parse(text));
    return text.length < 10 ? null : DateTime.tryParse(text.substring(0, 10));
  } catch (e, stack) {
    Logging.severe('Could not get a date from ${source.service}', e, stack);
    return null;
  }
}
