import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rateme/core/services/theme_service.dart';
import 'package:rateme/database/database_helper.dart';
import 'package:rateme/features/collection/collection_page.dart';
import 'package:rateme/features/home/home_shell.dart';
import 'package:rateme/features/search/search_page.dart';

const phone = Size(390, 844);
const desktop = Size(1280, 800);

late Directory _dir;
var _count = 0;

/// Gives every test of a file its own empty databases.
void useTestDatabases() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => _dir = Directory.systemTemp.createTempSync('rateme_test'));
  tearDownAll(() => _dir.deleteSync(recursive: true));
}

Future<void> addAlbum(String id, String name, String artist,
    {String date = '2024-01-02', List<double> ratings = const []}) async {
  final db = await DatabaseHelper.instance.database;
  await db.insert('albums', {
    'id': id,
    'name': name,
    'artist': artist,
    'platform': 'itunes',
    'release_date': date,
    'data': '{}',
  });
  for (final (i, rating) in ratings.indexed) {
    await db.insert('tracks', {
      'id': '$id-$i',
      'album_id': id,
      'name': 'Track ${i + 1}',
      'position': i + 1,
      'duration_ms': 60000,
      'data': '{}',
    });
    await db.insert('ratings', {
      'album_id': id,
      'track_id': '$id-$i',
      'rating': rating,
      'timestamp': '2025-01-0${int.parse(id)}T00:00:00.000',
    });
  }
}

Future<void> fill() async {
  await DatabaseHelper.openForTesting('${_dir.path}/${_count++}.db');
  await addAlbum('1', 'Zebra', 'Beta', ratings: [8, 0, 9]);
  await addAlbum('2', 'Apple', 'Gamma');
  await addAlbum('3', 'Mango', 'Alpha', ratings: [5]);
}

/// Database work needs real time, which widget tests stop by default. Queries
/// are answered in order, so each round waits for the ones already sent, no
/// matter how slow the computer is.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() async {
      await (await DatabaseHelper.instance.database).rawQuery('SELECT 1');
      await Future<void>.delayed(const Duration(milliseconds: 15));
    });
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> pumpApp(WidgetTester tester, Size size,
    {AlbumSearch? search}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(fill);

  final refresh = LibraryRefresh();
  final shell = GlobalKey<HomeShellState>();
  await tester.pumpWidget(MaterialApp(
    theme: ThemeService.lightTheme,
    home: HomeShell(
      key: shell,
      refresh: refresh,
      destinations: [
        HomeDestination(
          label: 'Collection',
          icon: Icons.album,
          page: CollectionPage(
            refresh: refresh,
            onOpenSettings: () => shell.currentState!.openSettings(),
            onOpenSearch: () => shell.currentState!.select(1),
          ),
        ),
        HomeDestination(
          label: 'Search',
          icon: Icons.search,
          page: SearchPage(refresh: refresh, search: search),
        ),
      ],
      settingsBuilder: (_) => const Scaffold(body: Text('Settings page')),
    ),
  ));
  await settle(tester);
}

Future<void> pumpPage(WidgetTester tester, Size size, Widget page) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(fill);
  await tester
      .pumpWidget(MaterialApp(theme: ThemeService.darkTheme, home: page));
  await settle(tester);
}

Future<List<Map<String, Object?>>> rows(
        WidgetTester tester, String sql) async =>
    (await tester.runAsync(
        () async => (await DatabaseHelper.instance.database).rawQuery(sql)))!;
