import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/models/tv_show.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

class FeaturedCarousel extends StatefulWidget {
  const FeaturedCarousel({
    super.key,
    required this.slides,
    required this.topInset,
  }) : assert(slides.length > 0);

  final List<FeaturedScreening> slides;
  final double topInset;

  @override
  State<FeaturedCarousel> createState() => _FeaturedCarouselState();
}

class _FeaturedCarouselState extends State<FeaturedCarousel> {
  final _pages = PageController();
  int _selected = 0;

  @override
  void didUpdateWidget(FeaturedCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selected < widget.slides.length) return;
    _selected = widget.slides.length - 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pages.hasClients) _pages.jumpToPage(_selected);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 680;
        final viewportHeight = MediaQuery.sizeOf(context).height;
        final artworkHeight = wide
            ? (viewportHeight * 0.62).clamp(390.0, 550.0)
            : (viewportHeight * 0.73).clamp(395.0, 570.0);
        final textSize = MediaQuery.textScalerOf(context).scale(16);
        final contentHeight = widget.topInset + 120 + textSize * 11;

        return Column(
          children: [
            SizedBox(
              height: math.max(artworkHeight, contentHeight),
              child: PageView.builder(
                controller: _pages,
                scrollBehavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    ...ScrollConfiguration.of(context).dragDevices,
                    PointerDeviceKind.mouse,
                  },
                ),
                itemCount: widget.slides.length,
                onPageChanged: (index) => setState(() => _selected = index),
                itemBuilder: (_, index) => widget.slides[index],
              ),
            ),
            if (widget.slides.length > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var index = 0; index < widget.slides.length; index++)
                    Semantics(
                      selected: _selected == index,
                      child: IconButton(
                        tooltip:
                            'Featured title ${index + 1} of ${widget.slides.length}',
                        style: IconButton.styleFrom(
                          minimumSize: const Size(36, 44),
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () => _pages.animateToPage(
                          index,
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                        ),
                        icon: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          height: 5,
                          width: _selected == index ? 18 : 5,
                          decoration: BoxDecoration(
                            color:
                                _selected == index ? movieAccent : movieMuted,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class FeaturedScreening extends StatelessWidget {
  const FeaturedScreening({
    super.key,
    required this.title,
    required this.overview,
    required this.year,
    required this.backdropUrl,
    required this.posterUrl,
    required this.onDetails,
    required this.onPlay,
    required this.topInset,
  });

  factory FeaturedScreening.movie({
    required Movie movie,
    required double topInset,
    required VoidCallback onOpen,
  }) =>
      FeaturedScreening(
        title: movie.title,
        overview: movie.overview,
        year: movie.year,
        backdropUrl: movie.backdropUrl,
        posterUrl: movie.posterUrl,
        topInset: topInset,
        onDetails: onOpen,
        onPlay: onOpen,
      );

  factory FeaturedScreening.series({
    required TvShow show,
    required double topInset,
    required VoidCallback onOpen,
  }) =>
      FeaturedScreening(
        title: show.name,
        overview: show.overview,
        year: show.year,
        backdropUrl: show.backdropUrl,
        posterUrl: show.posterUrl,
        topInset: topInset,
        onDetails: onOpen,
        onPlay: onOpen,
      );

  final String title;
  final String? overview;
  final String year;
  final String backdropUrl;
  final String posterUrl;
  final VoidCallback onDetails;
  final VoidCallback onPlay;
  final double topInset;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 680;
        return Stack(
          fit: StackFit.expand,
          children: [
            _buildArtwork(wide: wide),
            Padding(
              padding: EdgeInsets.fromLTRB(18, topInset, 18, 12),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540),
                  child: SingleChildScrollView(
                    primary: false,
                    reverse: true,
                    child: _buildContent(wide: wide),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildArtwork({required bool wide}) {
    final usePoster = posterUrl.isNotEmpty && (!wide || backdropUrl.isEmpty);
    final url = usePoster ? posterUrl : backdropUrl;
    const fallback = ColoredBox(
      color: moviePanel,
      child: Center(
        child: Icon(Icons.movie_outlined, color: movieMuted, size: 52),
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        if (url.isEmpty)
          fallback
        else
          CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            alignment: usePoster ? const Alignment(0, -0.58) : Alignment.center,
            placeholder: (_, __) => fallback,
            errorWidget: (_, __, ___) => fallback,
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x88090909),
                Colors.transparent,
                Color(0xB8090909),
                movieBackground,
              ],
              stops: [0.0, 0.25, 0.71, 1.0],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent({required bool wide}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          year.isEmpty ? 'Featured' : year,
          style: const TextStyle(
            color: movieAccent,
            fontWeight: FontWeight.w700,
            fontSize: 12,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: movieDisplayTitle(size: wide ? 54 : 39),
        ),
        if (overview case final description? when description.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            description,
            textAlign: TextAlign.center,
            maxLines: wide ? 3 : 2,
            overflow: TextOverflow.ellipsis,
            style:
                const TextStyle(color: movieMuted, fontSize: 13, height: 1.4),
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: movieAccent,
                foregroundColor: movieInk,
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: onPlay,
              icon: const Icon(Icons.play_arrow_rounded, size: 22),
              label: const Text('Watch Now'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: movieOutline),
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: onDetails,
              icon: const Icon(Icons.info_outline_rounded, size: 18),
              label: const Text('Details'),
            ),
          ],
        ),
      ],
    );
  }
}
