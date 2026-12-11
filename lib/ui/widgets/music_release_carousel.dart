import 'dart:ui' show PointerDeviceKind;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:zuno/models/album.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/image_widget.dart';

class MusicReleaseCarousel extends StatefulWidget {
  const MusicReleaseCarousel({
    super.key,
    this.songs = const [],
    this.onPlaySong,
    this.albums = const [],
    this.onOpen,
    this.topInset = 0,
  });

  final List<MediaItem> songs;
  final ValueChanged<MediaItem>? onPlaySong;
  final List<Album> albums;
  final ValueChanged<Album>? onOpen;
  final double topInset;

  @override
  State<MusicReleaseCarousel> createState() => _MusicReleaseCarouselState();
}

class _MusicReleaseCarouselState extends State<MusicReleaseCarousel> {
  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  int get _itemCount =>
      widget.songs.isNotEmpty ? widget.songs.length : widget.albums.length;

  void _goTo(int index) {
    if (!_pages.hasClients || index < 0 || index >= _itemCount) return;
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_itemCount == 0) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final textScale = MediaQuery.textScalerOf(context).scale(16);
        final height = (width * 1.12).clamp(350.0, 490.0) +
            widget.topInset +
            (textScale - 16).clamp(0, 80) * 4;
        final behavior = ScrollConfiguration.of(context);
        final arrowTop =
            widget.topInset + (height - widget.topInset) * 0.42;

        return SizedBox(
          height: height,
          child: Stack(
            children: [
              PageView.builder(
                controller: _pages,
                scrollBehavior: behavior.copyWith(dragDevices: {
                  ...behavior.dragDevices,
                  PointerDeviceKind.mouse,
                }),
                onPageChanged: (index) => setState(() => _index = index),
                itemCount: _itemCount,
                itemBuilder: (context, index) => widget.songs.isNotEmpty
                    ? _TrendingSongSlide(
                        song: widget.songs[index],
                        rank: index + 1,
                        topInset: widget.topInset,
                        onPlay: () => widget.onPlaySong?.call(widget.songs[index]),
                      )
                    : _ReleaseSlide(
                        album: widget.albums[index],
                        topInset: widget.topInset,
                        onOpen: () => widget.onOpen?.call(widget.albums[index]),
                      ),
              ),
              if (width >= 600 && _index > 0)
                PositionedDirectional(
                  start: 20,
                  top: arrowTop,
                  child: _arrow(
                    'Previous',
                    Icons.arrow_back_ios_new_rounded,
                    () => _goTo(_index - 1),
                  ),
                ),
              if (width >= 600 && _index < _itemCount - 1)
                PositionedDirectional(
                  end: 20,
                  top: arrowTop,
                  child: _arrow(
                    'Next',
                    Icons.arrow_forward_ios_rounded,
                    () => _goTo(_index + 1),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _arrow(String label, IconData icon, VoidCallback onPressed) {
    return IconButton.filled(
      tooltip: label,
      icon: Icon(icon, size: 18),
      style: IconButton.styleFrom(
        backgroundColor: Colors.black54,
        foregroundColor: Colors.white,
      ),
      onPressed: onPressed,
    );
  }
}

Widget _slideGradientOverlay(Color surface) => DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            surface.withValues(alpha: 0.65),
            Colors.transparent,
            surface.withValues(alpha: 0.82),
            surface,
          ],
          stops: const [0.0, 0.25, 0.74, 1.0],
        ),
      ),
    );

class _TrendingSongSlide extends StatelessWidget {
  const _TrendingSongSlide({
    required this.song,
    required this.rank,
    required this.topInset,
    required this.onPlay,
  });

  final MediaItem song;
  final int rank;
  final double topInset;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).scaffoldBackgroundColor;
    final foreground = Theme.of(context).colorScheme.onSurface;
    final artist = song.artist ?? '';

    return Stack(
      fit: StackFit.expand,
      children: [
        ImageWidget(song: song, size: double.infinity),
        _slideGradientOverlay(surface),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.48),
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                        color: kAccent.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.local_fire_department_rounded,
                            color: kAccent, size: 14),
                        const SizedBox(width: 5),
                        Text(
                          'TRENDING #$rank',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    song.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 32,
                      height: 1.06,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                  if (artist.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      artist,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(color: foreground.withValues(alpha: 0.78)),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: onPlay,
                    style: FilledButton.styleFrom(
                      backgroundColor: kAccent,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 22),
                    label: const Text('Play now'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReleaseSlide extends StatelessWidget {
  const _ReleaseSlide({
    required this.album,
    required this.topInset,
    required this.onOpen,
  });

  final Album album;
  final double topInset;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).scaffoldBackgroundColor;
    final foreground = Theme.of(context).colorScheme.onSurface;
    final artists = album.artists
        ?.map((artist) => artist['name'])
        .whereType<String>()
        .where((name) => name.isNotEmpty)
        .join(', ');

    return Stack(
      fit: StackFit.expand,
      children: [
        if (album.thumbnailUrl.isEmpty)
          ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            child: Center(
                child: Icon(Icons.album_outlined, size: 72, color: foreground)),
          )
        else
          ImageWidget(album: album, size: double.infinity),
        _slideGradientOverlay(surface),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'New Releases',
                    style: TextStyle(
                      color: foreground,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    album.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 34,
                      height: 1.06,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                  if (artists != null && artists.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      artists,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(color: foreground.withValues(alpha: 0.78)),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.album_outlined, size: 19),
                    label: const Text('Open release'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
