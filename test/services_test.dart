import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rateme/core/api/api_keys.dart';
import 'package:rateme/core/models/album_model.dart';
import 'package:rateme/core/services/search_service.dart';
import 'package:rateme/core/services/service_failure.dart';
import 'package:rateme/core/utils/deezer_artwork_fixer.dart';
import 'package:rateme/core/utils/text_utility.dart';
import 'package:rateme/core/utils/update_checker.dart';
import 'package:rateme/database/database_helper.dart';
import 'package:rateme/features/albums/release_date_lookup.dart';
import 'package:rateme/features/search/platform_match_widget.dart';
import 'package:rateme/platforms/apple_music_link.dart';
import 'package:rateme/platforms/discogs_service.dart';
import 'package:rateme/platforms/middleware/discogs_middleware.dart';

import 'helpers.dart';

http.Response _json(Object data, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), status);

Future<T> _with<T>(
        http.Response Function(Uri url) answer, Future<T> Function() run) =>
    http.runWithClient(
        run, () => MockClient((request) async => answer(request.url)));

Future<List<dynamic>> _open(String link) async =>
    (await SearchService.searchAlbum(link, '',
        throwOnFailure: true))!['results'] as List;

Matcher _fails(FailureKind kind) => throwsA(
    isA<ServiceFailure>().having((failure) => failure.kind, 'kind', kind));

Album _album(String name, String artist, {String url = ''}) => Album(
      id: '1',
      name: name,
      artist: artist,
      artworkUrl: '',
      url: url,
      platform: 'deezer',
      releaseDate: DateTime(1),
      metadata: const {},
      tracks: const [],
    );

void main() {
  useTestDatabases();

  test('names are compared in any alphabet', () {
    expect(comparableName('Beyoncé'), comparableName('BEYONCE'));
    expect(comparableName('AC/DC'), comparableName('AC DC'));
    expect(comparableName('Don’t'), comparableName("Don't"));
    expect(comparableName('Кино'), 'кино');
    expect(comparableName('!!!'), '!!!');

    double score(String artist, String album) =>
        SearchService.calculateMatchScore(
            'Кино', 'Группа крови', artist, album);
    expect(score('КИНО', 'Группа крови'), greaterThan(0.9));
    expect(score('Adele', '21'), lessThan(0.5));
    expect(score('椎名林檎', '無罪モラトリアム'), lessThan(0.5));
    expect(score('', ''), 0);
  });

  test('an Apple Music link asks its own country for every song', () async {
    await fill();
    expect(
        appleMusicAlbum(5, 'https://music.apple.com/JP/album/x/5')
            .queryParameters,
        {'id': '5', 'entity': 'song', 'limit': '200', 'country': 'jp'});
    expect(appleMusicAlbum(5).queryParameters.containsKey('country'), isFalse);

    final asked = <Uri>[];
    final results = await _with((url) {
      asked.add(url);
      return _json({
        'resultCount': 2,
        'results': [
          {
            'wrapperType': 'collection',
            'collectionId': 5,
            'collectionName': 'Two discs',
            'artistName': 'A',
            'artworkUrl100': '',
          },
          {
            'wrapperType': 'track',
            'trackId': 7,
            'trackName': 'Song',
            'trackNumber': 1,
            'discNumber': 2,
          },
        ],
      });
    }, () => _open('https://music.apple.com/jp/album/x/5'));
    expect(asked.single.queryParameters['country'], 'jp');
    expect(results.single['tracks'].single['discNumber'], 2);
  });

  test('a link that is not found opens nothing', () async {
    await fill();
    final asked = <Uri>[];
    final results = await _with((url) {
      asked.add(url);
      return _json({'resultCount': 0, 'results': []});
    }, () => _open('https://music.apple.com/jp/album/x/5'));
    expect(results, isEmpty);
    expect(asked, hasLength(1), reason: 'the address is not searched as text');

    expect(
        await _with(
            (_) => _json({
                  'error': {'code': 800}
                }),
            () => _open('https://www.deezer.com/album/5')),
        isEmpty);
  });

  test('a link that fails says why', () async {
    await fill();
    await expectLater(
        _with(
            (_) => _json({}), () => _open('https://www.discogs.com/master/5')),
        _fails(FailureKind.noKeys));
    await expectLater(
        _with((_) => _json({}, 500),
            () => _open('https://www.deezer.com/album/5')),
        _fails(FailureKind.unavailable));
    await expectLater(
        _with(
            (_) => _json({
                  'error': {'code': 4}
                }),
            () => _open('https://www.deezer.com/album/5')),
        _fails(FailureKind.busy));
  });

  test('Spotify albums have all their songs', () async {
    await fill();
    await ApiKeys.saveSpotifyKeys('id', 'secret');
    Map<String, Object?> page(int from, int to, String? next) => {
          'items': [
            for (var i = from; i <= to; i++)
              {
                'id': 's$i',
                'name': 'Song $i',
                'track_number': i,
                'disc_number': 1,
                'duration_ms': 1000,
                'artists': [
                  {'name': 'A'}
                ],
              },
          ],
          'next': next,
        };
    const second = 'https://api.spotify.com/v1/albums/x/tracks?offset=50';
    final album = await _with(
      (url) => _json(url.host == 'accounts.spotify.com'
          ? {'access_token': 'token', 'expires_in': 3600}
          : '$url' == second
              ? page(51, 74, null)
              : {
                  'id': 'x',
                  'name': 'Box',
                  'artists': [
                    {'name': 'A'}
                  ],
                  'images': [],
                  'release_date': '1981-12',
                  'external_urls': {'spotify': ''},
                  'total_tracks': 74,
                  'tracks': page(1, 50, second),
                }),
      () => SearchService.fetchSpotifyAlbumDetails({
        'id': 'x',
        'collectionId': 'x',
        'platform': 'spotify',
        'url': 'https://open.spotify.com/album/x',
      }),
    );
    expect(album!['tracks'], hasLength(74));
    expect((album['tracks'] as List).last['trackName'], 'Song 74');
  });

  test('keys live in one place', () async {
    await fill();
    final db = await DatabaseHelper.instance.database;
    // What older versions left behind.
    await db.insert('settings', {'key': 'discogsConsumerKey', 'value': 'old'});
    await db
        .insert('settings', {'key': 'discogsConsumerSecret', 'value': 'old'});
    expect(await ApiKeys.discogsConsumerKey, 'old');

    await ApiKeys.saveDiscogsKeys('new', 'secret');
    final asked = <Uri>[];
    await _with((url) {
      asked.add(url);
      return _json({'results': []});
    }, () => SearchService.searchDiscogs('album'));
    expect('${asked.first}', isNot(contains('old')));

    await ApiKeys.saveSpotifyKeys('id', 'secret');
    expect(await ApiKeys.hasSpotifyKeys, isTrue);
    await ApiKeys.forget('spotify');
    expect(await ApiKeys.hasSpotifyKeys, isFalse);
    await ApiKeys.forget('discogs');
    expect(await ApiKeys.discogsConsumerKey, isNull);

    await db.execute('DROP TABLE settings');
    await expectLater(ApiKeys.saveDiscogsKeys('a', 'b'), throwsA(anything));
  });

  test('Discogs dates keep only what is known', () async {
    expect(DiscogsMiddleware.knownDate('1994-00-00'), '1994');
    expect(DiscogsMiddleware.knownDate('1994-06-00'), '1994-06');
    expect(DiscogsMiddleware.knownDate('2000-10-20'), '2000-10-20');

    await fill();
    await ApiKeys.saveDiscogsKeys('key', 'secret');
    final album = await _with(
        (_) => _json({'title': 'T', 'released': '1994-00-00', 'year': 1994}),
        () => DiscogsService()
            .fetchAlbumDetails('https://www.discogs.com/release/5'));
    expect(album!['releaseDate'], '1994');
  });

  test('a release date comes from the same album', () async {
    await fill();
    Future<DateTime?> ask(String found) => _with(
        (url) => switch (url) {
              Uri(host: 'api.deezer.com', path: '/search/album') => _json({
                  'data': [
                    {
                      'id': 9,
                      'title': found,
                      'link': 'https://www.deezer.com/album/9',
                      'artist': {'name': 'Artist'},
                    },
                  ],
                }),
              Uri(host: 'api.deezer.com', path: '/album/9') => _json({
                  'id': 9,
                  'title': found,
                  'artist': {'name': 'Artist'},
                  'release_date': '2001-02-03',
                  'tracks': {'data': []},
                }),
              _ => _json({'resultCount': 0, 'results': []}),
            },
        () => lookUpReleaseDate(_album('Right One', 'Artist'), '1'));
    expect(await ask('Other Record'), isNull);
    expect(await ask('Right One'), DateTime(2001, 2, 3));
  });

  testWidgets('looking for links without a connection keeps the saved ones',
      (tester) async {
    await http.runWithClient(() async {
      await pumpPage(tester, desktop, const Scaffold());
      await tester.runAsync(() async {
        final db = await DatabaseHelper.instance.database;
        for (final platform in ['spotify', 'apple_music', 'discogs']) {
          await db.insert('platform_matches', {
            'album_id': '1',
            'platform': platform,
            'url': 'https://example.com/$platform',
            'verified': 1,
            'timestamp': '2025-01-01',
          });
        }
      });
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: PlatformMatchWidget(
              albumId: '1',
              album: _album('Zebra', 'Beta',
                  url: 'https://www.deezer.com/album/1')),
        ),
      ));
      await settle(tester);
      await tester.tap(find.byTooltip('Look for more links'));
      await settle(tester);
      expect(find.text('No new links found.'), findsOneWidget);
      expect(
          await rows(tester, 'SELECT * FROM platform_matches'), hasLength(3));
      await tester.pumpAndSettle(const Duration(seconds: 3));
    }, () => MockClient((_) async => throw http.ClientException('offline')));
  });

  test('small covers are told by the size in their address', () {
    String cover(int size) =>
        'https://cdn-images.dzcdn.net/images/cover/a/${size}x$size-000000-80-0-0.jpg';
    expect(DeezerArtworkFixer.isSmallCover(cover(250)), isTrue);
    expect(DeezerArtworkFixer.isSmallCover(cover(1000)), isFalse);
    expect(DeezerArtworkFixer.isSmallCover(''), isTrue);
  });

  test('the Microsoft Store version leaves updates to the store', () {
    expect(
        UpdateChecker.isStorePath(
            r'C:\Program Files\WindowsApps\RateMe_2.0.5.0_x64__abc\rateme.exe'),
        isTrue);
    expect(UpdateChecker.isStorePath(r'C:\Program Files\Rate Me\rateme.exe'),
        isFalse);
  });

  test('updates are found, and a failed check is not "up to date"', () async {
    expect(UpdateChecker.isNewerVersion('2.0.0-1', 'v2.0.1-1'), isTrue);
    expect(UpdateChecker.isNewerVersion('2.0.0-1', 'v2.0.0-2'), isTrue);
    expect(UpdateChecker.isNewerVersion('2.0.1-1', 'v2.0.1-1'), isFalse);
    expect(UpdateChecker.isNewerVersion('2.0.1-1', 'v2.0.0-4'), isFalse);
    await expectLater(
        _with((_) => _json({}, 403), UpdateChecker.checkForUpdates),
        throwsA(isA<ServiceFailure>()));
  });
}
