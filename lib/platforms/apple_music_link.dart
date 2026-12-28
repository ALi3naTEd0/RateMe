/// The address that lists the songs of an Apple Music album. Many albums only
/// exist in the shop of some countries, which [url] tells.
Uri appleMusicAlbum(Object id, [Object? url]) =>
    Uri.https('itunes.apple.com', '/lookup', {
      'id': '$id',
      'entity': 'song',
      // Without it only 50 songs are answered.
      'limit': '200',
      if (_country.firstMatch('$url'.toLowerCase())?[1] case final country?)
        'country': country,
    });

final _country = RegExp(r'(?:music|itunes)\.apple\.com/([a-z]{2})/');
