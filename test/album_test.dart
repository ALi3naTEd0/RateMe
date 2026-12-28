import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rateme/core/services/theme_service.dart';
import 'package:rateme/database/database_helper.dart';
import 'package:rateme/features/albums/details_page.dart';
import 'package:rateme/features/albums/saved_album_page.dart';
import 'package:rateme/ui/widgets/share_widget.dart';

import 'helpers.dart';

void main() {
  useTestDatabases();

  for (final size in [phone, desktop, const Size(320, 600)]) {
    testWidgets('a saved album shows and stores ratings at ${size.width}',
        (tester) async {
      await pumpPage(tester, size, const SavedAlbumPage(albumId: '1'));
      expect(find.text('Zebra'), findsOneWidget);
      expect(find.text('8.50'), findsOneWidget);
      expect(find.text('2 January 2024 · 3 tracks · 3 min'), findsOneWidget);
      expect(find.text('Track 2'), findsOneWidget);

      final slider = tester.widget<Slider>(find.byType(Slider).at(1));
      expect(slider.value, 0);
      slider.onChanged!(4);
      slider.onChanged!(7);
      await settle(tester);
      expect(find.text('8.00'), findsOneWidget);
      final saved = await rows(tester,
          "SELECT rating FROM ratings WHERE album_id='1' AND track_id='1-1'");
      expect(saved.map((row) => row['rating']), [7.0]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rating a new album saves it at ${size.width}', (tester) async {
      await pumpPage(
          tester,
          size,
          const DetailsPage(album: {
            'collectionId': 77,
            'collectionName': 'New One With Quite A Long Name',
            'artistName': 'Someone',
            'platform': 'itunes',
            'releaseDate': '2020-05-06T00:00:00Z',
            'tracks': [
              {
                'trackId': 771,
                'trackName': 'First',
                'trackNumber': 1,
                'trackTimeMillis': 61000,
              },
              {
                'trackId': 772,
                'trackName': 'Second',
                'trackNumber': 2,
                'trackTimeMillis': 62000,
              },
            ],
          }));
      expect(await rows(tester, "SELECT id FROM albums WHERE id='itunes:77'"),
          isEmpty);

      tester.widget<Slider>(find.byType(Slider).first).onChanged!(9);
      await settle(tester);
      expect(await rows(tester, "SELECT id FROM albums WHERE id='itunes:77'"),
          hasLength(1));
      expect(
          await rows(
              tester, "SELECT rating FROM ratings WHERE album_id='itunes:77'"),
          hasLength(1));
      expect(tester.takeException(), isNull);

      // Opened again from the collection it looks the same.
      await tester.pumpWidget(MaterialApp(
          theme: ThemeService.darkTheme,
          home: const SavedAlbumPage(albumId: 'itunes:77')));
      await settle(tester);
      expect(find.text('First'), findsOneWidget);
      expect(find.text('9.00'), findsOneWidget);
      expect(find.text('6 May 2020 · 2 tracks · 2 min'), findsOneWidget);
      // Lets the time limits of the network requests run out.
      await tester.pump(const Duration(minutes: 1));
    });
  }

  testWidgets('lists and shared images take the album color', (tester) async {
    const yellow = Color(0xFFC3B41E);
    await pumpPage(tester, desktop, const SizedBox());
    await tester.runAsync(
        () => DatabaseHelper.instance.saveDominantColor('1', '#c3b41e'));
    await tester.pumpWidget(MaterialApp(
        theme: ThemeService.darkTheme,
        home: const SavedAlbumPage(albumId: '1')));
    await settle(tester);
    ColorScheme colorsAt(Finder finder) =>
        Theme.of(tester.element(finder)).colorScheme;

    await tester.tap(find.text('Add to list'));
    await settle(tester);
    expect(colorsAt(find.text('Done')).primary, yellow);
    await tester.tap(find.text('Done'));
    await settle(tester);

    await tester.tap(find.byTooltip('Share as image'));
    await settle(tester);
    expect(colorsAt(find.text('Save image')).primary, yellow);
    final image = find.byType(ShareWidget);
    final header = find.descendant(
        of: image,
        matching: find.byWidgetPredicate(
            (widget) => widget is Container && widget.color == yellow));
    expect(header, findsOneWidget);

    // The picture can be light while the app is dark.
    final track = find.descendant(of: image, matching: find.text('Track 1'));
    expect(colorsAt(track).brightness, Brightness.dark);
    await tester.tap(find.text('Light'));
    await settle(tester);
    expect(colorsAt(track).brightness, Brightness.light);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('shared images do not depend on the screen', (tester) async {
    for (final size in [const Size(320, 640), desktop]) {
      await pumpPage(tester, size, const SavedAlbumPage(albumId: '1'));
      await tester.tap(find.byTooltip('Share as image'));
      await settle(tester);
      final picture = find.descendant(
          of: find.byType(ShareWidget), matching: find.byType(RepaintBoundary));
      expect(tester.getSize(picture.first).width, ShareWidgetState.imageWidth);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    }
  });

  testWidgets('an album joins a new list and leaves it', (tester) async {
    await pumpPage(tester, phone, const SavedAlbumPage(albumId: '1'));
    await tester.tap(find.text('Add to list'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Favourites');
    await tester.pump();
    await tester.tap(find.text('Create “Favourites”'));
    await settle(tester);
    const sql = "SELECT * FROM album_lists WHERE album_id='1'";
    expect(await rows(tester, sql), hasLength(1));

    await tester.tap(find.byType(CheckboxListTile));
    await settle(tester);
    expect(await rows(tester, sql), isEmpty);
    expect(tester.takeException(), isNull);
  });

  // Half of a screen, a third, and just around the changes of layout.
  for (final width in <double>[1100, 1099, 950, 740, 739, 600, 520, 519]) {
    testWidgets('an album has room for its texts at $width', (tester) async {
      await pumpPage(
          tester, Size(width, 900), const SavedAlbumPage(albumId: '1'));
      expect(tester.getSize(find.text('Track 1')).width, greaterThan(50));
      expect(tester.getSize(find.text('Track 1')).height, lessThan(30));
      // The links fill the panel, or follow the tracks when there is none.
      final links = tester.getTopLeft(find.text('Listen on'));
      final lastTrack = tester.getTopLeft(find.text('Track 3'));
      expect(links.dx < lastTrack.dx - 100, width >= 740);
      final slider = tester.getSize(find.byType(Slider).first);
      expect(slider.width, greaterThanOrEqualTo(200));
      expect(tester.takeException(), isNull);
      // Lets the time limits of the network requests run out.
      await tester.pump(const Duration(minutes: 1));
    });
  }
}
