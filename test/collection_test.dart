import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rateme/core/utils/color_utility.dart';
import 'package:rateme/database/database_helper.dart';
import 'package:rateme/features/collection/collection_album.dart';
import 'package:rateme/features/collection/collection_page.dart';

import 'helpers.dart';

void main() {
  useTestDatabases();

  test('text on an album panel is readable on any color', () {
    for (var hue = 0.0; hue < 360; hue += 15) {
      for (final saturation in [0.0, 0.5, 1.0]) {
        for (var lightness = 0.0; lightness <= 1; lightness += 0.1) {
          final (:background, :ink) = ColorUtility.panel(
              HSLColor.fromAHSL(1, hue, saturation, lightness).toColor(),
              dim: hue % 30 == 0);
          final a = background.computeLuminance() + 0.05;
          final b = ink.computeLuminance() + 0.05;
          expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5));
        }
      }
    }
    // A yellow cover stays yellow.
    const yellow = Color(0xFFC3B41E);
    expect(ColorUtility.panel(yellow).background, yellow);
  });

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

  for (final size in [phone, desktop]) {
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
    await pumpApp(tester, phone);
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

  testWidgets('the menu follows the size of the window', (tester) async {
    await pumpApp(tester, desktop);
    expect(find.text('Rate Me!'), findsOneWidget);

    tester.view.physicalSize = const Size(950, 1000);
    await settle(tester);
    expect(find.text('Rate Me!'), findsNothing);
    expect(find.text('Search'), findsNothing);
    await tester.tap(find.byTooltip('Search'));
    await settle(tester);
    expect(find.text('Paste a link'), findsOneWidget);

    tester.view.physicalSize = phone;
    await settle(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Paste a link'), findsOneWidget, reason: 'same page');
    expect(tester.takeException(), isNull);
  });
}
