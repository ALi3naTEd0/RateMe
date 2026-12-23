import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/album_model.dart';
import '../../../core/utils/color_utility.dart';
import '../../../ui/widgets/album_cover.dart';
import '../../../ui/widgets/page_layout.dart';

/// How an album looks, whether it is already in the collection or not.
///
/// The cover, title and average sit on the colour of the album; the tracks
/// and their ratings on the plain page.
class AlbumView extends StatelessWidget {
  /// The colour of the album. It is adjusted here so text stays readable.
  final Color color;
  final String artworkUrl;
  final String title;
  final String artist;

  /// Short facts such as year, tracks and length.
  final List<String> facts;
  final double average;
  final List<Track> tracks;
  final double Function(Track track) ratingOf;
  final void Function(Track track, double rating) onRate;
  final bool loading;

  /// Shown instead of the tracks when there are none.
  final Widget emptyState;
  final bool hasNote;
  final VoidCallback onAddToList;
  final VoidCallback onNote;
  final VoidCallback onShare;

  /// Entries of the "More" menu.
  final List<Widget> menu;

  /// Where to listen to the album.
  final Widget? links;

  /// What follows the tracks.
  final Widget? footer;

  const AlbumView({
    super.key,
    required this.color,
    required this.artworkUrl,
    required this.title,
    required this.artist,
    required this.facts,
    required this.average,
    required this.tracks,
    required this.ratingOf,
    required this.onRate,
    required this.loading,
    required this.emptyState,
    required this.hasNote,
    required this.onAddToList,
    required this.onNote,
    required this.onShare,
    required this.menu,
    required this.links,
    required this.footer,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) =>
            _build(context, constraints.maxWidth),
      );

  Widget _build(BuildContext context, double width) {
    final layout = switch (width) {
      >= 740 => _Layout.columns,
      >= 520 => _Layout.beside,
      _ => _Layout.stacked,
    };
    final panel = ColorUtility.panel(color,
        dim: Theme.of(context).brightness == Brightness.dark);
    final below = [
      if (footer case final footer?) footer,
      if (links case final links? when layout != _Layout.columns) links,
    ];
    final accent = ColorUtility.readableOn(
        color, Theme.of(context).colorScheme.surface, 3);

    final rows = SliverLayoutBuilder(
      builder: (context, constraints) => SliverList.builder(
        itemCount: tracks.length,
        itemBuilder: (context, index) => _TrackRow(
          track: tracks[index],
          number:
              tracks[index].position > 0 ? tracks[index].position : index + 1,
          rating: ratingOf(tracks[index]),
          accent: accent,
          // Below this the names need the whole line.
          wide: constraints.crossAxisExtent >= 600,
          onRate: (rating) => onRate(tracks[index], rating),
        ),
      ),
    );
    final body = [
      if (tracks.isNotEmpty)
        rows
      else
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: loading
                ? Center(child: CircularProgressIndicator(color: accent))
                : emptyState,
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.only(top: 28, bottom: 40),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 28,
            children: below,
          ),
        ),
      ),
    ];

    if (layout == _Layout.columns) {
      return Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: (width / 3).clamp(310, 420),
              child: _panel(
                context,
                panel,
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 24, 28, 36),
                  child: _header(context, panel, layout),
                ),
              ),
            ),
            Expanded(
              child: CustomScrollView(slivers: [
                const SliverPadding(padding: EdgeInsets.only(top: 16)),
                for (final sliver in body)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    sliver: sliver,
                  ),
              ]),
            ),
          ],
        ),
      );
    }
    final gutter = pageGutter(context);
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: _panel(
            context,
            panel,
            SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 20),
                child: _header(context, panel, layout),
              ),
            ),
          ),
        ),
        for (final sliver in body)
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            sliver: sliver,
          ),
      ]),
    );
  }

  Widget _panel(BuildContext context, _Panel panel, Widget child) =>
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: panel.ink == Colors.white
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: panel.background),
          duration: const Duration(milliseconds: 250),
          builder: (_, value, child) => Material(color: value, child: child),
          child: child,
        ),
      );

  Widget _header(BuildContext context, _Panel panel, _Layout layout) {
    final roomy = layout != _Layout.stacked;
    final text = Theme.of(context).textTheme;
    final (:background, :ink) = panel;
    final soft = ink.withValues(alpha: 0.86);
    final fill = ink == Colors.white
        ? Colors.black.withValues(alpha: 0.24)
        : ink.withValues(alpha: 0.12);

    final rating = Semantics(
      label: 'Your rating',
      value: average > 0 ? average.toStringAsFixed(2) : 'Not rated yet',
      excludeSemantics: true,
      child: roomy
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: FittedBox(
                    child: Text(average > 0 ? average.toStringAsFixed(2) : '–',
                        style: text.displayLarge?.copyWith(color: ink)),
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('Your rating',
                      style: text.bodyMedium?.copyWith(color: soft)),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Your rating',
                    style: text.bodyMedium?.copyWith(color: soft)),
                FittedBox(
                  child: Text(average > 0 ? average.toStringAsFixed(2) : '–',
                      style: text.displayMedium?.copyWith(color: ink)),
                ),
              ],
            ),
    );

    final details = [
      Semantics(
        header: true,
        child: Text(title,
            style: (roomy ? text.headlineLarge : text.headlineMedium)
                ?.copyWith(color: ink)),
      ),
      const SizedBox(height: 4),
      Text(artist, style: text.bodyLarge?.copyWith(color: ink)),
      const SizedBox(height: 4),
      Text(facts.join(' · '), style: text.bodyMedium?.copyWith(color: soft)),
    ];

    final actions = Row(
      children: [
        Expanded(
          child: FilledButton(
            onPressed: onAddToList,
            style: _button(ink, background),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Add to list', maxLines: 1),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: onNote,
          style: _button(fill, ink),
          child: Text(hasNote ? 'Edit note' : 'Note', maxLines: 1),
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: onShare,
          tooltip: 'Share as image',
          icon: const Icon(Icons.ios_share, size: 20),
          style: IconButton.styleFrom(
            backgroundColor: fill,
            foregroundColor: ink,
            fixedSize: const Size.square(44),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Transform.translate(
          // Lines the icons up with the content below.
          offset: const Offset(-10, 0),
          child: SizedBox(
            width: double.infinity,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  tooltip: 'Back',
                  color: ink,
                  icon: const Icon(Icons.arrow_back),
                ),
                Transform.translate(
                  offset: const Offset(20, 0),
                  child: MenuAnchor(
                    menuChildren: menu,
                    builder: (context, controller, _) => IconButton(
                      onPressed: () => controller.isOpen
                          ? controller.close()
                          : controller.open(),
                      tooltip: 'More',
                      color: ink,
                      icon: const Icon(Icons.more_horiz),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (layout == _Layout.columns) ...[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: AlbumCover(url: artworkUrl),
          ),
          const SizedBox(height: 24),
          ...details,
          const SizedBox(height: 24),
          rating,
        ] else if (layout == _Layout.beside)
          Row(
            children: [
              AlbumCover(url: artworkUrl, size: 224),
              const SizedBox(width: 28),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [...details, const SizedBox(height: 16), rating],
                ),
              ),
            ],
          )
        else ...[
          LayoutBuilder(
            builder: (context, constraints) => Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AlbumCover(
                  url: artworkUrl,
                  size: (constraints.maxWidth * 0.64).clamp(120, 224),
                ),
                const SizedBox(width: 16),
                Expanded(child: rating),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ...details,
        ],
        SizedBox(height: roomy ? 24 : 18),
        actions,
        if (links case final links? when layout == _Layout.columns) ...[
          const SizedBox(height: 28),
          _onPanel(context, ink, soft, links),
        ],
      ],
    );
  }

  /// Gives [child] the colours that are readable on the panel.
  Widget _onPanel(BuildContext context, Color ink, Color soft, Widget child) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme:
            theme.colorScheme.copyWith(onSurface: ink, onSurfaceVariant: soft),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: ink,
            side: BorderSide(color: ink.withValues(alpha: 0.3)),
          ).merge(theme.outlinedButtonTheme.style),
        ),
      ),
      child: child,
    );
  }

  static ButtonStyle _button(Color background, Color foreground) =>
      FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        padding: const EdgeInsets.symmetric(horizontal: 14),
      );
}

typedef _Panel = ({Color background, Color ink});

/// How the album and its tracks share the page.
enum _Layout {
  /// The album at the left, its tracks at the right.
  columns,

  /// Everything in one column, with the text beside the cover.
  beside,

  /// Everything in one column.
  stacked,
}

class _TrackRow extends StatelessWidget {
  final Track track;
  final int number;
  final double rating;
  final Color accent;
  final bool wide;
  final ValueChanged<double> onRate;

  const _TrackRow({
    required this.track,
    required this.number,
    required this.rating,
    required this.accent,
    required this.wide,
    required this.onRate,
  });

  static String duration(int milliseconds) {
    final seconds = milliseconds ~/ 1000;
    return '${seconds ~/ 60}:${'${seconds % 60}'.padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final muted =
        text.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    // Ratings are whole numbers, but older ones may be stored as 6.999… and
    // imported ones may have a decimal.
    final score = rating <= 0
        ? '–'
        : rating.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

    final slider = SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 6,
        activeTrackColor: accent,
        inactiveTrackColor: theme.colorScheme.surfaceContainerHighest,
        activeTickMarkColor: Colors.transparent,
        inactiveTickMarkColor: Colors.transparent,
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: 0.14),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
        thumbShape: _RingThumb(theme.colorScheme.surface),
        padding: const EdgeInsets.symmetric(horizontal: 11),
      ),
      child: Slider(
        max: 10,
        divisions: 10,
        value: rating.clamp(0, 10),
        semanticFormatterCallback: (value) => value == 0
            ? '${track.name}, not rated'
            : '${track.name}, ${value.round()} out of 10',
        onChanged: (value) => onRate(value.roundToDouble()),
      ),
    );
    final name = Text(
      track.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: text.titleMedium?.copyWith(fontWeight: FontWeight.w500),
    );
    final position = SizedBox(
      width: wide ? 36 : 28,
      child: Text('$number', maxLines: 1, style: muted),
    );
    final time = Text(
      track.durationMs > 0 ? duration(track.durationMs) : '',
      style: muted,
    );
    final value = SizedBox(
      width: 40,
      child: ExcludeSemantics(
        child: Text(score,
            textAlign: TextAlign.end,
            maxLines: 1,
            softWrap: false,
            style: wide
                ? text.headlineSmall
                : text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
      ),
    );

    return Container(
      constraints: BoxConstraints(minHeight: wide ? 72 : 0),
      padding: EdgeInsets.only(top: wide ? 0 : 14, bottom: wide ? 0 : 4),
      decoration: BoxDecoration(
        border: Border(bottom: Divider.createBorderSide(context)),
      ),
      child: wide
          ? Row(children: [
              position,
              Expanded(child: name),
              const SizedBox(width: 16),
              time,
              const SizedBox(width: 16),
              SizedBox(width: 200, child: slider),
              const SizedBox(width: 8),
              value,
            ])
          : Column(children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  position,
                  Expanded(child: name),
                  const SizedBox(width: 12),
                  time,
                  value,
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 17),
                child: SizedBox(height: 44, child: slider),
              ),
            ]),
    );
  }
}

/// A round handle with a ring in the colour of the page around it.
class _RingThumb extends SliderComponentShape {
  final Color ring;

  const _RingThumb(this.ring);

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.square(22);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    context.canvas
      ..drawCircle(center, 11, Paint()..color = ring)
      ..drawCircle(center, 8, Paint()..color = sliderTheme.thumbColor!);
  }
}
