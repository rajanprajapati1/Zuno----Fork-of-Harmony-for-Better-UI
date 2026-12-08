import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:zuno/models/album.dart';
import 'package:zuno/ui/widgets/image_widget.dart';

class MusicReleaseCarousel extends StatefulWidget {
  const MusicReleaseCarousel({
    super.key,
    required this.albums,
    required this.onOpen,
  });

  final List<Album> albums;
  final ValueChanged<Album> onOpen;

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

  void _goTo(int index) {
    if (!_pages.hasClients || index < 0 || index >= widget.albums.length)
      return;
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.albums.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final textScale = MediaQuery.textScalerOf(context).scale(16);
        final height = (width * 1.12).clamp(350.0, 490.0) +
            (textScale - 16).clamp(0, 80) * 4;
        final behavior = ScrollConfiguration.of(context);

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
                itemCount: widget.albums.length,
                itemBuilder: (context, index) => _ReleaseSlide(
                  album: widget.albums[index],
                  onOpen: () => widget.onOpen(widget.albums[index]),
                ),
              ),
              if (width >= 600 && _index > 0)
                PositionedDirectional(
                  start: 20,
                  top: height * 0.42,
                  child: _arrow(
                    'Previous release',
                    Icons.arrow_back_ios_new_rounded,
                    () => _goTo(_index - 1),
                  ),
                ),
              if (width >= 600 && _index < widget.albums.length - 1)
                PositionedDirectional(
                  end: 20,
                  top: height * 0.42,
                  child: _arrow(
                    'Next release',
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

class _ReleaseSlide extends StatelessWidget {
  const _ReleaseSlide({required this.album, required this.onOpen});

  final Album album;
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
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                surface.withValues(alpha: 0.82),
                surface
              ],
              stops: const [0.24, 0.74, 1],
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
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
