import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rateme/core/services/search_service.dart';
import 'package:rateme/core/services/service_failure.dart';
import 'package:rateme/core/services/timeout_client.dart';
import 'package:rateme/core/services/user_data.dart';
import 'package:rateme/database/database_helper.dart';
import 'package:rateme/platforms/bandcamp_service.dart';

import 'helpers.dart';

const _link = 'https://artist.bandcamp.com/album/record';

Map<String, Object> _song(int id, String name) => {
      '@type': 'MusicRecording',
      'name': name,
      'duration': 'P00H05M17S',
      'additionalProperty': [
        {'name': 'track_id', 'value': id},
      ],
    };

String _page(Map<String, Object?> data) => '<html><head><title>Record</title>'
    '<script type="application/ld+json">${jsonEncode(data)}</script></head>'
    '<body><ul><li><span>Not a song</span></li></ul></body></html>';

final _album = _page({
  '@type': 'MusicAlbum',
  'name': 'Record',
  'byArtist': {'name': 'Artist'},
  'datePublished': '11 Oct 2024 00:00:00 GMT',
  'track': {
    '@type': 'ItemList',
    'itemListElement': [
      {'position': 1, 'item': _song(71, 'One')},
      {'position': 2, 'item': _song(72, 'Two')},
    ],
  },
});

Future<T> _with<T>(
        FutureOr<http.Response> Function() answer, Future<T> Function() run) =>
    http.runWithClient(run, () => MockClient((_) async => answer()));

Future<List<dynamic>> _paste() async =>
    (await SearchService.searchAlbum(_link, '',
        throwOnFailure: true))!['results'] as List;

void main() {
  useTestDatabases();

  test('an album link gives its songs and its date', () async {
    final album =
        (await _with(() => http.Response(_album, 200), _paste)).single as Map;
    expect(album['collectionName'], 'Record');
    expect(album['releaseDate'], startsWith('2024-10-11'));
    expect([for (final t in album['tracks']) (t['trackId'], t['trackName'])],
        [(71, 'One'), (72, 'Two')]);
  });

  test('a song link gives that song', () async {
    final page = _page({
      ..._song(9, 'Single'),
      'byArtist': {'name': 'Artist'},
    });
    final album =
        (await _with(() => http.Response(page, 200), _paste)).single as Map;
    expect((album['tracks'] as List).single['trackName'], 'Single');
    expect(album['releaseDate'], startsWith('0001'));

    final details = await _with(() => http.Response(page, 200),
        () => BandcampService().fetchAlbumDetails(_link));
    expect((details!['tracks'] as List).single['trackId'], '9');
  });

  test('nothing is made up when there is no album', () async {
    final page = _page({'@type': 'MusicGroup', 'name': 'Artist'});
    for (final answer in [
      http.Response(page, 200),
      http.Response('<html></html>', 200),
      http.Response('', 404),
    ]) {
      expect(await _with(() => answer, _paste), isEmpty);
      expect(
          await _with(
              () => answer, () => BandcampService().fetchAlbumDetails(_link)),
          isNull);
    }
    await expectLater(
        _with(() => throw http.ClientException('no network'), _paste),
        throwsA(isA<ServiceFailure>()
            .having((f) => f.kind, 'kind', FailureKind.offline)));
  });

  test('a server that stops answering is given up on', () async {
    const limit = Duration(milliseconds: 50);
    final silent = TimeoutClient(
        MockClient((_) => Completer<http.Response>().future), limit);
    await expectLater(
        silent.get(Uri.parse(_link)), throwsA(isA<TimeoutException>()));

    final half = TimeoutClient(
        MockClient.streaming((_, __) async =>
            http.StreamedResponse(StreamController<List<int>>().stream, 200)),
        limit);
    await expectLater(
        half.get(Uri.parse(_link)), throwsA(isA<TimeoutException>()));
  });

  test('removing an album leaves nothing behind', () async {
    await fill();
    final db = await DatabaseHelper.instance.database;
    for (final id in ['1', '3']) {
      await UserData.saveAlbumNote(id, 'A note');
      await db.insert('platform_matches',
          {'album_id': id, 'platform': 'deezer', 'url': 'https://deezer.com'});
    }
    expect(await UserData.deleteAlbum({'id': '1'}), isTrue);
    for (final table in [
      'tracks',
      'ratings',
      'album_notes',
      'platform_matches'
    ]) {
      final left = await db.query(table);
      expect({for (final row in left) row['album_id']}, {'3'}, reason: table);
    }
  });
}
