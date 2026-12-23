import 'package:flutter/material.dart';

/// A square album cover with the app's rounding and a quiet placeholder.
class AlbumCover extends StatelessWidget {
  final String url;

  /// Side in logical pixels. When null the cover fills the available width.
  final double? size;

  final bool rounded;

  const AlbumCover({
    super.key,
    required this.url,
    this.size,
    this.rounded = true,
  });

  /// The services return small thumbnails; ask for one that looks sharp.
  static String sharpUrl(String url, double pixels) {
    final side = pixels <= 250 ? 250 : 600;
    return url.replaceAll('100x100', '${side}x$side');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return LayoutBuilder(builder: (context, constraints) {
      final side = size ?? constraints.maxWidth;
      final pixels = side * MediaQuery.devicePixelRatioOf(context);
      final placeholder = ColoredBox(
        color: scheme.surfaceContainerHighest,
        child: Center(
          child: Icon(Icons.album_outlined,
              size: side * 0.4, color: scheme.onSurfaceVariant),
        ),
      );

      return ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(rounded ? 6 : 0),
          child: SizedBox.square(
            dimension: side,
            child: url.isEmpty
                ? placeholder
                : Image.network(
                    sharpUrl(url, pixels),
                    fit: BoxFit.cover,
                    cacheWidth: pixels.round(),
                    gaplessPlayback: true,
                    errorBuilder: (_, __, ___) => placeholder,
                    frameBuilder: (_, child, frame, sync) => sync
                        ? child
                        : Stack(fit: StackFit.expand, children: [
                            ColoredBox(color: scheme.surfaceContainerHighest),
                            AnimatedOpacity(
                              opacity: frame == null ? 0 : 1,
                              duration: const Duration(milliseconds: 200),
                              child: child,
                            ),
                          ]),
                  ),
          ),
        ),
      );
    });
  }
}
