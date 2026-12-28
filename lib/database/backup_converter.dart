import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:sqflite/sqflite.dart';
import 'database_helper.dart'; // Add database helper import
import '../core/models/album_model.dart';
import '../core/services/logging.dart';
import '../core/services/theme_service.dart';
import '../core/utils/album_identity.dart';

/// Tool for converting old backup files to new model format
class BackupConverter {
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// Convert a backup file to new format - no longer needs context parameter
  static Future<bool> convertBackupFile() async {
    try {
      // 1. Select the old backup file
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        dialogTitle: 'Select old backup file to convert',
      );

      if (result.isEmpty) {
        _showSnackBar('No file selected');
        return false;
      }

      // 2. Read the file
      final file = File(result.first.path!);
      final jsonData = await file.readAsString();
      final data = jsonDecode(jsonData);

      // 3. Get navigator from global key
      final navigator = navigatorKey.currentState;
      if (navigator == null) return false;

      final previewResult = await _showPreviewDialog(data);
      if (previewResult != true) {
        return false;
      }

      // 4. Convert all albums to new format
      final convertedData = await _convertBackupData(data);

      // 5. Save the converted backup
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final newFilename = 'rateme_converted_backup_$timestamp.json';

      final outputUri = await FilePicker.saveFile(
        dialogTitle: 'Save converted backup as',
        fileName: newFilename,
        bytes: Uint8List.fromList(utf8.encode(jsonEncode(convertedData))),
      );

      if (outputUri == null) {
        _showSnackBar('Save cancelled');
        return false;
      }

      _showSnackBar('Backup converted and saved successfully!');
      return true;
    } catch (e, stack) {
      Logging.severe('Error converting backup', e, stack);
      _showSnackBar('Error converting backup: $e');
      return false;
    }
  }

  /// Import the converted backup directly - no longer needs context parameter
  static Future<bool> importConvertedBackup() async {
    try {
      // 1. Select the old backup file
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        dialogTitle: 'Select backup file to convert and import',
      );

      if (result.isEmpty) {
        _showSnackBar('No file selected');
        return false;
      }

      // 2. Read the file
      final file = File(result.first.path!);
      final jsonData = await file.readAsString();
      final data = jsonDecode(jsonData);

      // 3. Show preview dialog using navigator key
      final previewResult = await _showPreviewDialog(data);
      if (previewResult != true) {
        return false;
      }

      // 4. Convert data
      final convertedData = await _convertBackupData(data);

      // 5. Show confirmation dialog before replacing data
      final confirmResult = await _showConfirmationDialog();
      if (confirmResult != true) {
        return false;
      }

      // 6. Import the converted data
      final db = DatabaseHelper.instance;

      // For each album in the backup
      for (var albumData in convertedData['saved_albums']) {
        try {
          final album = Album.fromJson(jsonDecode(albumData));
          await db.insertAlbum(album);
        } catch (e) {
          Logging.severe('Error importing album: $e');
        }
      }

      // For each rating in the backup
      for (String key in convertedData.keys) {
        if (key.startsWith('saved_ratings_')) {
          for (var ratingData in convertedData[key]) {
            try {
              final rating = jsonDecode(ratingData);
              final albumId = rating['albumId'];
              final trackId = rating['trackId'];
              final ratingValue = rating['rating']?.toDouble() ?? 0.0;

              await db.saveRating(albumId, trackId, ratingValue);
            } catch (e) {
              Logging.severe('Error importing rating: $e');
            }
          }
        }
      }

      // Import custom lists and their album relationships
      if (convertedData.containsKey('custom_lists')) {
        final db = DatabaseHelper.instance;
        for (var listData in convertedData['custom_lists']) {
          try {
            await db.insertCustomList(listData);
            final albumIds = listData['albumIds'] ?? [];
            for (int i = 0; i < albumIds.length; i++) {
              await db.addAlbumToList(albumIds[i], listData['id'], i);
            }
          } catch (e) {
            Logging.severe('Error importing custom list: $e');
          }
        }
      }

      _showSnackBar('Backup converted and imported successfully!');
      return true;
    } catch (e, stack) {
      Logging.severe('Error importing converted backup', e, stack);
      _showSnackBar('Error importing converted backup: $e');
      return false;
    }
  }

  /// Convert backup data to new format
  static Future<Map<String, dynamic>> _convertBackupData(
      Map<String, dynamic> data) async {
    final newData = Map<String, dynamic>.from(data);

    try {
      // Detailed logging
      Logging.severe("Starting backup conversion process");
      Logging.severe("Backup keys found: ${data.keys.join(', ')}");

      // Convert saved albums if they exist
      if (data.containsKey('saved_albums') && data['saved_albums'] is List) {
        List<String> savedAlbums = List<String>.from(data['saved_albums']);
        List<String> newSavedAlbums = [];
        List<String> newAlbumIds = [];

        Logging.severe("Found ${savedAlbums.length} albums to convert");

        int successCount = 0;
        int failureCount = 0;

        for (int i = 0; i < savedAlbums.length; i++) {
          try {
            String albumJson = savedAlbums[i];
            Map<String, dynamic> albumData = jsonDecode(albumJson);

            // Attempt conversion to new format
            Album? album;
            try {
              album = Album.fromLegacy(albumData);
              successCount++;
            } catch (e) {
              Logging.severe(
                  "Failed to convert album directly, applying fixes: $e");

              // Apply fixes to common issues:
              if (!albumData.containsKey('collectionId') &&
                  albumData.containsKey('id')) {
                albumData['collectionId'] = albumData['id'];
                Logging.severe("Fixed missing collectionId using id");
              }

              if (!albumData.containsKey('artistName') &&
                  albumData.containsKey('artist')) {
                albumData['artistName'] = albumData['artist'];
                Logging.severe("Fixed missing artistName using artist");
              }

              if (!albumData.containsKey('collectionName') &&
                  albumData.containsKey('name')) {
                albumData['collectionName'] = albumData['name'];
                Logging.severe("Fixed missing collectionName using name");
              }

              // Try conversion again after fixes
              try {
                album = Album.fromLegacy(albumData);
                successCount++;
                Logging.severe("Successfully converted album after fixes");
              } catch (e2) {
                // Keep the original if it still fails
                Logging.severe("Album conversion failed even after fixes: $e2");
                failureCount++;
                newSavedAlbums.add(albumJson);
                continue;
              }
            }

            // If conversion succeeded, add to new list
            String newAlbumJson = jsonEncode(album.toJson());
            newSavedAlbums.add(newAlbumJson);
            newAlbumIds.add(album.id.toString());
            Logging.severe("Successfully converted album: ${album.name}");
          } catch (e) {
            Logging.severe("Error processing album ${i + 1}: $e");
            failureCount++;
            // Keep the original on any error
            newSavedAlbums.add(savedAlbums[i]);
          }
        }

        Logging.severe(
            "Album conversion summary: $successCount succeeded, $failureCount failed");

        newData['saved_albums'] = newSavedAlbums;

        // Handle album order - either use existing order or create a new one
        if (!data.containsKey('saved_album_order') ||
            (data['saved_album_order'] as List).isEmpty) {
          newData['saved_album_order'] = newAlbumIds;
          Logging.severe(
              "Created new album order with ${newAlbumIds.length} albums");
        } else {
          // Keep original order when possible, but make sure all albums are included
          List<String> albumOrder =
              List<String>.from(data['saved_album_order']);

          // Add any new albums that aren't in the order
          for (String albumId in newAlbumIds) {
            if (!albumOrder.contains(albumId)) {
              albumOrder.add(albumId);
            }
          }

          newData['saved_album_order'] = albumOrder;
          Logging.severe(
              "Preserved and extended album order to ${albumOrder.length} albums");
        }
      }

      // Process custom lists if present
      if (data.containsKey('custom_lists') && data['custom_lists'] is List) {
        List<String> customLists = List<String>.from(data['custom_lists']);
        List<Map<String, dynamic>> newCustomLists = [];

        Logging.severe("Found ${customLists.length} custom lists to process");

        for (String listJson in customLists) {
          try {
            final listData = jsonDecode(listJson);
            final albumIds = listData['albumIds'] ?? [];
            newCustomLists.add({
              'id': listData['id'],
              'name': listData['name'],
              'description': listData['description'] ?? '',
              'albumIds': albumIds,
            });
          } catch (e) {
            Logging.severe('Error processing custom list: $e');
          }
        }

        newData['custom_lists'] = newCustomLists;
      }

      // Process ratings data
      int ratingsKeysCount = 0;
      for (String key in data.keys) {
        if (key.startsWith('saved_ratings_')) {
          ratingsKeysCount++;

          try {
            List<String> ratings = List<String>.from(data[key]);
            List<String> cleanedRatings = [];

            for (String ratingJson in ratings) {
              try {
                Map<String, dynamic> rating = jsonDecode(ratingJson);

                // Ensure all required fields exist
                if (!rating.containsKey('trackId')) {
                  continue; // Skip invalid ratings
                }

                if (!rating.containsKey('position') &&
                    rating.containsKey('trackNumber')) {
                  rating['position'] = rating['trackNumber'];
                }

                if (!rating.containsKey('rating')) {
                  continue; // Skip ratings without a value
                }

                if (!rating.containsKey('timestamp')) {
                  rating['timestamp'] = DateTime.now().toIso8601String();
                }

                cleanedRatings.add(jsonEncode(rating));
              } catch (e) {
                Logging.severe("Error processing rating: $e");
                // Keep original on error
                cleanedRatings.add(ratingJson);
              }
            }

            newData[key] = cleanedRatings;
          } catch (e) {
            Logging.severe("Error processing ratings for $key: $e");
            // Keep original data for this key
          }
        }
      }

      Logging.severe("Processed ratings data for $ratingsKeysCount albums");

      // Add metadata about the conversion
      newData['_conversion'] = {
        'timestamp': DateTime.now().toIso8601String(),
        'version': 1,
      };

      return newData;
    } catch (e, stack) {
      Logging.severe('Error in _convertBackupData', e, stack);
      return data; // Return original data if conversion fails
    }
  }

  /// Show file preview dialog using GlobalKey
  static Future<bool?> _showPreviewDialog(Map<String, dynamic> data) {
    int albumCount = data['saved_albums']?.length ?? 0;
    int listCount = data['custom_lists']?.length ?? 0;

    final navigator = navigatorKey.currentState;
    if (navigator == null) return Future.value(false);

    return navigator.push<bool>(
      PageRouteBuilder(
        barrierColor: Colors.black54,
        opaque: false,
        pageBuilder: (_, __, ___) => Material(
          type: MaterialType.transparency,
          child: Center(
            child: Container(
              margin: const EdgeInsets.all(32),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Convert Backup',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  Text('Found $albumCount saved albums'),
                  Text('Found $listCount custom lists'),
                  const SizedBox(height: 16),
                  const Text(
                    'This will convert all albums to the new model format while preserving all your ratings and custom lists.',
                    style: TextStyle(fontStyle: FontStyle.italic),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => navigator.pop(false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => navigator.pop(true),
                        child: const Text('Convert'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Show confirmation dialog using GlobalKey
  static Future<bool?> _showConfirmationDialog() {
    final navigator = navigatorKey.currentState;
    if (navigator == null) return Future.value(false);

    return navigator.push<bool>(
      PageRouteBuilder(
        barrierColor: Colors.black54,
        opaque: false,
        pageBuilder: (_, __, ___) => Material(
          type: MaterialType.transparency,
          child: Center(
            child: Container(
              margin: const EdgeInsets.all(32),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Import Converted Data',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                      'This will replace all existing data with the converted backup. Continue?'),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => navigator.pop(false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => navigator.pop(true),
                        child: const Text('Import'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Show a snackbar message using the global key
  static void _showSnackBar(String message) {
    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// Import albums, ratings, lists, etc. from a JSON backup file
  static Future<void> importFromJsonFile(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        Logging.severe('Backup file not found: $filePath');
        return;
      }
      final jsonString = await file.readAsString();
      final data = jsonDecode(jsonString);

      final db = DatabaseHelper.instance;

      // Import albums
      if (data['albums'] is List) {
        for (final albumJson in data['albums']) {
          try {
            final album = Album.fromJson(albumJson);
            await db.insertAlbum(album);
          } catch (e) {
            Logging.severe('Failed to import album: $e');
          }
        }
      }

      // Import ratings
      if (data['ratings'] is List) {
        for (final rating in data['ratings']) {
          try {
            await db.saveRating(
              rating['albumId'].toString(),
              rating['trackId'].toString(),
              (rating['rating'] as num).toDouble(),
            );
          } catch (e) {
            Logging.severe('Failed to import rating: $e');
          }
        }
      }

      // Import custom lists and album-list relationships
      if (data['lists'] is List) {
        for (final list in data['lists']) {
          try {
            // Insert the list metadata
            await db.insertCustomList(list);

            // Insert album-list relationships if present
            if (list['albumIds'] is List) {
              final albumIds = List<String>.from(list['albumIds']);
              for (int i = 0; i < albumIds.length; i++) {
                await db.addAlbumToList(albumIds[i], list['id'], i);
              }
            }
          } catch (e) {
            Logging.severe('Failed to import list: $e');
          }
        }
      }

      Logging.severe('Backup import completed from $filePath');
    } catch (e, stack) {
      Logging.severe('Error importing backup', e, stack);
    }
  }

  /// Import from a SharedPreferences-style JSON backup
  static Future<void> importSharedPrefsBackup(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        Logging.severe('Backup file not found: $filePath');
        return;
      }
      final jsonString = await file.readAsString();
      final data = jsonDecode(jsonString);

      final db = DatabaseHelper.instance;

      // Import albums
      if (data['saved_albums'] is List) {
        for (final albumStr in data['saved_albums']) {
          try {
            final albumJson = jsonDecode(albumStr);
            // You may need to adapt this if Album.fromJson doesn't match legacy format
            final album = Album.fromJson(albumJson);
            await db.insertAlbum(album);
          } catch (e) {
            Logging.severe('Failed to import album: $e');
          }
        }
      }

      // Import ratings
      for (final key in data.keys) {
        if (key.startsWith('saved_ratings_')) {
          final albumId = key.replaceFirst('saved_ratings_', '');
          final ratingsList = data[key];
          if (ratingsList is List) {
            for (final ratingStr in ratingsList) {
              try {
                final ratingJson = jsonDecode(ratingStr);
                final trackId = ratingJson['trackId'].toString();
                final rating = (ratingJson['rating'] as num).toDouble();
                await db.saveRating(albumId, trackId, rating);
              } catch (e) {
                Logging.severe('Failed to import rating: $e');
              }
            }
          }
        }
      }

      Logging.severe(
          'SharedPreferences backup import completed from $filePath');
    } catch (e, stack) {
      Logging.severe('Error importing SharedPreferences backup', e, stack);
    }
  }

  /// Import albums from SharedPreferences-style "saved_albums" backup
  static Future<void> importSavedAlbums(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        Logging.severe('Backup file not found: $filePath');
        return;
      }
      final jsonString = await file.readAsString();
      final data = jsonDecode(jsonString);

      final db = DatabaseHelper.instance;

      // Import albums
      if (data['saved_albums'] is List) {
        int count = 0;
        for (final albumStr in data['saved_albums']) {
          try {
            final albumJson = jsonDecode(albumStr);
            // Use fromLegacy for best compatibility with old format
            final album = Album.fromLegacy(albumJson);
            await db.insertAlbum(album);
            count++;
          } catch (e) {
            Logging.severe('Failed to import album: $e');
          }
        }
        Logging.severe('Imported $count albums from saved_albums');
      } else {
        Logging.severe('No saved_albums found in backup');
      }
    } catch (e, stack) {
      Logging.severe('Error importing saved_albums', e, stack);
    }
  }

  /// Import albums and ratings from SharedPreferences-style backup
  static Future<void> importSavedAlbumsAndRatings(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        Logging.severe('Backup file not found: $filePath');
        return;
      }
      final jsonString = await file.readAsString();
      final data = jsonDecode(jsonString);

      final db = DatabaseHelper.instance;

      // Import albums
      if (data['saved_albums'] is List) {
        int count = 0;
        for (final albumStr in data['saved_albums']) {
          try {
            final albumJson = jsonDecode(albumStr);
            // Use fromLegacy for best compatibility with old format
            final album = Album.fromLegacy(albumJson);
            await db.insertAlbum(album);
            count++;
          } catch (e) {
            Logging.severe('Failed to import album: $e');
          }
        }
        Logging.severe('Imported $count albums from saved_albums');
      } else {
        Logging.severe('No saved_albums found in backup');
      }

      // Import ratings
      int ratingsCount = 0;
      for (final key in data.keys) {
        if (key.startsWith('saved_ratings_')) {
          final albumId = key.replaceFirst('saved_ratings_', '');
          final ratingsList = data[key];
          if (ratingsList is List) {
            for (final ratingStr in ratingsList) {
              try {
                final ratingJson = jsonDecode(ratingStr);
                final trackId = ratingJson['trackId'].toString();
                final rating = (ratingJson['rating'] as num).toDouble();
                await db.saveRating(albumId, trackId, rating);
                ratingsCount++;
              } catch (e) {
                Logging.severe('Failed to import rating: $e');
              }
            }
          }
        }
      }
      Logging.severe('Imported $ratingsCount ratings from backup');
    } catch (e, stack) {
      Logging.severe('Error importing saved albums/ratings', e, stack);
    }
  }

  /// Import custom lists from SharedPreferences-style "custom_lists" backup
  static Future<void> importCustomLists(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        Logging.severe('Backup file not found: $filePath');
        return;
      }
      final jsonString = await file.readAsString();
      final data = jsonDecode(jsonString);

      final db = DatabaseHelper.instance;

      // Import custom lists
      if (data['custom_lists'] is List) {
        int count = 0;
        for (final listStr in data['custom_lists']) {
          try {
            final listJson = jsonDecode(listStr);

            // Insert the list metadata
            await db.insertCustomList(listJson);

            // Insert album-list relationships if present
            if (listJson['albumIds'] is List) {
              final albumIds = List<String>.from(listJson['albumIds']);
              for (int i = 0; i < albumIds.length; i++) {
                await db.addAlbumToList(albumIds[i], listJson['id'], i);
              }
            }
            count++;
          } catch (e) {
            Logging.severe('Failed to import custom list: $e');
          }
        }
        Logging.severe('Imported $count custom lists from custom_lists');
      } else {
        Logging.severe('No custom_lists found in backup');
      }
    } catch (e, stack) {
      Logging.severe('Error importing custom_lists', e, stack);
    }
  }

  /// Import album order from SharedPreferences-style "savedAlbumsOrder"
  static Future<void> importAlbumOrder(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        Logging.severe('Backup file not found: $filePath');
        return;
      }
      final jsonString = await file.readAsString();
      final data = jsonDecode(jsonString);

      final db = DatabaseHelper.instance;

      if (data['savedAlbumsOrder'] is List) {
        final albumOrder = List<String>.from(data['savedAlbumsOrder']);
        await db.saveAlbumOrder(albumOrder);
        Logging.severe('Imported album order with ${albumOrder.length} albums');
      } else {
        Logging.severe('No savedAlbumsOrder found in backup');
      }
    } catch (e, stack) {
      Logging.severe('Error importing album order', e, stack);
    }
  }

  /// Import everything from SharedPreferences-style backup
  static Future<void> importAll(String filePath) async {
    try {
      // Read file content first
      final file = File(filePath);
      if (!await file.exists()) {
        Logging.severe('Backup file not found: $filePath');
        return;
      }
      final jsonString = await file.readAsString();

      // Use smartImport instead of individual methods to ensure the best method is chosen
      final success = await smartImport(jsonString);

      if (success) {
        Logging.severe('Completed full import using smart detection');
      } else {
        // Fall back to traditional methods if smart import failed
        await importSavedAlbumsAndRatings(filePath);
        await importCustomLists(filePath);
        await importAlbumOrder(filePath);
        Logging.severe(
            'Completed fallback full import from SharedPreferences backup');
      }
    } catch (e, stack) {
      Logging.severe('Error importing everything', e, stack);
    }
  }

  /// Import from a SharedPreferences-style JSON string.
  static Future<void> importFromSharedPrefsJsonString(String jsonString) async {
    final db = DatabaseHelper.instance;
    final Map<String, dynamic> prefs = json.decode(jsonString);

    // Albums
    final List<String> savedAlbums =
        List<String>.from(prefs['saved_albums'] ?? []);
    int importedAlbums = 0;
    for (final albumJson in savedAlbums) {
      try {
        final albumMap = json.decode(albumJson);
        final album = Album.fromLegacy(albumMap);
        await db.insertAlbum(album);
        importedAlbums++;
      } catch (e) {
        Logging.severe('Failed to import album: $e');
      }
    }
    Logging.severe('Imported $importedAlbums albums from saved_albums');

    // Ratings
    int importedRatings = 0;
    for (final key in prefs.keys) {
      if (key.startsWith('saved_ratings_')) {
        final albumId = key.replaceFirst('saved_ratings_', '');
        final List<String> ratingsList = List<String>.from(prefs[key] ?? []);
        for (final ratingJson in ratingsList) {
          try {
            final ratingMap = json.decode(ratingJson);
            final trackId = ratingMap['trackId'].toString();
            final rating = (ratingMap['rating'] as num?)?.toDouble() ?? 0.0;
            await db.saveRating(albumId, trackId, rating);
            importedRatings++;
          } catch (e) {
            Logging.severe('Failed to import rating: $e');
          }
        }
      }
    }
    Logging.severe('Imported $importedRatings ratings from backup');

    // Custom lists - improved handling
    final List<dynamic> customListsRaw = prefs['custom_lists'] ?? [];
    int importedLists = 0;
    int importedListAlbums = 0;

    Logging.severe('Starting import of ${customListsRaw.length} custom lists');

    for (final listRaw in customListsRaw) {
      try {
        // Handle both Map and String formats
        Map<String, dynamic> listMap;

        if (listRaw is String) {
          listMap = json.decode(listRaw);
        } else if (listRaw is Map) {
          listMap = Map<String, dynamic>.from(listRaw);
        } else {
          continue; // Skip invalid format
        }

        // Extract albumIds with better parsing
        List<String> albumIds = [];

        // Process albumIds as either List or String
        if (listMap.containsKey('albumIds')) {
          final rawAlbumIds = listMap['albumIds'];

          if (rawAlbumIds is List) {
            albumIds = rawAlbumIds.map((id) => id.toString()).toList();
          } else if (rawAlbumIds is String) {
            try {
              // Try to parse as JSON
              final parsed = json.decode(rawAlbumIds);
              if (parsed is List) {
                albumIds = parsed.map((id) => id.toString()).toList();
              }
            } catch (_) {
              // Not valid JSON, maybe comma-separated
              albumIds = rawAlbumIds
                  .split(',')
                  .map((id) => id.trim())
                  .where((id) => id.isNotEmpty)
                  .toList();
            }
          }
        }

        // Make sure albumIds is explicitly set in the map
        listMap['albumIds'] = albumIds;

        // Log what we're going to import
        Logging.severe(
            'Importing custom list "${listMap['name']}" with ${albumIds.length} albums');

        // Use the enhanced insertCustomList method
        await db.insertCustomList(listMap);

        importedLists++;
        importedListAlbums += albumIds.length;
      } catch (e) {
        Logging.severe('Failed to import custom list: $e');
      }
    }

    Logging.severe(
        'Imported $importedLists custom lists with $importedListAlbums album relationships');

    // Album order
    final List<String> albumOrder =
        _savedOrder(prefs).map((id) => '$id').toList();
    if (albumOrder.isNotEmpty) {
      await db.saveAlbumOrder(albumOrder);
      Logging.severe('Imported album order with ${albumOrder.length} albums');
    }

    Logging.severe('Completed full import from SharedPreferences backup');
  }

  /// The order of the albums, which has had three names.
  static List<dynamic> _savedOrder(Map<String, dynamic> data) {
    for (final name in orderKeys) {
      if (data[name] case final List order when order.isNotEmpty) return order;
    }
    return const [];
  }

  static const orderKeys = [
    'album_order',
    'saved_album_order',
    'savedAlbumsOrder',
  ];

  /// Import data from a SharedPreferences-style JSON backup
  static Future<bool> importFromSharedPrefsJson(String jsonString) async {
    try {
      Logging.severe('Importing from SharedPreferences format JSON');

      final Map<String, dynamic> data = json.decode(jsonString);
      final db = DatabaseHelper.instance;

      // Track what we've imported
      final stats = <String, int>{};

      // Where the albums of the backup are stored, by their id in it.
      final storedIds = <String, String>{};
      String stored(String id) => storedIds[id] ?? id;

      // 1. Import albums
      if (data.containsKey('saved_albums')) {
        final List<dynamic> albumJsons = data['saved_albums'];
        int albumCount = 0;

        for (final albumJson in albumJsons) {
          try {
            // Handle both string (old format) and map (new format) album entries
            final Map<String, dynamic> albumData =
                albumJson is String ? json.decode(albumJson) : albumJson;

            // Convert to Album object and save
            final album = Album.fromJson(albumData);
            final id = await db.insertAlbum(album);
            // An old backup can have two albums with the same number, and
            // the rest of it does not tell them apart.
            storedIds.putIfAbsent(
                '${albumData['id'] ?? albumData['collectionId']}', () => id);
            albumCount++;
          } catch (e) {
            Logging.severe('Error importing album: $e');
          }
        }

        stats['albums'] = albumCount;
        Logging.severe('Imported $albumCount albums');
      }

      // 2. Import ratings
      int ratingCount = 0;
      for (final key in data.keys) {
        if (key.startsWith('saved_ratings_')) {
          final albumId = stored(key.replaceFirst('saved_ratings_', ''));
          final List<dynamic> ratingJsons = data[key];

          for (final ratingJson in ratingJsons) {
            try {
              // Handle both string (old format) and map (new format) rating entries
              final Map<String, dynamic> ratingData =
                  ratingJson is String ? json.decode(ratingJson) : ratingJson;

              final trackId = ratingData['trackId'].toString();
              final rating = (ratingData['rating'] is num)
                  ? (ratingData['rating'] as num).toDouble()
                  : double.parse(ratingData['rating'].toString());

              await db.saveRating(albumId, trackId, rating);
              ratingCount++;
            } catch (e) {
              Logging.severe('Error importing rating: $e');
            }
          }
        }
      }

      stats['ratings'] = ratingCount;
      Logging.severe('Imported $ratingCount ratings');

      // 3. Import custom lists - completely rewritten with transaction support
      if (data.containsKey('custom_lists')) {
        int listCount = 0;
        int albumRelationships = 0;

        Logging.severe('Processing custom lists from backup');
        final customListsData = data['custom_lists'];
        final List<dynamic> customLists =
            customListsData is List ? customListsData : [];

        for (final listData in customLists) {
          try {
            // Handle both string (old format) and map (new format)
            Map<String, dynamic> list;

            if (listData is String) {
              // Parse JSON string to Map
              list = json.decode(listData);
            } else if (listData is Map) {
              // Already a Map, just ensure it's the right type
              list = Map<String, dynamic>.from(listData);
            } else {
              // Unexpected format, skip
              Logging.severe('Skipping custom list with unexpected format');
              continue;
            }

            // Ensure list has required fields
            if (!list.containsKey('id') || !list.containsKey('name')) {
              Logging.severe('Skipping invalid custom list missing id or name');
              continue;
            }

            // Extract albumIds list from the custom list
            List<String> albumIds = [];

            // Check different ways albumIds might be stored
            if (list.containsKey('albumIds')) {
              if (list['albumIds'] is List) {
                albumIds = List<String>.from(list['albumIds']);
              } else if (list['albumIds'] is String) {
                try {
                  final parsed = json.decode(list['albumIds']);
                  if (parsed is List) {
                    albumIds = List<String>.from(parsed);
                  }
                } catch (_) {
                  // Not valid JSON, could be comma-separated
                  final rawIds = list['albumIds'] as String;
                  if (rawIds.isNotEmpty) {
                    albumIds = rawIds.split(',').map((e) => e.trim()).toList();
                  }
                }
              }
            }

            Logging.severe(
                'Processed custom list "${list['name']}" with ${albumIds.length} albums');

            // Add albumIds back to the list object (ensuring it's a proper List<String>)
            list['albumIds'] = albumIds.map(stored).toList();

            // Use the enhanced insertCustomList method which handles transaction and relationships
            await db.insertCustomList(list);

            listCount++;
            albumRelationships += albumIds.length;
          } catch (e) {
            Logging.severe('Error importing custom list: $e');
          }
        }

        stats['lists'] = listCount;
        stats['album_list_relationships'] = albumRelationships;
        Logging.severe(
            'Imported $listCount custom lists with $albumRelationships album relationships');
      }

      // 4. Import album order
      final albumIds = _savedOrder(data).map((id) => stored('$id')).toList();
      if (albumIds.isNotEmpty) {
        await db.saveAlbumOrder(albumIds);
        stats['album_order'] = albumIds.length;
        Logging.severe('Imported album order with ${albumIds.length} items');
      }

      // 5. Import custom list order
      if (data.containsKey('custom_list_order')) {
        final List<dynamic> listOrder = data['custom_list_order'];
        if (listOrder.isNotEmpty) {
          final List<String> listIds =
              listOrder.map((id) => id.toString()).toList();
          await db.saveCustomListOrder(listIds);
          stats['custom_list_order'] = listIds.length;
          Logging.severe(
              'Imported custom list order with ${listIds.length} items');
        }
      }

      // 6. Import settings
      if (data.containsKey('settings')) {
        final List<dynamic> settings = data['settings'];
        int settingsCount = 0;

        for (final setting in settings) {
          try {
            final key = setting['key'].toString();
            final value = setting['value'].toString();
            await db.saveSetting(key, value);

            // Special handling for primaryColor to ensure theme updates
            if (key == 'primaryColor') {
              Logging.severe('Found primaryColor in backup: $value');
              // Update theme system with imported color
              await ThemeService.updatePrimaryColorFromImport(value);
            }

            // Special handling for themeMode to ensure theme updates
            if (key == 'themeMode') {
              Logging.severe('Found themeMode in backup: $value');
              // Update theme system with imported mode
              await ThemeService.updateThemeModeFromImport(value);
            }

            settingsCount++;
          } catch (e) {
            Logging.severe('Error importing setting: $e');
          }
        }

        stats['settings'] = settingsCount;
        Logging.severe('Imported $settingsCount settings from SQLite format');
      }

      // 7. After import, verify and log empty lists (but don't use undefined diagnostic class)
      try {
        // Check for any empty lists (lists with no albums) and log them
        final db = await DatabaseHelper.instance.database;

        // Get all custom lists
        final lists = await db.query('custom_lists');

        // For each list, check if it has any albums in the album_lists table
        int emptyListsCount = 0;
        for (final list in lists) {
          final listId = list['id'].toString();
          final listName = list['name'].toString();

          // Count albums for this list
          final albumCountResult = await db.rawQuery(
              'SELECT COUNT(*) as count FROM album_lists WHERE list_id = ?',
              [listId]);

          final albumCount = Sqflite.firstIntValue(albumCountResult) ?? 0;

          if (albumCount == 0) {
            emptyListsCount++;
            Logging.severe(
                'Empty list found after import: "$listName" ($listId)');
          }
        }

        if (emptyListsCount > 0) {
          Logging.severe('Found $emptyListsCount empty lists after import');
        }
      } catch (e) {
        // Silent catch - don't fail the import if verification fails
        Logging.severe('Error checking for empty lists after import: $e');
      }

      // Log overall import stats
      Logging.severe('Import completed: $stats');
      return true;
    } catch (e, stack) {
      Logging.severe('Error importing from SharedPreferences JSON', e, stack);
      return false;
    }
  }

  /// Import a RateMe backup: the current format and the older SQLite ones.
  ///
  /// Merges into the existing collection, with the backup winning on conflicts.
  /// Everything runs in one transaction, so a failed import changes nothing.
  static Future<bool> importFromSqliteJson(String jsonString) async {
    try {
      final Map<String, dynamic> backup = json.decode(jsonString);
      if (backup['albums'] is! List) {
        Logging.severe('Not a RateMe backup: it has no albums');
        return false;
      }

      final db = await DatabaseHelper.instance.database;
      final settings = _rows(backup, 'settings')
          .where((row) => row['key'] != null && row['value'] != null)
          .toList();

      await db.transaction((txn) async {
        final batch = txn.batch();

        // The number of an album of the backup can belong to an album of
        // another service here. Then it gets another id, and so does all that
        // the backup has about it.
        final identities = {
          for (final row
              in await txn.query('albums', columns: ['id', 'platform', 'url']))
            '${row['id']}': albumIdentity(row),
        };
        final storedIds = <String, String>{};
        String stored(Object? id) => storedIds['$id'] ?? '$id';

        void put(String table, Map<String, Object?> row) => batch
            .insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);

        for (final album in _rows(backup, 'albums')) {
          final row = _albumRow(album);
          final id = storedAlbumId(row, identities, keepId: true);
          identities[id] = albumIdentity(row);
          storedIds.putIfAbsent('${row['id']}', () => id);
          put('albums', {...row, 'id': id});
          for (final track in _trackRows(id, album)) {
            put('tracks', track);
          }
        }

        for (final row in _rows(backup, 'ratings')) {
          final rating = double.tryParse('${row['rating']}');
          if (row['album_id'] == null ||
              row['track_id'] == null ||
              rating == null) {
            continue;
          }
          put('ratings', {
            'album_id': stored(row['album_id']),
            'track_id': row['track_id'].toString(),
            'rating': rating,
            'timestamp': row['timestamp'] ?? DateTime.now().toIso8601String(),
          });
        }

        // Backups made from the old list menu keep the albums of each list in
        // a separate table instead of in the list itself.
        final albumsByList = <String, List<String>>{};
        for (final row in _rows(backup, 'album_lists')
          ..sort((a, b) => _toInt(a['position']) - _toInt(b['position']))) {
          albumsByList
              .putIfAbsent('${row['list_id']}', () => [])
              .add('${row['album_id']}');
        }

        for (final list in _rows(backup, 'custom_lists')) {
          if (list['id'] == null) continue;
          final listId = list['id'].toString();
          final now = DateTime.now().toIso8601String();
          put('custom_lists', {
            'id': listId,
            'name': list['name'] ?? 'Unknown list',
            'description': list['description'] ?? '',
            'createdAt': list['createdAt'] ?? now,
            'updatedAt': list['updatedAt'] ?? now,
          });

          final albumIds = list['albumIds'] is List
              ? _ids(list['albumIds'], 'album_id')
              : albumsByList[listId] ?? const <String>[];
          if (albumIds.isEmpty) continue;
          batch
              .delete('album_lists', where: 'list_id = ?', whereArgs: [listId]);
          for (final (position, albumId) in albumIds.indexed) {
            put('album_lists', {
              'list_id': listId,
              'album_id': stored(albumId),
              'position': position,
            });
          }
        }

        // Backup order first, then whatever was already here and isn't in it.
        for (final (table, column) in const [
          ('album_order', 'album_id'),
          ('custom_list_order', 'list_id'),
        ]) {
          var imported = _ids(backup[table], column);
          if (imported.isEmpty) continue;
          if (column == 'album_id') imported = imported.map(stored).toList();
          final current = await txn.query(table, orderBy: 'position ASC');
          batch.delete(table);
          for (final (position, id)
              in {...imported, ..._ids(current, column)}.indexed) {
            put(table, {column: id, 'position': position});
          }
        }

        for (final MapEntry(key: table, value: columns)
            in _plainTables.entries) {
          for (final row in _rows(backup, table)) {
            if (row[columns.first] == null) continue;
            put(table, {
              for (final column in columns)
                column:
                    column == 'album_id' ? stored(row[column]) : row[column],
            });
          }
        }

        for (final row in settings) {
          put('settings', {
            'key': row['key'].toString(),
            'value': row['value'].toString(),
          });
        }

        await batch.commit(noResult: true);
      });

      // Apply the imported theme right away.
      for (final row in settings) {
        if (row['key'] == 'primaryColor') {
          await ThemeService.updatePrimaryColorFromImport('${row['value']}');
        } else if (row['key'] == 'themeMode') {
          await ThemeService.updateThemeModeFromImport('${row['value']}');
        }
      }

      Logging.severe('Backup imported');
      return true;
    } catch (e, stack) {
      Logging.severe('Error importing backup, nothing was changed', e, stack);
      return false;
    }
  }

  /// Tables copied column by column, both ways. The first column is the key.
  static const _plainTables = {
    'album_notes': ['album_id', 'note'],
    'platform_matches': [
      'album_id',
      'platform',
      'url',
      'verified',
      'timestamp',
    ],
    'master_release_map': ['master_id', 'release_id', 'timestamp'],
  };

  static List<Map<String, dynamic>> _rows(
          Map<String, dynamic> backup, String key) =>
      [
        if (backup[key] case final List rows)
          for (final row in rows)
            if (row is Map) Map<String, dynamic>.from(row),
      ];

  /// Reads ids stored either as plain values or as rows with [column].
  static List<String> _ids(dynamic values, String column) => [
        if (values is List)
          for (final value in values)
            if ((value is Map ? value[column] : value) case final id?)
              id.toString(),
      ];

  static int _toInt(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  static Map<String, Object?> _albumRow(Map<String, dynamic> album) {
    // Rows exported from the database are restored exactly as they were.
    if (album['id'] != null &&
        album['name'] != null &&
        album['artist'] != null &&
        album.containsKey('data')) {
      return {
        'id': album['id'].toString(),
        for (final column in const [
          'name',
          'artist',
          'artwork_url',
          'url',
          'platform',
          'release_date',
          'data',
          'dominant_color',
        ])
          column: album[column],
      };
    }

    final parsed = Album.fromJson(album);
    return {
      'id': parsed.id.toString(),
      'name': parsed.name,
      'artist': parsed.artist,
      'artwork_url': parsed.artworkUrl,
      'url': parsed.url,
      'platform': parsed.platform,
      'release_date': parsed.releaseDate.toIso8601String(),
      'data': jsonEncode(parsed.metadata),
      'dominant_color': album['dominant_color'],
    };
  }

  static Iterable<Map<String, Object?>> _trackRows(
      String albumId, Map<String, dynamic> album) sync* {
    for (final (index, track) in _rows(album, 'tracks').indexed) {
      final id = (track['trackId'] ?? track['id'] ?? '').toString();
      if (id.isEmpty) continue;
      yield {
        'id': id,
        'album_id': albumId,
        'name': track['trackName'] ??
            track['name'] ??
            track['title'] ??
            'Unknown Track',
        'position':
            _toInt(track['trackNumber'] ?? track['position'] ?? index + 1),
        'duration_ms': _toInt(track['trackTimeMillis'] ??
            track['duration_ms'] ??
            track['durationMs'] ??
            track['duration']),
        'data': jsonEncode(track),
      };
    }
  }

  /// Smart import that detects format based on JSON structure
  static Future<bool> smartImport(String jsonString) async {
    try {
      Logging.severe('Smart import: Detecting backup format...');

      final Map<String, dynamic> data = json.decode(jsonString);

      // ENHANCED FORMAT DETECTION
      // Check for various indicators of format types
      final bool hasSqliteTables = data.containsKey('albums') &&
          (data.containsKey('ratings') || data.containsKey('tracks'));
      final bool hasSharedPrefsFormat = data.containsKey('saved_albums') ||
          data.keys.any((key) => key.startsWith('saved_ratings_'));

      // Additional check for tracks embedded inside albums
      bool hasEmbeddedTracks = false;
      if (data.containsKey('albums') &&
          data['albums'] is List &&
          (data['albums'] as List).isNotEmpty) {
        final firstAlbum = (data['albums'] as List).first;
        if (firstAlbum is Map && firstAlbum.containsKey('tracks')) {
          hasEmbeddedTracks = true;
          Logging.severe('Detected embedded tracks in albums');
        }
      }

      if (hasSqliteTables || hasEmbeddedTracks) {
        Logging.severe('Detected SQLite format backup');
        return await importFromSqliteJson(jsonString);
      } else if (hasSharedPrefsFormat) {
        Logging.severe('Detected SharedPreferences format backup');
        return await importFromSharedPrefsJson(jsonString);
      } else {
        Logging.severe(
            'Unknown backup format, attempting to parse as SQLite format');
        // Try SQLite format as default for unknown formats since it's more flexible
        return await importFromSqliteJson(jsonString);
      }
    } catch (e, stack) {
      Logging.severe('Error in smart import', e, stack);
      return false;
    }
  }

  /// Export the whole collection as JSON. This is the app's only backup format.
  static Future<String> exportBackup() async {
    final db = await DatabaseHelper.instance.database;

    // One transaction, so the backup is a consistent snapshot.
    final backup = await db.transaction((txn) async {
      final tracksByAlbum = <String, List<Map<String, dynamic>>>{};
      for (final row in await txn.query('tracks', orderBy: 'position ASC')) {
        tracksByAlbum.putIfAbsent('${row['album_id']}', () => []).add({
          ..._decodeMap(row['data']),
          'trackId': row['id'],
          'trackName': row['name'],
          'trackNumber': row['position'],
          'trackTimeMillis': row['duration_ms'],
        });
      }

      final albumsByList = <String, List<String>>{};
      for (final row
          in await txn.query('album_lists', orderBy: 'position ASC')) {
        albumsByList
            .putIfAbsent('${row['list_id']}', () => [])
            .add('${row['album_id']}');
      }

      final lists = await txn.query('custom_lists');
      final listOrder =
          await txn.query('custom_list_order', orderBy: 'position ASC');
      final listIds = _ids(lists, 'id');

      return <String, dynamic>{
        '_backup_meta': {
          'version': 3,
          'format': 'sqlite',
          'timestamp': DateTime.now().toIso8601String(),
        },
        'albums': [
          for (final album in await txn.query('albums'))
            {...album, 'tracks': tracksByAlbum['${album['id']}'] ?? const []},
        ],
        'ratings': await txn.query('ratings'),
        'custom_lists': [
          for (final list in lists)
            {...list, 'albumIds': albumsByList['${list['id']}'] ?? const []},
        ],
        'album_order': _ids(
            await txn.query('album_order', orderBy: 'position ASC'),
            'album_id'),
        // Saved order first, then any list missing from it.
        'custom_list_order': {
          ..._ids(listOrder, 'list_id').where(listIds.contains),
          ...listIds,
        }.toList(),
        for (final MapEntry(key: table, value: columns) in _plainTables.entries)
          table: await txn.query(table, columns: columns),
        'settings': await txn.query('settings'),
      };
    });

    return const JsonEncoder.withIndent('  ').convert(backup);
  }

  static Map<String, dynamic> _decodeMap(Object? data) {
    if (data is! String || data.isEmpty) return const {};
    try {
      final decoded = json.decode(data);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } on FormatException {
      return const {};
    }
  }
}
