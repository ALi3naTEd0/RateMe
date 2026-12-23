import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'dart:ui' as ui;
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';

import '../../core/models/album_model.dart';
import '../../core/services/theme_service.dart';
import '../../core/utils/color_utility.dart';

class ShareWidget extends StatefulWidget {
  final Map<String, dynamic> album;

  /// Each with its rating inside its metadata.
  final List<Track>? tracks;
  final double? averageRating;
  final String? title;
  final List<Map<String, dynamic>>? albums;
  final Color? selectedDominantColor;
  final bool exportDarkTheme;

  const ShareWidget({
    super.key,
    required this.album,
    this.tracks,
    this.averageRating,
    this.title,
    this.albums,
    this.selectedDominantColor,
    this.exportDarkTheme = true,
  });

  @override
  State<ShareWidget> createState() => ShareWidgetState();
}

class ShareWidgetState extends State<ShareWidget> {
  static const double imageWidth = 420;

  final GlobalKey _boundaryKey = GlobalKey();

  Future<String?> saveAsImage() async {
    try {
      await Future.delayed(const Duration(milliseconds: 200));
      final boundary = _boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('Could not find boundary widget');
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw Exception('Could not generate image data');
      }
      final pngBytes = byteData.buffer.asUint8List();

      // Use artist_album.png naming:
      final artist = widget.album['artistName'] ??
          widget.album['artist'] ??
          'UnknownArtist';
      final albumName = widget.album['collectionName'] ??
          widget.album['name'] ??
          'UnknownAlbum';
      String sanitize(String s) =>
          s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '').replaceAll(' ', '_');
      final fileName = '${sanitize(artist)}_${sanitize(albumName)}.png';

      String? savedPath;
      if (Platform.isAndroid) {
        final tempDir = await getTemporaryDirectory();
        final tempPath = '${tempDir.path}/$fileName';
        final tempFile = File(tempPath);
        await tempFile.writeAsBytes(pngBytes);
        savedPath = tempPath;
      } else {
        final saveUri = await FilePicker.saveFile(
          dialogTitle: 'Save image as',
          fileName: fileName,
          bytes: pngBytes,
        );
        if (saveUri != null) {
          savedPath = saveUri.toFilePath();
        }
      }

      // On Android this is only a temporary copy; what happens next is up
      // to the person.
      if (mounted && savedPath != null && !Platform.isAndroid) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Image saved to: $savedPath')),
        );
      }
      return savedPath;
    } catch (e) {
      debugPrint('Error saving image: $e');
      return null;
    }
  }

  static String _duration(int millis) {
    final seconds = (millis ~/ 1000) % 60;
    return '${millis ~/ 60000}:${'$seconds'.padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    // The picture has its own light or dark look, whatever the app is using.
    final brightness =
        widget.exportDarkTheme ? Brightness.dark : Brightness.light;
    final color =
        widget.selectedDominantColor ?? Theme.of(context).colorScheme.primary;
    final surface =
        ThemeService.themeFor(brightness, color).colorScheme.surface;
    final accent = ColorUtility.readableOn(color, surface, 4.5);
    final theme = ThemeService.themeFor(brightness, accent);

    return Theme(
      data: theme,
      // The picture is the same on every screen; only its preview shrinks.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: RepaintBoundary(
          key: _boundaryKey,
          child: SizedBox(
            width: imageWidth,
            child: Material(
              color: surface,
              child:
                  widget.albums != null ? _list(theme) : _album(theme, color),
            ),
          ),
        ),
      ),
    );
  }

  static Widget _cover(String? url, double size) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.network(
          url ?? '',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Icon(Icons.album, size: size),
        ),
      );

  Widget _list(ThemeData theme) {
    final text = theme.textTheme;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.title case final title?)
            Text(title, style: text.headlineSmall),
          const SizedBox(height: 8),
          for (final album in widget.albums!)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  _cover(album['artworkUrl100'], 60),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(album['collectionName'] ?? 'Unknown Album',
                            style: text.titleMedium),
                        Text(album['artistName'] ?? 'Unknown Artist',
                            style: text.bodyMedium),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    (album['averageRating'] ?? 0.0).toStringAsFixed(2),
                    style: text.titleMedium
                        ?.copyWith(color: theme.colorScheme.primary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _album(ThemeData theme, Color color) {
    final text = theme.textTheme;
    final muted = theme.colorScheme.onSurfaceVariant;
    // The same panel as on the page of the album.
    final (:background, :ink) =
        ColorUtility.panel(color, dim: widget.exportDarkTheme);

    return Column(
      children: [
        Container(
          color: background,
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              _cover(widget.album['artworkUrl100'], 112),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.album['collectionName'] ?? 'Unknown Album',
                        style: text.titleLarge?.copyWith(color: ink)),
                    Text(widget.album['artistName'] ?? 'Unknown Artist',
                        style: text.bodyLarge?.copyWith(color: ink)),
                    const SizedBox(height: 8),
                    Text(widget.averageRating?.toStringAsFixed(2) ?? '–',
                        style: text.headlineMedium?.copyWith(color: ink)),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            children: [
              for (final track in widget.tracks ?? const <Track>[])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 30,
                        child: Text('${track.position}',
                            style: text.bodyMedium?.copyWith(color: muted)),
                      ),
                      Expanded(
                        child: Text(track.name,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyMedium),
                      ),
                      const SizedBox(width: 12),
                      Text(_duration(track.durationMs),
                          style: text.bodyMedium?.copyWith(color: muted)),
                      SizedBox(
                        width: 40,
                        child: Text(
                          _rating(track),
                          textAlign: TextAlign.right,
                          style: text.titleMedium
                              ?.copyWith(color: theme.colorScheme.primary),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static String _rating(Track track) {
    final rating = track.metadata['rating'];
    return rating is num && rating > 0
        ? rating.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')
        : '–';
  }
}
