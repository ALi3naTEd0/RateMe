import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api_keys.dart';
import '../../core/services/logging.dart';
import '../../core/services/theme_service.dart';
import '../../core/services/user_data.dart';
import '../../core/utils/update_checker.dart';
import '../../core/utils/version_info.dart';
import '../../database/backup_converter.dart';
import '../../database/database_helper.dart';
import '../../ui/widgets/page_layout.dart';
import '../albums/saved_album_page.dart';
import 'advanced_settings_page.dart';
import 'service_keys_dialog.dart';
import 'settings_widgets.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool? _hasSpotify;
  bool? _hasDiscogs;

  @override
  void initState() {
    super.initState();
    _loadServices();
  }

  Future<void> _loadServices() async {
    final spotify = await ApiKeys.hasSpotifyKeys;
    final discogs = await ApiKeys.hasDiscogsKeys;
    if (!mounted) return;
    setState(() {
      _hasSpotify = spotify;
      _hasDiscogs = discogs;
    });
  }

  Future<void> _editKeys(MusicService service) async {
    await showServiceKeysDialog(context, service);
    _loadServices();
  }

  Future<void> _chooseColor() async {
    final chosen = await showDialog<Color>(
      context: context,
      builder: (_) => _ColorDialog(initial: ThemeService.primaryColor),
    );
    if (chosen != null) await ThemeService.setPrimaryColor(chosen);
  }

  Future<void> _saveBackup() async {
    try {
      final json = await BackupConverter.exportBackup();
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Save a backup',
        fileName: 'rateme-$today.json',
        bytes: Uint8List.fromList(utf8.encode(json)),
      );
      if (saved != null && mounted) showMessage(context, 'Backup saved.');
    } catch (e, stack) {
      Logging.severe('Error saving a backup', e, stack);
      if (mounted) showMessage(context, 'The backup could not be saved.');
    }
  }

  Future<void> _restoreBackup() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      dialogTitle: 'Restore a backup',
    );
    if (files.isEmpty || !mounted) return;
    await runTask(context, 'Restoring your backup…', () async {
      final json = await File(files.first.path!).readAsString();
      if (!await DatabaseHelper.instance.importBackupFile(json)) {
        return 'This backup could not be restored. Nothing was changed.';
      }
      await ThemeService.loadSettings();
      return 'Backup restored.';
    });
    _loadServices();
  }

  Future<void> _importAlbum() async {
    try {
      final id = await UserData.importAlbum();
      if (id == null || !mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => SavedAlbumPage(albumId: id)),
      );
    } catch (e, stack) {
      Logging.severe('Error importing an album', e, stack);
      if (mounted) {
        showMessage(context,
            'The album could not be imported. Choose a file made with "Export album".');
      }
    }
  }

  Future<void> _checkForUpdates() async {
    UpdateInfo? update;
    await runTask(context, 'Looking for updates…', () async {
      try {
        update = await UpdateChecker.checkForUpdates();
      } catch (e, stack) {
        Logging.severe('Error checking for updates', e, stack);
        return 'Could not check for updates. Try again later.';
      }
      return update == null ? 'You have the latest version.' : null;
    });
    if (update != null && mounted) await _showUpdate(update!);
  }

  Future<void> _showUpdate(UpdateInfo update) {
    final downloads = UpdateChecker.getRecommendedAssets(
        update.assets, UpdateChecker.detectOS());
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Version ${update.latestVersion} is here'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('You have ${update.currentVersion}.'),
                for (final download in downloads)
                  SettingsRow(
                    title: download.name,
                    subtitle: download.formattedSize,
                    trailing: const Icon(Icons.download),
                    onTap: () =>
                        UpdateChecker.openReleaseDownload(download.downloadUrl),
                  ),
                if (update.releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(update.releaseNotes),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () => UpdateChecker.openReleasePage(update.releaseUrl),
            child: const Text('See release'),
          ),
        ],
      ),
    );
  }

  Future<void> _openLink(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e, stack) {
      Logging.severe('Error opening $url', e, stack);
      if (mounted) showMessage(context, 'The link could not be opened.');
    }
  }

  static String _keysLabel(bool? connected) => switch (connected) {
        null => '',
        true => 'Connected',
        false => 'Needs your own keys',
      };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ThemeService.instance,
        builder: (context, _) => SettingsLayout(
          title: 'Settings',
          children: [
            const SettingsSection('Appearance'),
            SettingsRow(
              wrap: true,
              title: 'Theme',
              trailing: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: ThemeMode.system, label: Text('Auto')),
                  ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                ],
                selected: {ThemeService.themeMode},
                onSelectionChanged: (value) =>
                    ThemeService.setThemeMode(value.first),
              ),
            ),
            SettingsRow(
              title: 'Accent color',
              trailing: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: ThemeService.primaryColor,
                  shape: BoxShape.circle,
                ),
              ),
              onTap: _chooseColor,
            ),
            const SettingsSection('Music services'),
            const SettingsRow(
              title: 'Apple Music and Deezer',
              subtitle: 'Ready to use',
            ),
            SettingsRow(
              title: 'Spotify',
              subtitle: _keysLabel(_hasSpotify),
              onTap: () => _editKeys(MusicService.spotify),
            ),
            SettingsRow(
              title: 'Discogs',
              subtitle: _keysLabel(_hasDiscogs),
              onTap: () => _editKeys(MusicService.discogs),
            ),
            const SettingsSection('Backup'),
            SettingsRow(
              title: 'Save a backup',
              subtitle: 'Everything in one file, service keys included',
              onTap: _saveBackup,
            ),
            SettingsRow(
              title: 'Restore a backup',
              subtitle: 'Adds it to what you have; its ratings replace yours',
              onTap: _restoreBackup,
            ),
            SettingsRow(
              title: 'Import an album',
              subtitle: 'From a file exported by RateMe',
              onTap: _importAlbum,
            ),
            const SettingsSection('About'),
            if (UpdateChecker.updatedByStore)
              SettingsRow(
                title: 'Version',
                subtitle: VersionInfo.fullVersionString,
              )
            else
              SettingsRow(
                title: 'Check for updates',
                subtitle: 'Version ${VersionInfo.fullVersionString}',
                onTap: _checkForUpdates,
              ),
            SettingsRow(
              title: 'Website',
              onTap: () => _openLink('https://ali3nated0.github.io/RateMe/'),
            ),
            SettingsRow(
              title: 'Source code',
              onTap: () => _openLink('https://github.com/ALi3naTEd0/RateMe'),
            ),
            SettingsRow(
              title: 'Support the project',
              onTap: () => _openLink('https://github.com/sponsors/ALi3naTEd0'),
            ),
            const SizedBox(height: 28),
            SettingsRow(
              title: 'Advanced',
              subtitle: 'Repair and clean your data',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const AdvancedSettingsPage())),
            ),
          ],
        ),
      );
}

class _ColorDialog extends StatefulWidget {
  final Color initial;

  const _ColorDialog({required this.initial});

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late Color _color = widget.initial;

  /// The wheel has to follow a color that did not come from it.
  bool _typed = false;
  late final _code = TextEditingController(text: _hex(_color));

  static String _hex(Color color) => (color.toARGB32() & 0xFFFFFF)
      .toRadixString(16)
      .padLeft(6, '0')
      .toUpperCase();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Accent color'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 220,
                child: ColorWheelPicker(
                  color: _color,
                  shouldUpdate: _typed,
                  onChanged: (color) => setState(() {
                    _typed = false;
                    _color = color;
                    _code.text = _hex(color);
                  }),
                  onWheel: (_) {},
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _code,
                decoration: InputDecoration(
                  labelText: 'Color code',
                  prefixText: '#',
                  suffixIcon: Icon(Icons.circle, color: _color),
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
                  LengthLimitingTextInputFormatter(6),
                ],
                onChanged: (code) {
                  if (code.length != 6) return;
                  setState(() {
                    _typed = true;
                    _color = Color(0xFF000000 | int.parse(code, radix: 16));
                  });
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_color),
            child: const Text('Save'),
          ),
        ],
      );
}
