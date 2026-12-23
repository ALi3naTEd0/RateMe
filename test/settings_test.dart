import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rateme/core/services/theme_service.dart';
import 'package:rateme/features/settings/settings_page.dart';

import 'helpers.dart';

void main() {
  useTestDatabases();

  Future<void> open(WidgetTester tester, String title) async {
    await tester.ensureVisible(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  for (final size in [phone, desktop, const Size(320, 600)]) {
    testWidgets('settings change the theme and explain the keys at $size',
        (tester) async {
      await tester.runAsync(() => ThemeService.setThemeMode(ThemeMode.dark));
      await pumpPage(tester, size, const SettingsPage());
      expect(find.text('Needs your own free keys'), findsNWidgets(2));

      await tester.tap(find.text('Light'));
      await settle(tester);
      expect(ThemeService.themeMode, ThemeMode.light);
      expect(
          (await rows(
                  tester, "SELECT value FROM settings WHERE key = 'themeMode'"))
              .single['value'],
          'light');

      await open(tester, 'Accent color');
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), '2a6f4d');
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(ThemeService.primaryColor, const Color(0xFF2A6F4D));
      await open(tester, 'Accent color');
      expect(find.text('2A6F4D'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Spotify'));
      await tester.tap(find.text('Spotify'));
      await settle(tester);
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(find.text('Both fields are needed.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('everything is only deleted after confirming', (tester) async {
    await pumpPage(tester, phone, const SettingsPage());
    await open(tester, 'Advanced');
    await open(tester, 'Delete everything');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await rows(tester, 'SELECT id FROM albums'), hasLength(3));

    await open(tester, 'Delete everything');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete everything'));
    await settle(tester);
    await settle(tester);
    expect(find.text('Everything was deleted.'), findsOneWidget);
    expect(await rows(tester, 'SELECT id FROM albums'), isEmpty);
    expect(await rows(tester, 'SELECT * FROM ratings'), isEmpty);
    expect(tester.takeException(), isNull);
  });
}
