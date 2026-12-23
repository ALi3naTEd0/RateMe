import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api_keys.dart';
import '../../core/services/logging.dart';
import '../../core/services/service_failure.dart';
import '../../database/api_key_manager.dart';

/// The services that only work with keys of the user.
enum MusicService {
  spotify(
    name: 'Spotify',
    keyLabel: 'Client ID',
    secretLabel: 'Client secret',
    portal: 'https://developer.spotify.com/dashboard/',
    requirement: 'Spotify only gives them to Premium accounts. ',
    redirect: 'https://ali3nated0.github.io/RateMe/callback/',
  ),
  discogs(
    name: 'Discogs',
    keyLabel: 'Consumer key',
    secretLabel: 'Consumer secret',
    portal: 'https://www.discogs.com/settings/developers',
  );

  const MusicService({
    required this.name,
    required this.keyLabel,
    required this.secretLabel,
    required this.portal,
    this.redirect,
    this.requirement = '',
  });

  final String name;
  final String keyLabel;
  final String secretLabel;
  final String portal;

  /// What else the service asks for, as a sentence.
  final String requirement;

  /// An address the service asks for when creating the keys.
  final String? redirect;

  Future<(String, String)> load() async => switch (this) {
        spotify => (
            await ApiKeys.spotifyClientId ?? '',
            await ApiKeys.spotifyClientSecret ?? '',
          ),
        discogs => (
            await ApiKeys.discogsConsumerKey ?? '',
            await ApiKeys.discogsConsumerSecret ?? '',
          ),
      };

  /// Returns what is wrong with the keys, or null once they are saved.
  Future<String?> save(String key, String secret) async {
    try {
      await (this == spotify
          ? ApiKeys.checkSpotifyKeys(key, secret)
          : ApiKeys.checkDiscogsKeys(key, secret));
    } catch (e) {
      final failure = ServiceFailure.from(name, e);
      Logging.severe('The $name keys do not work: $failure');
      return failure.message;
    }
    await (this == spotify
        ? ApiKeys.saveSpotifyKeys(key, secret)
        : ApiKeys.saveDiscogsKeys(key, secret));
    return null;
  }

  Future<void> forget() => ApiKeyManager.instance
      .deleteApiKey(this == spotify ? 'spotify' : 'discogs');
}

Future<void> showServiceKeysDialog(
    BuildContext context, MusicService service) async {
  final (key, secret) = await service.load();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) =>
        _ServiceKeysDialog(service: service, apiKey: key, secret: secret),
  );
}

class _ServiceKeysDialog extends StatefulWidget {
  final MusicService service;
  final String apiKey;
  final String secret;

  const _ServiceKeysDialog({
    required this.service,
    required this.apiKey,
    required this.secret,
  });

  @override
  State<_ServiceKeysDialog> createState() => _ServiceKeysDialogState();
}

class _ServiceKeysDialogState extends State<_ServiceKeysDialog> {
  late final _key = TextEditingController(text: widget.apiKey);
  late final _secret = TextEditingController(text: widget.secret);
  bool _saving = false;
  bool _copied = false;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _finish(Future<String?> Function() action) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      error = await action();
    } catch (e) {
      Logging.severe('Error changing the ${widget.service.name} keys');
      error = 'The keys could not be saved.';
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  void _save() => _finish(() async {
        final key = _key.text.trim();
        final secret = _secret.text.trim();
        if (key.isEmpty || secret.isEmpty) return 'Both fields are needed.';
        return widget.service.save(key, secret);
      });

  @override
  Widget build(BuildContext context) {
    final service = widget.service;
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(service.name),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${service.name} only answers apps with keys. They are '
                      'free: create an app on its website, then paste its keys '
                      'here. ${service.requirement}'
                  .trim()),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => launchUrl(Uri.parse(service.portal),
                    mode: LaunchMode.externalApplication),
                child: Text('Open ${service.name} website'),
              ),
              if (service.redirect case final redirect?) ...[
                const SizedBox(height: 16),
                const Text('When it asks for a redirect URI, use this one:'),
                Row(children: [
                  Expanded(
                    child: SelectableText(redirect,
                        style: theme.textTheme.titleSmall),
                  ),
                  IconButton(
                    tooltip: 'Copy',
                    icon: Icon(_copied ? Icons.check : Icons.copy, size: 20),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: redirect));
                      setState(() => _copied = true);
                    },
                  ),
                ]),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _key,
                autocorrect: false,
                decoration: InputDecoration(labelText: service.keyLabel),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _secret,
                obscureText: true,
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(labelText: service.secretLabel),
              ),
              if (_error case final error?) ...[
                const SizedBox(height: 12),
                Text(error, style: TextStyle(color: theme.colorScheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (widget.apiKey.isNotEmpty)
          TextButton(
            onPressed: _saving
                ? null
                : () => _finish(() async {
                      await service.forget();
                      return null;
                    }),
            child: const Text('Disconnect'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Checking…' : 'Save'),
        ),
      ],
    );
  }
}
