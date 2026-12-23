import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rateme/core/services/theme_service.dart';
import 'package:rateme/core/utils/color_utility.dart';
import 'package:rateme/database/database_helper.dart';
import 'package:rateme/features/collection/collection_album.dart';
import 'package:rateme/features/collection/collection_page.dart';
import 'package:rateme/features/home/home_shell.dart';
import 'package:rateme/features/search/search_page.dart';

const _phone = Size(390, 844);
const _desktop = Size(1280, 800);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  var count = 0;

  setUpAll(() => dir = Directory.systemTemp.createTempSync('rateme_test'));
  tearDownAll(() => dir.deleteSync(recursive: true));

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
    await DatabaseHelper.openForTesting('${dir.path}/${count++}.db');
    await addAlbum('1', 'Zebra', 'Beta', ratings: [8, 0, 9]);
    await addAlbum('2', 'Apple', 'Gamma');
    await addAlbum('3', 'Mango', 'Alpha', ratings: [5]);
  }

  /// Database work needs real time, which widget tests stop by default.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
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

  test('the collection loads averages from rated tracks only', () async {
    await fill();
    final albums = {for (final a in await CollectionAlbum.loadAll()) a.id: a};

    expect(albums['1']!.ratingLabel, '8.50');
    expect(albums['2']!.rating, isNull);
    expect(albums['2']!.ratingLabel, '–');
  });

  test('sorting keeps unrated albums last and never changes my order',
      () async {
    await fill();
    await DatabaseHelper.instance.saveAlbumOrder(['2', '3', '1']);
    final albums = await CollectionAlbum.loadAll();
    String ids(CollectionSort sort) =>
        sort.apply(albums).map((a) => a.id).join();

    expect(ids(CollectionSort.ratingDesc), '132');
    expect(ids(CollectionSort.ratingAsc), '312');
    expect(ids(CollectionSort.recent), '312');
    expect(ids(CollectionSort.artistAsc), '312');
    expect(ids(CollectionSort.nameAsc), '231');
    expect(ids(CollectionSort.custom), '231');
  });

  test('text stays readable on every album colour', () {
    double contrast(Color a, Color b) {
      final l = [a.computeLuminance() + 0.05, b.computeLuminance() + 0.05]
        ..sort();
      return l[1] / l[0];
    }

    for (final color in [
      Colors.yellow,
      Colors.white,
      Colors.cyan,
      Colors.red
    ]) {
      expect(
          contrast(
              ColorUtility.readableOn(color, Colors.white, 4.5), Colors.white),
          greaterThanOrEqualTo(4.5));
    }
    expect(ColorUtility.getContrastingColor(Colors.yellow), Colors.black);
    expect(ColorUtility.getContrastingColor(Colors.indigo), Colors.white);
  });

  for (final size in [_phone, _desktop]) {
    testWidgets('collection finds and sorts albums at ${size.width}',
        (tester) async {
      await pumpApp(tester, size);
      expect(find.text('3 albums'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'alpha');
      await tester.pump();
      expect(find.text('Mango'), findsOneWidget);
      expect(find.text('Zebra'), findsNothing);
      expect(find.text('1 album'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'nothing here');
      await tester.pump();
      expect(find.text('No albums match your search.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();

      await tester.tap(find.text('Recently rated'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Title A–Z').last);
      await tester.pumpAndSettle();
      final apple = tester.getTopLeft(find.text('Apple'));
      final mango = tester.getTopLeft(find.text('Mango'));
      expect(apple.dx < mango.dx, isTrue);
      expect(tester.takeException(), isNull);
      await settle(tester);
    });

    testWidgets('search shows saved scores and a rate label at ${size.width}',
        (tester) async {
      await pumpApp(tester, size, search: (query, _) async {
        return {
          'results': [
            {
              'collectionId': 1,
              'collectionName': 'Zebra',
              'artistName': 'Beta',
              'releaseDate': '2024-01-02',
            },
            {
              // Same album from another service.
              'collectionId': 999,
              'collectionName': 'mango',
              'artistName': 'Alpha',
              'releaseDate': '2024-05-05',
            },
            {
              'collectionId': 50,
              'collectionName': 'Zebra Two',
              'artistName': 'Beta',
            },
          ],
        };
      });
      await tester.tap(find.text('Search'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'zebra');
      await tester.pump(const Duration(milliseconds: 600));
      await settle(tester);

      expect(find.text('Zebra Two'), findsOneWidget);
      expect(find.text('Rated'), findsNWidgets(2));
      expect(find.text('8.50'), findsOneWidget);
      expect(find.text('Rate'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('back leaves settings, then the section, then the app',
      (tester) async {
    await pumpApp(tester, _phone);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings page'), findsOneWidget);
    expect(find.text('Collection'), findsOneWidget, reason: 'menu stays');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Settings page'), findsNothing);

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Paste a link'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('3 albums'), findsOneWidget);
    await settle(tester);
  });
}
