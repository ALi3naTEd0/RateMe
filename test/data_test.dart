import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rateme/core/models/custom_list.dart';
import 'package:rateme/core/services/logging.dart';
import 'package:rateme/core/services/search_service.dart';
import 'package:rateme/core/services/theme_service.dart';
import 'package:rateme/core/services/user_data.dart';
import 'package:rateme/database/backup_converter.dart';
import 'package:rateme/database/cleanup_utility.dart';
import 'package:rateme/database/database_helper.dart';
import 'package:rateme/features/albums/details_page.dart';
import 'package:rateme/features/albums/saved_album_page.dart';
import 'package:rateme/features/custom_lists/list_page.dart';
import 'package:rateme/features/home/home_shell.dart';

import 'helpers.dart';

Future<List<Map<String, Object?>>> _query(String sql) async =>
    (await DatabaseHelper.instance.database).rawQuery(sql);

Map<String, dynamic> _track(Object id, String name, int number) =>
    {'trackId': id, 'trackName': name, 'trackNumber': number};

void main() {
  useTestDatabases();
  setUp(fill);

  final db = DatabaseHelper.instance;

  test('refreshed songs take the place of the old ones', () async {
    await db.insertTracks('1', [_track('n1', 'New', 1)], replace: true);
    expect(await _query("SELECT id FROM tracks WHERE album_id = '1'"), [
      {'id': 'n1'}
    ]);
  });

  test('a repeated album does not break the order', () async {
    await db.saveAlbumOrder(['2', '1', '2', '3']);
    expect(await db.getAlbumOrder(), ['2', '1', '3']);
  });

  test('a list without dates does not hide the others', () async {
    final database = await db.database;
    await database
        .insert('custom_lists', {'id': 'a', 'name': 'Old', 'description': ''});
    await database.insert('custom_lists', {
      'id': 'b',
      'name': 'New',
      'description': '',
      'createdAt': '2024-01-01',
      'updatedAt': '2024-01-01',
    });
    expect(await UserData.getCustomLists(), hasLength(2));
  });

  test('Bandcamp ratings follow their songs', () async {
    const url = 'https://a.bandcamp.com/album/record';
    await (await db.database).update(
        'albums', {'platform': 'bandcamp', 'url': url},
        where: "id = '1'");
    String page(List<(int, String)> songs) => '<html><head>'
        '<script type="application/ld+json">${jsonEncode({
              '@type': 'MusicAlbum',
              'name': 'Record',
              'datePublished': '11 Oct 2024 00:00:00 GMT',
              'byArtist': {'name': 'A'},
              'image': '',
              'track': {
                'itemListElement': [
                  for (final (i, (id, name)) in songs.indexed)
                    {
                      'position': i + 1,
                      'item': {
                        'name': name,
                        'duration': 'P00H03M00S',
                        'additionalProperty': [
                          {'name': 'track_id', 'value': id},
                        ],
                      },
                    },
                ],
              },
            })}</script></head></html>';
    Future<void> update(List<(int, String)> songs) => http.runWithClient(
        CleanupUtility.fixBandcampTrackIds,
        () => MockClient((_) async => http.Response(page(songs), 200)));
    const ratings = "SELECT track_id, rating, timestamp FROM ratings "
        "WHERE album_id = '1' AND rating > 0 ORDER BY rating";
    final before = await _query(ratings);

    // A rated song is missing: nothing changes.
    await update([(11, 'Track 1'), (12, 'Other')]);
    expect(await _query(ratings), before);

    // A new song pushes the others down.
    await update(
        [(11, 'Track 1'), (99, 'Intro'), (12, 'Track 2'), (13, 'Track 3')]);
    expect(await _query(ratings), [
      {...before[0], 'track_id': '11'},
      {...before[1], 'track_id': '13'},
    ]);
    expect(await _query("SELECT id FROM tracks WHERE album_id = '1'"),
        hasLength(4));
  });

  test('old backups keep the order of the albums', () async {
    for (final name in ['saved_album_order', 'savedAlbumsOrder']) {
      await fill();
      expect(
          await BackupConverter.smartImport(jsonEncode({
            'saved_albums': [
              for (final id in [8, 9])
                jsonEncode({
                  'collectionId': id,
                  'collectionName': 'Album $id',
                  'artistName': 'A',
                }),
            ],
            name: ['9', '8', '9'],
          })),
          isTrue);
      expect((await db.getAlbumOrder()).take(2), ['9', '8'], reason: name);
    }
  });

  test('only albums are imported', () async {
    for (final json in ['{"albums": []}', '[]', '{"name": "No id"}', 'x']) {
      await expectLater(
          UserData.importAlbumJson(json), throwsA(isA<FormatException>()));
    }
    expect(await _query('SELECT id FROM albums'), hasLength(3));
    expect(
        await UserData.importAlbumJson(jsonEncode({
          'id': 50,
          'name': 'Mine',
          'artist': 'A',
          'tracks': [_track(1, 'Song', 1)],
        })),
        '50');
    expect(await _query("SELECT * FROM albums WHERE id = '50'"), hasLength(1));
  });

  test('a note that is not saved is known', () async {
    expect(await UserData.saveAlbumNote('1', 'Good'), isTrue);
    await (await db.database)
        .execute('CREATE TRIGGER full BEFORE INSERT ON album_notes '
            "BEGIN SELECT RAISE(ABORT, 'full'); END");
    expect(await UserData.saveAlbumNote('1', 'Lost'), isFalse);
  });

  test('black stays as the accent color', () async {
    await ThemeService.setPrimaryColor(const Color(0xFF000000));
    await ThemeService.initialize();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(ThemeService.primaryColor, const Color(0xFF000000));
    await ThemeService.setPrimaryColor(const Color(0xFF864AF9));
  });

  test('database errors do not show their values', () async {
    final database = await db.database;
    const row = {'album_id': 'x', 'track_id': 's3cret', 'nope': 'hidden]1'};
    Object? error;
    try {
      await database.insert('ratings', row);
    } catch (e) {
      error = e;
    }
    expect('$error', contains('s3cret'));
    final shown = Logging.withoutSecrets('$error');
    expect(shown, isNot(contains('s3cret')));
    expect(shown, isNot(contains('hidden')));
    expect(shown, contains('nope'));
  });

  testWidgets('a color chosen before rating stays', (tester) async {
    await pumpPage(
        tester,
        desktop,
        DetailsPage(album: {
          'id': 77,
          'collectionName': 'New',
          'artistName': 'A',
          'platform': 'itunes',
          'releaseDate': '1981-12',
          'url': '',
          'tracks': [_track(1, 'Song', 1)],
        }));
    final page = tester.state(find.byType(DetailsPage)) as dynamic;
    page.chosenColor = const Color(0xFF123456);
    await tester.runAsync(() async {
      expect(await page.ensureSaved(), isTrue);
    });
    final saved =
        (await rows(tester, "SELECT * FROM albums WHERE id = 'itunes:77'"))
            .single;
    expect('${saved['dominant_color']}'.toLowerCase(), contains('123456'));
    expect(saved['release_date'], startsWith('1981-12-01'));
  });

  testWidgets('an exported album has its songs', (tester) async {
    await pumpPage(tester, desktop, const SavedAlbumPage(albumId: '1'));
    final page = tester.state(find.byType(SavedAlbumPage)) as dynamic;
    expect(page.exportData['tracks'], hasLength(3));
  });

  testWidgets('both discs of a pasted album keep their ratings',
      (tester) async {
    await pumpPage(
        tester,
        desktop,
        const DetailsPage(album: {
          'id': 'https://rateyourmusic.com/release/album/a/b/',
          'collectionId': 'https://rateyourmusic.com/release/album/a/b/',
          'collectionName': 'Double',
          'artistName': 'A',
          'platform': 'rateyourmusic',
          'url': 'https://rateyourmusic.com/release/album/a/b/',
          'manualEntry': true,
          'tracks': [],
        }));
    await tester.tap(find.text('Import tracks').first);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextField).at(1), '1 One\n2 Two\n1 Three\n2 Four');
    await tester.tap(find.widgetWithText(FilledButton, 'Import'));
    await tester.pumpAndSettle();
    final page = tester.state(find.byType(DetailsPage)) as dynamic;
    expect([for (final track in page.tracks) '${track.id}'],
        ['1', '2', '2-1', '2-2']);
    await tester.runAsync(() async => expect(await page.ensureSaved(), isTrue));
    expect(
        await rows(
            tester, "SELECT id FROM tracks WHERE album_id LIKE '%rate%'"),
        hasLength(4));
  });

  testWidgets('a pasted title can start with a number', (tester) async {
    await pumpPage(
        tester,
        desktop,
        const DetailsPage(album: {
          'id': 'https://rateyourmusic.com/release/album/a/b/',
          'collectionName': 'In Rainbows',
          'artistName': 'A',
          'platform': 'rateyourmusic',
          'url': 'https://rateyourmusic.com/release/album/a/b/',
          'manualEntry': true,
          'tracks': [],
        }));
    await tester.tap(find.text('Import tracks').first);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextField).at(1), '15 Step\nBodysnatchers\nNude');
    await tester.tap(find.widgetWithText(FilledButton, 'Import'));
    await tester.pumpAndSettle();
    final page = tester.state(find.byType(DetailsPage)) as dynamic;
    expect([for (final track in page.tracks) '${track.position} ${track.name}'],
        ['1 15 Step', '2 Bodysnatchers', '3 Nude']);
    await settle(tester);
  });

  test('Apple Music keeps its best match first', () async {
    Map<String, Object> album(int id, String artist, String name, int year) => {
          'wrapperType': 'collection',
          'collectionType': 'Album',
          'collectionId': id,
          'artistName': artist,
          'collectionName': name,
          'trackCount': 12,
          'releaseDate': '$year-01-01T00:00:00Z',
        };
    final answer = await http.runWithClient(
        () => SearchService.searchITunes('radiohead ok computer'),
        () => MockClient((request) async {
              final byArtist = '${request.url}'.contains('artistTerm');
              return http.Response(
                  jsonEncode({
                    'results': byArtist
                        ? [album(3, 'Ok Computer Band', 'New', 2025)]
                        : [
                            album(1, 'Radiohead', 'OK Computer', 1997),
                            album(2, 'Tribute', 'OK Computer Covers', 2020),
                          ],
                  }),
                  200);
            }));
    expect([for (final item in answer!['results']) item['collectionId']],
        [1, 2, 3]);
  });

  testWidgets('an open list shows and keeps an album added in another tab',
      (tester) async {
    final list = CustomList(id: 'l', name: 'List', albumIds: ['1']);
    final refresh = LibraryRefresh();
    await pumpPage(tester, desktop, const Scaffold());
    await tester.runAsync(() => UserData.saveCustomList(list));
    await tester
        .pumpWidget(MaterialApp(home: ListPage(list: list, refresh: refresh)));
    await settle(tester);
    await tester.runAsync(() => UserData.saveCustomList(
        CustomList(id: 'l', name: 'List', albumIds: ['1', '3'])));
    refresh.trigger();
    await settle(tester);
    expect(find.text('Mango'), findsOneWidget);
    await tester.tap(find.byTooltip('More').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit list'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(
        await rows(
            tester, 'SELECT album_id FROM album_lists ORDER BY position'),
        [
          {'album_id': '1'},
          {'album_id': '3'},
        ]);
  });

  testWidgets('an album taken off a list from its page stays off',
      (tester) async {
    final list = CustomList(
      id: 'l',
      name: 'List',
      albumIds: ['1', '2', '3'],
      createdAt: DateTime(2024),
      updatedAt: DateTime(2024),
    );
    await pumpPage(tester, desktop, const Scaffold());
    await tester.runAsync(() => UserData.saveCustomList(list));
    await tester.pumpWidget(
        MaterialApp(home: ListPage(list: list, refresh: LibraryRefresh())));
    await settle(tester);
    await tester.tap(find.text('Zebra'));
    await settle(tester);
    await tester.runAsync(() async => (await DatabaseHelper.instance.database)
        .delete('album_lists', where: "album_id = '1'"));
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(tester);
    expect(list.albumIds, ['2', '3']);
  });
}
