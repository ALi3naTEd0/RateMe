import 'package:flutter/material.dart';

import '../../core/services/theme_service.dart';
import '../../core/services/user_data.dart';
import '../../core/utils/album_migration_utility.dart';
import '../../core/utils/color_utility.dart';
import '../../core/utils/date_fixer_utility.dart';
import '../../core/utils/debug_util.dart';
import '../../core/utils/deezer_artwork_fixer.dart';
import '../../database/cleanup_utility.dart';
import '../../database/database_helper.dart';
import '../../database/migration_progress_page.dart';
import '../../database/track_recovery_utility.dart';
import '../../ui/widgets/page_layout.dart';
import '../../ui/widgets/platform_match_cleaner.dart';
import 'settings_widgets.dart';

/// Tools that are only needed when something is wrong with the data.
class AdvancedSettingsPage extends StatefulWidget {
  const AdvancedSettingsPage({super.key});

  @override
  State<AdvancedSettingsPage> createState() => _AdvancedSettingsPageState();
}

class _AdvancedSettingsPageState extends State<AdvancedSettingsPage> {
  int _size = 0;

  @override
  void initState() {
    super.initState();
    _loadSize();
  }

  Future<void> _loadSize() async {
    final size = await UserData.getDatabaseSize();
    if (mounted) setState(() => _size = size);
  }

  static String _megabytes(int bytes) =>
      '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

  Future<bool> _confirm(String title, String text, String action,
      {bool destructive = false}) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return (confirmed ?? false) && mounted;
  }

  Future<void> _optimize() async {
    await runTask(context, 'Optimizing…', () async {
      final db = DatabaseHelper.instance;
      final before = await db.getDatabaseSize();
      if (!await db.checkDatabaseIntegrity()) {
        return 'The database is damaged. Restore your last backup.';
      }
      await db.vacuumDatabase();
      await (await db.database).execute('ANALYZE');
      final saved = before - await db.getDatabaseSize();
      return saved > 0 ? 'Done, ${_megabytes(saved)} freed.' : 'Done.';
    });
    _loadSize();
  }

  Future<void> _fixDates() async {
    final result = await DateFixerUtility.runWithDialog(context,
        onlyDeezer: true, onlyMissingDates: true);
    if (mounted) {
      showMessage(
          context,
          '${result.fixed} dates fixed, ${result.failed} not found, '
          '${result.skipped} skipped.');
    }
  }

  Future<void> _fixCovers() => runTask(context, 'Improving covers…', () async {
        final result = await DeezerArtworkFixer.fixAllDeezerArtwork();
        return '${result['updated']} covers improved, '
            '${result['errors']} failed.';
      });

  Future<void> _convert() async {
    if (!await _confirm(
        'Convert old albums?',
        'Updates albums saved by older versions of the app. It can take a '
            'while with a large collection.',
        'Convert')) {
      return;
    }
    if (!mounted) return;
    await runTask(context, 'Converting albums…', () async {
      final count = await AlbumMigrationUtility.migrateAlbumFormats();
      return '$count albums converted.';
    });
  }

  Future<void> _migrate() async {
    if (!await _confirm(
        'Bring data from an old version?',
        'Moves what versions before the current database saved. You only need '
            'this if albums are missing after updating.',
        'Continue')) {
      return;
    }
    if (!mounted) return;
    final done = await Navigator.of(context).push<Object?>(
        MaterialPageRoute(builder: (_) => const MigrationProgressPage()));
    if (done == true && mounted) showMessage(context, 'Your data was moved.');
  }

  Future<void> _deleteEverything() async {
    if (!await _confirm(
        'Delete everything?',
        'All albums, ratings, notes, lists, settings and service keys will be '
            'deleted. This cannot be undone.',
        'Delete everything',
        destructive: true)) {
      return;
    }
    if (!mounted) return;
    await runTask(context, 'Deleting…', () async {
      final helper = DatabaseHelper.instance;
      final db = await helper.database;
      await db.transaction((txn) async {
        final tables = await txn.query('sqlite_master',
            columns: ['name'],
            where: "type = 'table' AND name NOT LIKE 'sqlite_%' "
                "AND name != 'android_metadata'");
        for (final table in tables) {
          await txn.delete('"${table['name']}"');
        }
      });
      // Gives the space back.
      await helper.vacuumDatabase();
      await ThemeService.setPrimaryColor(ColorUtility.defaultColor);
      await ThemeService.setThemeMode(ThemeMode.system);
      return 'Everything was deleted.';
    });
    _loadSize();
  }

  @override
  Widget build(BuildContext context) => SettingsLayout(
        title: 'Advanced',
        children: [
          const SettingsSection('Repair albums'),
          SettingsRow(
            title: 'Recover missing tracks',
            subtitle: 'For albums that open without tracks',
            onTap: () => runTask(context, 'Recovering tracks…', () async {
              await TrackRecoveryUtility.runFullRecovery();
              return 'Tracks recovered.';
            }),
          ),
          SettingsRow(
            title: 'Fix release dates',
            subtitle: 'Deezer albums without a date',
            onTap: _fixDates,
          ),
          SettingsRow(
            title: 'Improve covers',
            subtitle: 'Deezer albums with a blurry cover',
            onTap: _fixCovers,
          ),
          SettingsRow(
            title: 'Update Bandcamp tracks',
            onTap: () => runTask(context, 'Updating Bandcamp…', () async {
              await CleanupUtility.fixBandcampTrackIds();
              return 'Bandcamp albums updated.';
            }),
          ),
          const SettingsSection('Links to other services'),
          SettingsRow(
            title: 'Find wrong links',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const PlatformMatchCleanerWidget())),
          ),
          SettingsRow(
            title: 'Remove duplicate links',
            onTap: () => runTask(context, 'Removing duplicates…', () async {
              await CleanupUtility.cleanupPlatformMatches();
              return 'Duplicate links removed.';
            }),
          ),
          const SettingsSection('Old versions'),
          SettingsRow(title: 'Convert old albums', onTap: _convert),
          SettingsRow(title: 'Bring data from an old version', onTap: _migrate),
          const SettingsSection('Database'),
          SettingsRow(
            title: 'Optimize',
            subtitle: _size > 0 ? '${_megabytes(_size)} in use' : null,
            onTap: _optimize,
          ),
          SettingsRow(
            title: 'Reconnect',
            subtitle: 'If the app stops saving',
            onTap: () => runTask(context, 'Reconnecting…', () async {
              await DatabaseHelper.instance.fixDatabaseLocks();
              return 'Reconnected.';
            }),
          ),
          SettingsRow(
            title: 'Technical details',
            onTap: () => DebugUtil.showDebugReport(context),
          ),
          const SizedBox(height: 28),
          SettingsRow(
            title: 'Delete everything',
            destructive: true,
            onTap: _deleteEverything,
          ),
        ],
      );
}
