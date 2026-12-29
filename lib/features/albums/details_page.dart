import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/album_model.dart';
import '../../core/services/logging.dart';
import '../../core/services/search_service.dart';
import '../../core/services/user_data.dart';
import '../../database/database_helper.dart';
import '../../ui/widgets/page_layout.dart';
import 'album_page_state.dart';

/// An album found in one of the services. It joins the collection by itself
/// as soon as the person rates it, writes a note or adds it to a list.
class DetailsPage extends StatefulWidget {
  final Map<String, dynamic> album;

  const DetailsPage({super.key, required this.album});

  @override
  State<DetailsPage> createState() => _DetailsPageState();
}

class _DetailsPageState extends AlbumPageState<DetailsPage> {
  late final Map<String, dynamic> _data = {...widget.album};
  bool _saved = false;

  late final Object _serviceId = _data['collectionId'] ??
      _data['id'] ??
      DateTime.now().millisecondsSinceEpoch;

  @override
  late final String albumId;

  @override
  Future<void> findAlbum() async => albumId = await DatabaseHelper.instance
      .findAlbumId({..._data, 'collectionId': _serviceId});

  @override
  Future<void> loadAlbum({bool fresh = false}) async {
    // What the search already knows is enough to show the page.
    setState(() => album ??= _toAlbum(const []));

    if (!_saved && ratings.isEmpty) {
      _saved = await UserData.albumExists(albumId);
      final saved = {
        for (final row in await UserData.getSavedAlbumRatings(albumId))
          '${row['trackId']}': (row['rating'] as num).toDouble(),
      };
      // Whatever was rated while this loaded is newer.
      setState(() => ratings = {...saved, ...ratings});
    }

    var found = tracksFromAlbumData(_data);
    if (_data['manualEntry'] != true &&
        (found.isEmpty || fresh || _lacksDiscs(found))) {
      try {
        final answer = await SearchService.fetchAlbumTracks({..._data});
        final fetched =
            answer == null ? <Track>[] : tracksFromAlbumData(answer);
        if (fetched.isNotEmpty) {
          _data['tracks'] = answer!['tracks'];
          found = fetched;
        }
      } catch (e, stack) {
        Logging.severe('Error fetching the tracks', e, stack);
      }
    }
    // Typed or pasted tracks are not in the data of the service.
    if (found.isEmpty) return;
    sortTracks(found);
    setState(() {
      tracks = found;
      album = album!.copyWith(tracks: found);
    });
  }

  bool _lacksDiscs(List<Track> tracks) =>
      _data['platform'] == 'spotify' && !knowsDiscs(tracks);

  Album _toAlbum(List<Track> tracks) {
    String first(String a, String b, [String c = '']) =>
        '${_data[a] ?? _data[b] ?? _data[c] ?? ''}';
    final url = first('url', 'collectionViewUrl');
    final date = first('releaseDate', 'release_date', 'releaseYear');
    return Album(
      id: _serviceId,
      name: first('collectionName', 'name'),
      artist: first('artistName', 'artist'),
      artworkUrl: first('artworkUrl100', 'artworkUrl', 'artwork_url'),
      url: url,
      platform: url.contains('bandcamp.com')
          ? 'bandcamp'
          : '${_data['platform'] ?? 'itunes'}',
      // Year 1 means "unknown" everywhere in the app.
      releaseDate: DateTime.tryParse(date) ??
          // Some services only know the year, or the year and the month.
          DateTime.tryParse('$date-01') ??
          DateTime(int.tryParse(date) ?? 1),
      metadata: _data,
      tracks: tracks,
    );
  }

  @override
  Future<bool> ensureSaved() async {
    if (_saved) return true;
    if (!await UserData.addToSavedAlbums(album!.toJson(), storedId: albumId)) {
      return false;
    }
    _saved = true;
    await saveChosenColor();
    return true;
  }

  @override
  List<Widget> get extraMenuItems => [
        if (_isRateYourMusic)
          albumMenuItem(Icons.playlist_add, 'Import tracks', _importTracks),
      ];

  @override
  Widget? get noTracksAction => _isRateYourMusic
      ? OutlinedButton(
          onPressed: _importTracks,
          child: const Text('Import tracks'),
        )
      : null;

  bool get _isRateYourMusic =>
      album?.platform.toLowerCase() == 'rateyourmusic' ||
      _data['manualEntry'] == true;

  Future<void> _importTracks() async {
    final albumNameController = TextEditingController(text: album?.name ?? '');
    final tracksController = TextEditingController();
    final artworkController = TextEditingController();
    final releaseDate = album?.releaseDate;
    final existingReleaseDate = releaseDate == null || releaseDate.year <= 1
        ? ''
        : releaseDate.month == 1 && releaseDate.day == 1
            ? releaseDate.year.toString()
            : DateFormat('yyyy-MM-dd').format(releaseDate);
    final yearController = TextEditingController(text: existingReleaseDate);
    final importData = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import from RateYourMusic'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: albumNameController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Album name',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: tracksController,
                minLines: 5,
                maxLines: 10,
                decoration: const InputDecoration(
                  hintText:
                      'Paste tracks or RYM text; numbers, durations, and year are detected',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: artworkController,
                decoration: const InputDecoration(
                  labelText: 'Artwork URL (optional)',
                  hintText: 'https://...',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: yearController,
                keyboardType: TextInputType.datetime,
                decoration: const InputDecoration(
                  labelText: 'Release year or date (optional)',
                  hintText: 'YYYY or YYYY-MM-DD',
                ),
              ),
            ],
          )),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, {
              'name': albumNameController.text,
              'tracks': tracksController.text,
              'artworkUrl': artworkController.text,
              'releaseDate': yearController.text,
            }),
            icon: const Icon(Icons.download),
            label: const Text('Import'),
          ),
        ],
      ),
    );
    if (importData == null) return;

    final enteredAlbumName = (importData['name'] ?? '').trim();
    final currentAlbumName = album?.name.trim() ?? '';
    final hasAlbumName =
        enteredAlbumName.isNotEmpty && enteredAlbumName != currentAlbumName;
    final pastedTracksText = importData['tracks'] ?? '';
    final importedTracks = <Track>[];
    var disc = 1;
    final numberedTrack = RegExp(r'^\s*(\d{1,3})[.)]?\s+(.+?)\s*$');
    final durationPattern = RegExp(r'\s+(\d{1,2}):(\d{2})\s*$');
    // A single number can be part of a title, like "15 Step".
    final hasNumberedTracks = RegExp(r'^\s*\d{1,3}[.)]?\s+\S', multiLine: true)
                .allMatches(pastedTracksText)
                .length >
            1 ||
        RegExp(r'^\s*(0*1|\d{1,3}[.)])\s+\S', multiLine: true)
            .hasMatch(pastedTracksText);

    for (final rawLine in pastedTracksText.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final numberedMatch =
          hasNumberedTracks ? numberedTrack.firstMatch(line) : null;
      if (hasNumberedTracks && numberedMatch == null) continue;
      if (numberedMatch == null && RegExp(r'^\d{1,2}:\d{2}$').hasMatch(line)) {
        continue;
      }
      final position = numberedMatch == null
          ? importedTracks.length + 1
          : int.parse(numberedMatch.group(1)!);
      var title = numberedMatch?.group(2) ?? line;

      final durationMatch = durationPattern.firstMatch(title);
      var durationMs = 0;
      if (durationMatch != null) {
        durationMs = (int.parse(durationMatch.group(1)!) * 60 +
                int.parse(durationMatch.group(2)!)) *
            1000;
        title = title.substring(0, durationMatch.start).trim();
      }

      if (title.isEmpty) continue;
      // The numbers start again on every disc.
      if (importedTracks.isNotEmpty &&
          position <= importedTracks.last.position) {
        disc++;
      }
      importedTracks.add(Track(
        id: disc == 1 ? '$position' : '$disc-$position',
        name: title,
        position: position,
        durationMs: durationMs,
        metadata: {'discNumber': disc},
      ));
    }

    final artworkUrl = (importData['artworkUrl'] ?? '').trim();
    final artworkUri = Uri.tryParse(artworkUrl);
    final validArtworkUrl = artworkUri != null &&
        artworkUri.hasAuthority &&
        (artworkUri.scheme == 'http' || artworkUri.scheme == 'https');
    final enteredReleaseDate = (importData['releaseDate'] ?? '').trim();
    final pageReleaseDate = RegExp(
      r'\b(?:release\s*date|release\s*year|released(?:\s+in)?)\s*[:\-]?\s*((?:19|20)\d{2}(?:-\d{2}-\d{2})?)\b',
      caseSensitive: false,
    ).firstMatch(pastedTracksText)?.group(1);
    final releaseDateText = enteredReleaseDate.isNotEmpty
        ? enteredReleaseDate
        : pageReleaseDate ?? '';
    final dateMatch =
        RegExp(r'^(\d{4})(?:-(\d{2})-(\d{2}))?$').firstMatch(releaseDateText);
    final releaseYear = int.tryParse(dateMatch?.group(1) ?? '');
    final releaseMonth = int.tryParse(dateMatch?.group(2) ?? '') ?? 1;
    final releaseDay = int.tryParse(dateMatch?.group(3) ?? '') ?? 1;
    DateTime? parsedReleaseDate;
    if (releaseYear != null && releaseYear >= 1000 && releaseYear <= 9999) {
      final candidate = DateTime(releaseYear, releaseMonth, releaseDay);
      if (candidate.year == releaseYear &&
          candidate.month == releaseMonth &&
          candidate.day == releaseDay) {
        parsedReleaseDate = candidate;
      }
    }
    final validReleaseDate = parsedReleaseDate != null;
    final hasTracks = importedTracks.isNotEmpty;

    if (!hasAlbumName && !hasTracks && !validArtworkUrl && !validReleaseDate) {
      if (mounted) {
        showMessage(
            context,
            releaseDateText.isNotEmpty
                ? 'The release year or date is invalid'
                : 'Change a field or paste tracks to import');
      }
      return;
    }

    setState(() {
      if (hasTracks) tracks = importedTracks;
      album = album?.copyWith(
        name: hasAlbumName ? enteredAlbumName : null,
        artworkUrl: validArtworkUrl ? artworkUrl : null,
        releaseDate: parsedReleaseDate,
        tracks: hasTracks ? importedTracks : null,
      );
    });
    // Keeps an album that is already in the collection up to date.
    if (_saved) {
      await UserData.addToSavedAlbums(album!.toJson(), storedId: albumId);
    }

    if (artworkUrl.isNotEmpty && !validArtworkUrl && mounted) {
      showMessage(context, 'The artwork URL is not valid.');
    }
    if (releaseDateText.isNotEmpty && !validReleaseDate && mounted) {
      showMessage(context, 'The release year or date is not valid.');
    }

    refreshColors();
  }
}
