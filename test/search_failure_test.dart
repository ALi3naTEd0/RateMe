import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rateme/core/api/api_keys.dart';
import 'package:rateme/core/services/logging.dart';
import 'package:rateme/core/services/search_service.dart';
import 'package:rateme/core/services/service_failure.dart';
import 'package:rateme/database/api_key_manager.dart';
import 'package:rateme/platforms/discogs_service.dart';
import 'package:rateme/platforms/spotify_service.dart';

import 'helpers.dart';

const _premium = 'Active premium subscription required for the owner.';

/// Accepts every key, but answers searches with [search].
Future<T> _withService<T>(http.Response Function(http.Request) search,
        Future<T> Function() run) =>
    http.runWithClient(
      run,
      () => MockClient((request) async => request.url.path == '/api/token'
          ? http.Response('{"access_token": "token"}', 200)
          : search(request)),
    );

http.Response _refuse(http.Request _) => http.Response(
    jsonEncode({
      'error': {'status': 403, 'message': _premium}
    }),
    403);

Matcher _fails(FailureKind kind) =>
    throwsA(isA<ServiceFailure>().having((f) => f.kind, 'kind', kind));

void main() {
  useTestDatabases();

  Future<Object?> search(SearchPlatform service, {bool tell = true}) =>
      SearchService.searchAlbum('xiu xiu', '',
          platform: service, throwOnFailure: tell);

  test('a refused search tells why, but only to who asks', () async {
    await fill();
    await expectLater(
        search(SearchPlatform.spotify), _fails(FailureKind.noKeys));
    await expectLater(
        search(SearchPlatform.discogs), _fails(FailureKind.noKeys));

    await ApiKeys.saveSpotifyKeys('id', 'secret');
    await _withService(_refuse, () async {
      await expectLater(
          search(SearchPlatform.spotify), _fails(FailureKind.needsPremium));
      expect(await search(SearchPlatform.spotify, tell: false), isNull);
      await expectLater(ApiKeys.checkSpotifyKeys('id', 'secret'),
          _fails(FailureKind.needsPremium));
    });
  });

  test('a Spotify link works without Spotify keys', () async {
    await fill();
    http.Response json(Object data) => http.Response(jsonEncode(data), 200);
    Map<String, Object> album(int id, String name, int tracks) => {
          'wrapperType': 'collection',
          'collectionType': 'Album',
          'collectionId': id,
          'collectionName': name,
          'artistName': 'Xiu Xiu',
          'trackCount': tracks,
          'artworkUrl100': '',
          'releaseDate': '2003-02-18T00:00:00Z',
        };
    var pageWorks = true;
    Future<Object?> open() => _withService(
        (request) => switch (request.url.host) {
              'open.spotify.com' when !pageWorks => http.Response('', 404),
              'open.spotify.com' when request.url.path == '/oembed' =>
                json({'title': 'A Promise'}),
              'open.spotify.com' => http.Response.bytes(
                  utf8.encode('<meta property="og:description" '
                      'content="Xiu Xiu · Album · 2003 · 10 songs"/>'),
                  200),
              'itunes.apple.com' => json({
                  'resultCount': 2,
                  'results': [
                    album(1, 'Promises', 10),
                    album(2, 'A Promise', 10),
                  ]
                }),
              _ => http.Response('', 404),
            },
        () => SearchService.searchAlbum(
            'https://open.spotify.com/intl-es/album/abc123?si=x', '',
            throwOnFailure: true));

    final answer = await open() as Map;
    expect(answer['results'].single['collectionId'], 2);

    pageWorks = false;
    await expectLater(open(), _fails(FailureKind.noKeys));
  });

  test('Spotify is asked for no more albums than it allows', () async {
    await fill();
    await ApiKeys.saveSpotifyKeys('id', 'secret');
    final answer = await _withService((request) {
      expect(int.parse(request.url.queryParameters['limit']!),
          lessThanOrEqualTo(10));
      return http.Response(
          jsonEncode({
            'albums': {
              'items': [
                {
                  'id': 'a',
                  'name': 'A Promise',
                  'artists': [
                    {'name': 'Xiu Xiu'}
                  ],
                  'images': [],
                  'external_urls': {'spotify': 'https://open.spotify.com/a'},
                  'release_date': '2003',
                }
              ]
            }
          }),
          200);
    }, () => search(SearchPlatform.spotify)) as Map;
    expect(answer['results'].single['name'], 'A Promise');
  });

  test('a refused Spotify is asked again only with a new access', () async {
    await fill();
    await ApiKeys.saveSpotifyKeys('id', 'secret');
    var searches = 0;
    Future<void> openAlbum(String token) => http.runWithClient(
          () => SpotifyService().findAlbumUrl('Xiu Xiu', 'A Promise'),
          () => MockClient((request) async {
            if (request.url.path == '/api/token') {
              return http.Response(
                  '{"access_token": "$token", "expires_in": 3600}', 200);
            }
            searches++;
            return _refuse(request);
          }),
        );
    await openAlbum('first');
    await openAlbum('first');
    expect(searches, 1);

    await ApiKeys.saveSpotifyKeys('other', 'keys');
    await openAlbum('second');
    expect(searches, 2);
  });

  test('Discogs tells the name an artist used on the album', () async {
    await fill();
    await ApiKeyManager.instance.initialize();
    await ApiKeyManager.instance.saveApiKey('discogs', 'key', 'secret');
    final album = await _withService(
        (_) => http.Response(
            jsonEncode({
              'title': 'Ugly Side Of Love',
              'artists': [
                {'name': 'Malakai (2)', 'anv': 'Malachai'}
              ],
            }),
            200),
        () => DiscogsService()
            .fetchAlbumDetails('https://www.discogs.com/release/2414354'));
    expect(album?['artistName'], 'Malakai');
    expect(album?['creditedArtist'], 'Malachai');
  });

  test('other failures are told apart', () async {
    await _withService(
        (_) => http.Response('slow down', 429),
        () => expectLater(
            search(SearchPlatform.itunes), _fails(FailureKind.busy)));
    await _withService(
        (_) => http.Response('<html>', 500),
        () => expectLater(
            search(SearchPlatform.deezer), _fails(FailureKind.unavailable)));
    await _withService(
        (_) => throw http.ClientException('no network'),
        () => expectLater(
            search(SearchPlatform.itunes), _fails(FailureKind.offline)));
  });

  test('logs do not show keys', () {
    expect(
        Logging.withoutSecrets(
            'https://x.com/s?q=a&key=abc&secret=def and Discogs key=abc, secret=def'),
        'https://x.com/s?q=a&key=***&secret=*** and Discogs key=***, secret=***');
  });

  testWidgets('a failed search says so and leads to the keys', (tester) async {
    Object? error =
        const ServiceFailure('Spotify', FailureKind.rejected, _premium);
    await pumpApp(tester, const Size(320, 700), search: (_, __) async {
      if (error case final error?) throw error;
      return {'results': []};
    });
    await tester.tap(find.text('Search'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'xiu xiu');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settle(tester);
    expect(find.textContaining(_premium), findsOneWidget);
    expect(find.textContaining('Nothing found'), findsNothing);

    await tester.tap(find.text('Check keys'));
    await settle(tester);
    expect(find.text('Client ID'), findsOneWidget);
    error = null;
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.textContaining('Nothing found'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
