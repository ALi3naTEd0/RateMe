import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rateme/core/api/api_keys.dart';
import 'package:rateme/core/services/logging.dart';
import 'package:rateme/core/services/search_service.dart';
import 'package:rateme/core/services/service_failure.dart';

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
          search(SearchPlatform.spotify),
          throwsA(isA<ServiceFailure>()
              .having((f) => f.message, 'message', contains(_premium))));
      expect(await search(SearchPlatform.spotify, tell: false), isNull);
      await expectLater(ApiKeys.checkSpotifyKeys('id', 'secret'),
          _fails(FailureKind.rejected));
    });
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
