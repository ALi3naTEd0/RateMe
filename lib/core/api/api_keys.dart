import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';

import '../../database/database_helper.dart';
import '../services/logging.dart';
import '../services/service_failure.dart';

/// The keys of the services that only answer to their own ones. They live in
/// the settings table and nowhere else.
class ApiKeys {
  ApiKeys._();

  static Future<String?> get spotifyClientId async =>
      (await _load('spotify'))?.$1;

  static Future<String?> get spotifyClientSecret async =>
      (await _load('spotify'))?.$2;

  static Future<String?> get discogsConsumerKey async =>
      (await _load('discogs'))?.$1;

  static Future<String?> get discogsConsumerSecret async =>
      (await _load('discogs'))?.$2;

  static Future<bool> get hasSpotifyKeys async =>
      await _load('spotify') != null;

  static Future<bool> get hasDiscogsKeys async =>
      await _load('discogs') != null;

  /// Throws when the keys cannot be stored.
  static Future<void> saveSpotifyKeys(String id, String secret) =>
      _replace('spotify', (id, secret));

  /// Throws when the keys cannot be stored.
  static Future<void> saveDiscogsKeys(String key, String secret) =>
      _replace('discogs', (key, secret));

  /// Throws when the keys cannot be deleted. [service] is `spotify` or
  /// `discogs`.
  static Future<void> forget(String service) => _replace(service, null);

  /// The settings that hold the key and the secret of each service. Only the
  /// first pair is written; the other one is from older versions.
  static const _names = {
    'spotify': [('spotify_client_id', 'spotify_client_secret')],
    'discogs': [
      ('discogs_consumer_key', 'discogs_consumer_secret'),
      ('discogsConsumerKey', 'discogsConsumerSecret'),
    ],
  };

  static Future<(String, String)?> _load(String service) async {
    try {
      final db = await DatabaseHelper.instance.database;
      for (final (key, secret) in _names[service]!) {
        final values = {
          for (final row in await db.query('settings',
              where: 'key IN (?, ?)', whereArgs: [key, secret]))
            row['key']: '${row['value'] ?? ''}',
        };
        final pair = (values[key] ?? '', values[secret] ?? '');
        if (pair.$1.isNotEmpty && pair.$2.isNotEmpty) return pair;
      }
      if (!await _hasOldTable(db)) return null;
      // Older versions had a table for them.
      final rows = await db
          .query('api_keys', where: 'platform = ?', whereArgs: [service]);
      final key = '${rows.firstOrNull?['key'] ?? ''}';
      final secret = '${rows.firstOrNull?['secret'] ?? ''}';
      return key.isEmpty || secret.isEmpty ? null : (key, secret);
    } catch (e, stack) {
      Logging.severe('Error reading the $service keys', e, stack);
      return null;
    }
  }

  static Future<void> _replace(String service, (String, String)? keys) async {
    final db = await DatabaseHelper.instance.database;
    final hasOldTable = await _hasOldTable(db);
    await db.transaction((txn) async {
      final old = [
        for (final (key, secret) in _names[service]!) ...[key, secret],
        // The permission obtained with the previous keys.
        if (service == 'spotify') ...[
          'spotify_access_token',
          'spotify_token_expiry',
        ],
      ];
      for (final name in old) {
        await txn.delete('settings', where: 'key = ?', whereArgs: [name]);
      }
      if (hasOldTable) {
        await txn
            .delete('api_keys', where: 'platform = ?', whereArgs: [service]);
      }
      if (keys == null) return;
      final (key, secret) = _names[service]!.first;
      await txn.insert('settings', {'key': key, 'value': keys.$1});
      await txn.insert('settings', {'key': secret, 'value': keys.$2});
    });
  }

  static Future<bool> _hasOldTable(Database db) async =>
      (await db.query('sqlite_master',
              where: "type = 'table' AND name = 'api_keys'"))
          .isNotEmpty;

  /// Searches with these keys, since Spotify can accept keys that are not
  /// allowed to search. Throws a [ServiceFailure] when they do not work.
  static Future<void> checkSpotifyKeys(String id, String secret) async {
    final login = await http.post(
      Uri.parse('https://accounts.spotify.com/api/token'),
      body: {
        'grant_type': 'client_credentials',
        'client_id': id,
        'client_secret': secret,
      },
    ).timeout(_checkTime);
    // Wrong keys are answered with a 400 here.
    if (login.statusCode == 400) {
      throw const ServiceFailure('Spotify', FailureKind.rejected);
    }
    ServiceFailure.check('Spotify', login);
    final token = jsonDecode(login.body)['access_token'];
    final search = await http.get(
      Uri.parse('https://api.spotify.com/v1/search?q=love&type=album&limit=1'),
      headers: {'Authorization': 'Bearer $token'},
    ).timeout(_checkTime);
    ServiceFailure.check('Spotify', search);
  }

  /// Searches with these keys. Throws a [ServiceFailure] when they do not work.
  static Future<void> checkDiscogsKeys(String key, String secret) async {
    final search = await http.get(
      Uri.https('api.discogs.com', '/database/search',
          {'q': 'love', 'per_page': '1', 'key': key, 'secret': secret}),
      headers: {'User-Agent': 'RateMe/1.0'},
    ).timeout(_checkTime);
    ServiceFailure.check('Discogs', search);
  }

  static const _checkTime = Duration(seconds: 15);
}
