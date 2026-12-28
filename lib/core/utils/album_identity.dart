final _number = RegExp(r'^-?\d+$');
final _qualified = RegExp(r'^[a-z-]+:(-?\d+)$');
final _discogsKind = RegExp(r'/(master|release)s?/');

/// What tells an album apart from every other one, as in "deezer:123".
///
/// Several services number their albums, so a number means nothing without its
/// service. Other ids, such as the ones of Spotify, are already unique.
/// Takes both an answer of a service and a row of the database.
String albumIdentity(Map<String, Object?> album) {
  final id = '${album['collectionId'] ?? album['id']}';
  return _number.hasMatch(id) ? '${_serviceOf(album)}:$id' : id;
}

/// The id that the service gave to an album stored as [storedId].
String serviceAlbumId(String storedId) =>
    _qualified.firstMatch(storedId)?.group(1) ?? storedId;

/// The id to store [album] under. [saved] has the identities of the albums in
/// the collection, by their stored id.
///
/// Albums saved by older versions are stored under the number alone and stay
/// there. With [keepId], so does an album read from a file unless that number
/// belongs to another one, because the rest of the file refers to it.
String storedAlbumId(Map<String, Object?> album, Map<String, String> saved,
    {bool keepId = false}) {
  final identity = albumIdentity(album);
  for (final id in [identity, serviceAlbumId(identity)]) {
    if (saved[id] == identity) return id;
  }
  final id = '${album['collectionId'] ?? album['id']}';
  return keepId && !saved.containsKey(id) ? id : identity;
}

String _serviceOf(Map<String, Object?> album) {
  final url =
      '${album['url'] ?? album['collectionViewUrl'] ?? ''}'.toLowerCase();
  final platform = '${album['platform'] ?? ''}'.toLowerCase();
  // Old versions could save an album under the name of another service.
  final service = const ['apple', 'bandcamp', 'deezer', 'discogs', 'spotify']
          .where((name) => url.contains('$name.com'))
          .firstOrNull ??
      platform;
  return switch (service) {
    // Masters and releases are numbered apart.
    'discogs' => switch (_discogsKind.firstMatch(url)?.group(1)) {
        null => 'discogs',
        final kind => 'discogs-$kind',
      },
    // The first versions only knew Apple Music and did not name the service.
    '' || 'unknown' || 'apple' || 'apple_music' => 'itunes',
    _ => service.replaceAll(RegExp('[^a-z]+'), '-'),
  };
}
