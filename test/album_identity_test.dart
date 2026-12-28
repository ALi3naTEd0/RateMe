import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rateme/core/services/user_data.dart';
import 'package:rateme/core/utils/album_identity.dart';
import 'package:rateme/database/backup_converter.dart';
import 'package:rateme/database/database_helper.dart';
import 'package:rateme/features/albums/details_page.dart';
import 'package:rateme/features/albums/saved_album_page.dart';
import 'package:rateme/features/search/search_page.dart';

import 'helpers.dart';

Map<String, dynamic> _album(String platform, String url,
        {Object id = 1, String name = 'Other'}) =>
    {
      'id': id,
      'collectionId': id,
      'collectionName': name,
      'artistName': 'Someone',
      'releaseDate': '2020-05-05',
      'platform': platform,
      'url': url,
      'tracks': [
        {'trackId': 77, 'trackName': 'Song', 'trackNumber': 1},
      ],
    };

final _deezer = _album('deezer', 'https://www.deezer.com/album/1');

Future<List<Map<String, Object?>>> _query(String sql) async =>
    (await DatabaseHelper.instance.database).rawQuery(sql);

/// Everything stored about albums, to compare it before and after.
Future<Map<String, Object?>> _dump() async => {
      for (final table in const [
        'albums',
        'tracks',
        'ratings',
        'custom_lists',
        'album_lists',
        'album_order',
        'album_notes',
        'platform_matches',
        'master_release_map',
      ])
        table: await _query('SELECT * FROM $table ORDER BY 1, 2'),
    };

/// A list, a place in the order, a note, a link and a Discogs release for the
/// album 1, which comes from Apple Music and has ratings.
Future<void> _fillAll() async {
  final db = await DatabaseHelper.instance.database;
  await db.insert('custom_lists', {'id': 'mine', 'name': 'Mine'});
  await db.insert(
      'album_lists', {'list_id': 'mine', 'album_id': '1', 'position': 0});
  await db.insert('album_order', {'album_id': '1', 'position': 0});
  await db.insert('album_notes', {'album_id': '1', 'note': 'Apple note'});
  await db.insert('platform_matches', {
    'album_id': '1',
    'platform': 'spotify',
    'url': 'https://open.spotify.com/album/apple',
  });
  await db.insert('master_release_map', {'master_id': '1', 'release_id': '2'});
}

/// What another collection has about its own album 1, from Deezer.
Map<String, Object?> _deezerBackup() => {
      'albums': [
        {
          'id': '1',
          'name': 'Other',
          'artist': 'Someone',
          'platform': 'deezer',
          'url': 'https://www.deezer.com/album/1',
          'data': '{}',
          'tracks': [
            {'trackId': '77', 'trackName': 'Song', 'trackNumber': 1},
          ],
        },
      ],
      'ratings': [
        {'album_id': '1', 'track_id': '77', 'rating': 4},
      ],
      'custom_lists': [
        {
          'id': 'theirs',
          'name': 'Theirs',
          'albumIds': ['1'],
        },
      ],
      'album_order': ['1'],
      'album_notes': [
        {'album_id': '1', 'note': 'Deezer note'},
      ],
      'platform_matches': [
        {
          'album_id': '1',
          'platform': 'spotify',
          'url': 'https://open.spotify.com/album/deezer',
        },
      ],
      'master_release_map': [
        {'master_id': '5', 'release_id': '6'},
      ],
    };

void main() {
  useTestDatabases();

  test('the service is part of the identity', () {
    String of(String? platform, String? url, [Object id = 1]) =>
        albumIdentity({'id': id, 'platform': platform, 'url': url});

    expect(of('itunes', 'https://music.apple.com/us/album/x/1'), 'itunes:1');
    expect(of('apple_music', null), 'itunes:1');
    expect(of(null, null, '1'), 'itunes:1');
    expect(of('unknown', 'https://www.deezer.com/album/1'), 'deezer:1');
    expect(of('itunes', 'https://a.bandcamp.com/album/x'), 'bandcamp:1');
    expect(
        of('discogs', 'https://www.discogs.com/master/1'), 'discogs-master:1');
    expect(of('discogs', 'https://www.discogs.com/release/1-Artist-Name'),
        'discogs-release:1');
    // These are unique by themselves.
    expect(of('spotify', null, '4aawyAB9vmqN3uQ7FjRGTy'),
        '4aawyAB9vmqN3uQ7FjRGTy');
    expect(of('deezer', null, 'deezer:1'), 'deezer:1');
    expect(serviceAlbumId('discogs-master:1'), '1');
    expect(serviceAlbumId('https://rateyourmusic.com/release/album/a/b/'),
        'https://rateyourmusic.com/release/album/a/b/');
  });

  group('saving', () {
    setUp(fill);

    test('leaves the album of another service alone', () async {
      final before = await _query("SELECT * FROM albums WHERE id = '1'");
      final albums = [
        _deezer,
        _album('discogs', 'https://www.discogs.com/master/1', name: 'M'),
        _album('discogs', 'https://www.discogs.com/release/1', name: 'R'),
      ];
      // Saving again updates the same album.
      for (final album in [...albums, ...albums]) {
        expect(await UserData.addToSavedAlbums(album), isTrue);
      }
      expect(await _query("SELECT * FROM albums WHERE id = '1'"), before);
      expect(await _query("SELECT id FROM tracks WHERE album_id = '1'"),
          hasLength(3));
      expect(
          (await _query('SELECT id, name FROM albums WHERE rowid > 3'))
              .map((row) => '${row['id']} ${row['name']}'),
          ['deezer:1 Other', 'discogs-master:1 M', 'discogs-release:1 R']);
    });

    test('an album of an older version stays under its number', () async {
      await UserData.addToSavedAlbums(_album(
          'itunes', 'https://music.apple.com/us/album/x/1',
          name: 'Zebra 2'));
      expect(await _query('SELECT id FROM albums'), hasLength(3));
      expect(await _query("SELECT name FROM albums WHERE id = '1'"), [
        {'name': 'Zebra 2'}
      ]);
    });

    test('an exported album does not replace another one', () async {
      expect(await UserData.importAlbumJson(jsonEncode(_deezer)), 'deezer:1');
      expect(await UserData.importAlbumJson(jsonEncode(_deezer)), 'deezer:1');
      expect(await _query("SELECT name FROM albums WHERE id = '1'"), [
        {'name': 'Zebra'}
      ]);
    });
  });

  group('collections of older versions', () {
    setUp(() async {
      await fill();
      await _fillAll();
    });

    test('open with everything as it was', () async {
      final before = await _dump();
      final path =
          (await _query('PRAGMA database_list')).first['file']! as String;
      await DatabaseHelper.openForTesting(path);
      expect(await _dump(), before);
      final backup = await BackupConverter.exportBackup();

      await fill();
      final db = await DatabaseHelper.instance.database;
      for (final table in ['ratings', 'tracks', 'albums']) {
        await db.delete(table);
      }
      expect(await BackupConverter.smartImport(backup), isTrue);
      final restored = await _dump();
      for (final table in before.keys.where((table) => table != 'tracks')) {
        if (table == 'custom_lists') continue; // Gains its missing dates.
        expect(restored[table], before[table], reason: table);
      }
    });

    test('keep their albums when a backup has the same number', () async {
      const mine = "SELECT * FROM albums WHERE id = '1'";
      final album = await _query(mine);
      final backup = jsonEncode(_deezerBackup());
      // The second time it finds what the first one stored.
      for (var i = 0; i < 2; i++) {
        expect(await BackupConverter.smartImport(backup), isTrue);
        expect(await _query('SELECT id FROM albums'), hasLength(4));
        expect(await _query(mine), album);
        for (final (table, column, apple, deezer) in const [
          ('tracks', 'id', ['1-0', '1-1', '1-2'], ['77']),
          ('ratings', 'rating', [8.0, 0.0, 9.0], [4.0]),
          ('album_lists', 'list_id', ['mine'], ['theirs']),
          ('album_order', 'position', [1], [0]),
          ('album_notes', 'note', ['Apple note'], ['Deezer note']),
          (
            'platform_matches',
            'url',
            ['https://open.spotify.com/album/apple'],
            ['https://open.spotify.com/album/deezer'],
          ),
        ]) {
          for (final (id, values) in [('1', apple), ('deezer:1', deezer)]) {
            expect(
                (await _query("SELECT $column FROM $table "
                        "WHERE album_id = '$id' ORDER BY rowid"))
                    .map((row) => row[column]),
                values,
                reason: '$table of $id');
          }
        }
        expect(await _query('SELECT master_id FROM master_release_map'),
            hasLength(2));
      }
    });

    test('keep everything when that backup is broken', () async {
      final before = await _dump();
      final broken = _deezerBackup()
        ..['album_notes'] = [
          {
            'album_id': '1',
            'note': ['not', 'text'],
          },
        ];
      expect(await BackupConverter.smartImport(jsonEncode(broken)), isFalse);
      expect(await _dump(), before);
    });

    test('keep their albums when a 1.0 backup has the same number', () async {
      final old = jsonEncode({
        'saved_albums': [jsonEncode(_deezer)],
        'saved_ratings_1': [
          jsonEncode({'trackId': 77, 'rating': 4}),
        ],
        'custom_lists': [
          jsonEncode({
            'id': 'theirs',
            'name': 'Theirs',
            'albumIds': ['1'],
          }),
        ],
        'saved_album_order': ['1'],
      });
      expect(await BackupConverter.smartImport(old), isTrue);
      final db = DatabaseHelper.instance;
      expect((await db.getAlbum('1'))!.name, 'Zebra');
      expect((await db.getAlbum('deezer:1'))!.name, 'Other');
      expect(await db.getRatingsForAlbum('1'), hasLength(3));
      expect(await db.getRatingsForAlbum('deezer:1'), hasLength(1));
      expect(await db.getAlbumIdsForList('mine'), ['1']);
      expect(await db.getAlbumIdsForList('theirs'), ['deezer:1']);
      expect((await db.getAlbumOrder()).first, 'deezer:1');
    });
  });

  test('a 1.0 backup keeps its ids on an empty app', () async {
    await fill();
    await (await DatabaseHelper.instance.database).delete('albums');
    expect(
        await BackupConverter.smartImport(jsonEncode({
          'saved_albums': [
            jsonEncode(_deezer),
            jsonEncode({
              'collectionId': 1,
              'collectionName': 'Same number',
              'artistName': 'A',
            }),
          ],
        })),
        isTrue);
    expect(await _query('SELECT id, name FROM albums'), [
      {'id': '1', 'name': 'Other'},
      {'id': 'itunes:1', 'name': 'Same number'},
    ]);
  });

  final offline =
      MockClient((_) async => throw http.ClientException('offline'));

  testWidgets('a new album does not open with the ratings of another one',
      (tester) async {
    await http.runWithClient(() async {
      await pumpPage(tester, phone, DetailsPage(album: _deezer));
      expect(find.text('Other'), findsWidgets);
      expect(find.text('Song'), findsOneWidget);
      expect(find.text('8.50'), findsNothing);

      final slider = tester.widget<Slider>(find.byType(Slider).first);
      slider.onChanged?.call(6);
      slider.onChangeEnd?.call(6);
      await settle(tester);
      expect(
          await rows(tester,
              "SELECT track_id, rating FROM ratings WHERE album_id = 'deezer:1'"),
          [
            {'track_id': '77', 'rating': 6.0}
          ]);
      expect(await rows(tester, "SELECT name FROM albums WHERE id = '1'"), [
        {'name': 'Zebra'}
      ]);
    }, () => offline);
  });

  testWidgets('search tells apart albums with the same number', (tester) async {
    await http.runWithClient(() async {
      await pumpApp(tester, phone,
          search: (_, __) async => {
                'results': [
                  _deezer,
                  _album('itunes', 'https://music.apple.com/us/album/x/1',
                      name: 'Renamed'),
                ],
              });
      await tester.tap(find.text('Search').last);
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'other');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(find.text('Rate'), findsOneWidget);
      expect(find.text('Rated'), findsOneWidget);

      await tester.tap(find.descendant(
          of: find.byType(SearchPage), matching: find.text('Other')));
      await settle(tester);
      expect(find.byType(DetailsPage), findsOneWidget);
      expect(find.byType(SavedAlbumPage), findsNothing);
      // Lets the time limits of the network requests run out.
      await tester.pump(const Duration(minutes: 1));
    }, () => offline);
  });
}
