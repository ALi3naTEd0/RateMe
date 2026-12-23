import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rateme/core/services/theme_service.dart';
import 'package:rateme/database/database_helper.dart';
import 'package:rateme/features/custom_lists/lists_page.dart';
import 'package:rateme/features/home/home_shell.dart';

import 'helpers.dart';

void main() {
  useTestDatabases();

  for (final size in [phone, desktop]) {
    testWidgets('a list is made, filled, emptied and undone at ${size.width}',
        (tester) async {
      await pumpPage(tester, size, ListsPage(refresh: LibraryRefresh()));
      await tester.tap(find.text('New list'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Best of all');
      await tester.tap(find.text('Create'));
      await settle(tester);
      expect(find.textContaining('This list is empty'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await settle(tester);

      final id = (await rows(tester, 'SELECT id FROM custom_lists')).single;
      await tester.runAsync(() async {
        final db = await DatabaseHelper.instance.database;
        for (final (i, album) in ['3', '1', '404'].indexed) {
          await db.insert('album_lists',
              {'list_id': id['id'], 'album_id': album, 'position': i});
        }
      });
      await tester.pumpWidget(MaterialApp(
          theme: ThemeService.lightTheme,
          home: ListsPage(key: UniqueKey(), refresh: LibraryRefresh())));
      await settle(tester);
      expect(find.text('3 albums'), findsOneWidget);
      await tester.tap(find.text('Best of all'));
      await settle(tester);
      expect(tester.getTopLeft(find.text('Mango')).dy,
          lessThan(tester.getTopLeft(find.text('Zebra')).dy));

      Future<List<Object?>> stored() async => [
            for (final row in await rows(
                tester, 'SELECT album_id FROM album_lists ORDER BY position'))
              row['album_id'],
          ];
      await tester.tap(find.byTooltip('More').at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from list'));
      await settle(tester);
      expect(find.text('Mango'), findsNothing);
      expect(await stored(), ['1', '404']);
      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(await stored(), ['3', '1', '404']);
      expect(tester.takeException(), isNull);
    });
  }
}
