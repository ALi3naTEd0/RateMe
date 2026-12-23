import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rateme/database/backup_converter.dart';
import 'package:rateme/database/database_helper.dart';

const _tables = [
  'albums',
  'tracks',
  'ratings',
  'custom_lists',
  'album_lists',
  'album_order',
  'custom_list_order',
  'album_notes',
  'platform_matches',
  'master_release_map',
  'settings',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  var count = 0;

  Future<void> openEmptyDatabase() =>
      DatabaseHelper.openForTesting('${dir.path}/${count++}.db');

  Future<Map<String, List<Map<String, Object?>>>> dump() async {
    final db = await DatabaseHelper.instance.database;
    return {
      for (final table in _tables)
        table: [
          for (final row in await db.query(table, orderBy: '1, 2'))
            {
              ...row,
              if (table == 'tracks') 'data': jsonDecode('${row['data']}'),
            },
        ],
    };
  }

  Future<void> insert(String table, Map<String, Object?> row) async =>
      (await DatabaseHelper.instance.database).insert(table, row);

  Future<void> fill() async {
    // '007' checks that ids are not turned into numbers.
    for (final id in ['1', '007']) {
      await insert('albums', {
        'id': id,
        'name': 'Álbum $id',
        'artist': 'Artist',
        'artwork_url': 'https://example.com/$id.jpg',
        'url': 'https://example.com/$id',
        'platform': 'bandcamp',
        'release_date': '2020-01-02T00:00:00.000',
        'data': '{"genre":"Rock"}',
        'dominant_color': '#FF112233',
      });
      await insert('tracks', {
        'id': 't$id',
        'album_id': id,
        'name': 'Song',
        'position': 1,
        'duration_ms': 1000,
        'data': jsonEncode({
          'trackId': 't$id',
          'trackName': 'Song',
          'trackNumber': 1,
          'trackTimeMillis': 1000,
          'disc': 2,
        }),
      });
    }
    await insert('ratings', {
      'album_id': '007',
      'track_id': 't007',
      'rating': 8.5,
      'timestamp': '2021-05-05T00:00:00.000',
    });
    for (final (position, id) in ['b', 'a'].indexed) {
      await insert('custom_lists', {
        'id': id,
        'name': 'List $id',
        'description': '',
        'createdAt': '2021-01-01',
        'updatedAt': '2021-01-02',
      });
      await insert('custom_list_order', {'list_id': id, 'position': position});
    }
    for (final (position, id) in ['007', '1'].indexed) {
      await insert('album_lists',
          {'list_id': 'a', 'album_id': id, 'position': position});
      await insert('album_order', {'album_id': id, 'position': position});
    }
    await insert(
        'album_notes', {'album_id': '007', 'note': 'Línea 1\n"dos" 🎵'});
    await insert('platform_matches', {
      'album_id': '007',
      'platform': 'spotify',
      'url': 'https://example.com/s',
      'verified': 1,
      'timestamp': '2021-01-01',
    });
    await insert('master_release_map',
        {'master_id': 'm', 'release_id': 'r', 'timestamp': '2021-01-01'});
    await insert('settings', {'key': 'albumSortOrder', 'value': '3'});
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rateme_test_');
    await openEmptyDatabase();
  });

  tearDown(() async {
    await (await DatabaseHelper.instance.database).close();
    // Forget the closed database; the next setUp opens its own.
    await dir.delete(recursive: true);
  });

  test('a backup restores every table on an empty app', () async {
    await fill();
    final original = await dump();
    for (final table in _tables) {
      expect(original[table], isNotEmpty, reason: table);
    }
    final backup = await BackupConverter.exportBackup();

    await openEmptyDatabase();
    expect(await BackupConverter.smartImport(backup), isTrue);
    expect(await dump(), original);

    // Importing it again over the same data changes nothing.
    expect(await BackupConverter.smartImport(backup), isTrue);
    expect(await dump(), original);
  });

  test('importing keeps what was already in the app', () async {
    await fill();
    final backup = await BackupConverter.exportBackup();

    await openEmptyDatabase();
    await insert('albums', {'id': 'x', 'name': 'Mine', 'artist': 'Me'});
    await insert('album_order', {'album_id': 'x', 'position': 0});
    await insert('album_notes', {'album_id': 'x', 'note': 'mine'});
    expect(await BackupConverter.smartImport(backup), isTrue);

    expect(await DatabaseHelper.instance.getAlbumOrder(), ['007', '1', 'x']);
    expect((await dump())['album_notes'], hasLength(2));
  });

  test('imports backups from the old list menu', () async {
    // It stored album_lists and album_order as rows, and settings that the
    // app had already created.
    await insert('settings', {'key': 'albumSortOrder', 'value': '0'});
    final old = jsonEncode({
      'albums': [
        {'id': '1', 'name': 'One', 'artist': 'A', 'data': '{}'},
        {'id': '2', 'name': 'Two', 'artist': 'A', 'data': '{}'},
      ],
      'ratings': <Object>[],
      'custom_lists': [
        {'id': 'l', 'name': 'List'},
      ],
      'album_lists': [
        {'list_id': 'l', 'album_id': '1', 'position': 1},
        {'list_id': 'l', 'album_id': '2', 'position': 0},
      ],
      'album_order': [
        {'album_id': '2', 'position': 0},
        {'album_id': '1', 'position': 1},
      ],
      'settings': [
        {'key': 'albumSortOrder', 'value': '3'},
      ],
      '_backup_meta': {'version': 2, 'format': 'sqlite'},
    });
    expect(await BackupConverter.smartImport(old), isTrue);

    final db = DatabaseHelper.instance;
    expect(await db.getAlbumOrder(), ['2', '1']);
    expect(await db.getAlbumIdsForList('l'), ['2', '1']);
    expect(await db.getSetting('albumSortOrder'), '3');
  });

  test('a failed import changes nothing', () async {
    await fill();
    final original = await dump();
    final broken = jsonEncode({
      'albums': [
        {'id': 'new', 'name': 'New', 'artist': 'A', 'data': '{}'},
      ],
      'ratings': <Object>[],
      'album_notes': [
        {
          'album_id': 'new',
          'note': ['not', 'text'],
        },
      ],
    });
    expect(await BackupConverter.smartImport(broken), isFalse);
    expect(await BackupConverter.smartImport('{"other":"file"}'), isFalse);
    expect(await BackupConverter.smartImport('not json'), isFalse);
    expect(await dump(), original);
  });
}
