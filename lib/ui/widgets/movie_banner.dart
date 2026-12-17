import 'package:get/get.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/models/tv_show.dart';
import 'package:zuno/ui/widgets/motion.dart';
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
  Timer? _autoTimer;
  bool _hovering = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _scheduleAutoAdvance();
  }

  void _scheduleAutoAdvance() {
    _autoTimer?.cancel();
    if (widget.slides.length <= 1) return;
    _autoTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted ||
          !_pages.hasClients ||
          _hovering ||
          _focused ||
          MediaQuery.disableAnimationsOf(context)) {
        return;
      }
      final next = (_selected + 1) % widget.slides.length;
      _pages.animateToPage(
        next,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void didUpdateWidget(FeaturedCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slides.length != widget.slides.length) {
      _scheduleAutoAdvance();
    }
    if (_selected < widget.slides.length) return;
    _selected = widget.slides.length - 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pages.hasClients) _pages.jumpToPage(_selected);
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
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
            : (viewportHeight * 0.77).clamp(395.0, 690.0);
        final textSize = MediaQuery.textScalerOf(context).scale(16);
        final contentHeight =
            widget.topInset + movieHeaderHeight + textSize * 13;
        final reduceMotion = MediaQuery.disableAnimationsOf(context);

        return MouseRegion(
          onEnter: (_) => _hovering = true,
          onExit: (_) => _hovering = false,
          child: Focus(
            canRequestFocus: false,
            onFocusChange: (focused) => _focused = focused,
            child: SizedBox(
              height: math.max(artworkHeight, contentHeight),
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(bottom: Radius.circular(28)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PageView.builder(
                      controller: _pages,
                      scrollBehavior: ScrollConfiguration.of(context).copyWith(
                        dragDevices: {
                          ...ScrollConfiguration.of(context).dragDevices,
                          PointerDeviceKind.mouse,
                        },
                      ),
                      itemCount: widget.slides.length,
                      onPageChanged: (index) =>
                          setState(() => _selected = index),
                      itemBuilder: (_, index) => widget.slides[index],
                    ),
                    if (widget.slides.length > 1)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 3,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var index = 0;
                                index < widget.slides.length;
                                index++)
                              Semantics(
                                selected: index == _selected,
                                button: true,
                                label: widget.slides[index].title,
                                child: InkWell(
                                  customBorder: const StadiumBorder(),
                                  onTap: () {
                                    if (reduceMotion) {
                                      _pages.jumpToPage(index);
                                    } else {
                                      _pages.animateToPage(
                                        index,
                                        duration: Motion.medium,
                                        curve: Motion.curve,
                                      );
                                    }
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 5, vertical: 15),
                                    child: AnimatedContainer(
                                      duration: reduceMotion
                                          ? Duration.zero
                                          : Motion.fast,
                                      curve: Motion.curve,
                                      height: 6,
                                      width: index == _selected ? 22 : 6,
                                      decoration: ShapeDecoration(
                                        color: index == _selected
                                            ? Colors.white
                                            : Colors.white54,
                                        shape: const StadiumBorder(),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class FeaturedScreening extends StatelessWidget {
  const FeaturedScreening({
    super.key,
    required this.title,
    required this.item,
    required this.year,
    this.rating = 0,
    required this.mediaType,
    required this.backdropUrl,
    required this.posterUrl,
    required this.onDetails,
    required this.topInset,
  });

  factory FeaturedScreening.movie({
    required Movie movie,
    required double topInset,
    required VoidCallback onOpen,
  }) =>
      FeaturedScreening(
        title: movie.title,
        item: WatchHistoryItem(
          id: movie.id,
          title: movie.title,
          posterPath: movie.posterPath ?? '',
          backdropPath: movie.backdropPath ?? '',
        ),
        year: movie.year,
        rating: movie.voteAverage,
        mediaType: 'Film',
        backdropUrl: movie.backdropUrl,
        posterUrl: movie.posterUrl,
        topInset: topInset,
        onDetails: onOpen,
      );

  factory FeaturedScreening.series({
    required TvShow show,
    required double topInset,
    required VoidCallback onOpen,
  }) =>
      FeaturedScreening(
        title: show.name,
        item: WatchHistoryItem(
          id: show.id,
          title: show.name,
          isTv: true,
          posterPath: show.posterPath ?? '',
          backdropPath: show.backdropPath ?? '',
        ),
        year: show.year,
        rating: show.voteAverage,
        mediaType: 'Series',
        backdropUrl: show.backdropUrl,
        posterUrl: show.posterUrl,
        topInset: topInset,
        onDetails: onOpen,
      );

  final String title;
  final WatchHistoryItem item;
  final String year;
  final double rating;
  final String mediaType;
  final String backdropUrl;
  final String posterUrl;
  final VoidCallback onDetails;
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
              padding: EdgeInsets.fromLTRB(
                movieGutter,
                topInset + movieHeaderHeight,
                movieGutter,
                48,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: SingleChildScrollView(
                        primary: false,
                        reverse: true,
                        child: _buildContent(wide: wide),
                      ),
                    ),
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
      color: Color(0xFF362F47),
      child: Center(
        child: Icon(Icons.movie_outlined, color: Colors.white38, size: 52),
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
            alignment: usePoster ? const Alignment(0, -0.7) : Alignment.center,
            placeholder: (_, __) => fallback,
            errorWidget: (_, __, ___) => fallback,
          ),
        if (wide)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xBC181622), Colors.transparent],
                stops: [0.0, 0.75],
              ),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x55000000),
                Colors.transparent,
                Color(0xAA07080A),
                movieHeroInk,
              ],
              stops: [0, 0.45, 0.81, 1],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent({required bool wide}) {
    final metadata = [
      mediaType,
      if (year.isNotEmpty) year,
      if (rating > 0) '★ ${rating.toStringAsFixed(1)}',
    ];

    final stream = Get.find<MovieStreamService>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: movieDisplayTitle(size: wide ? 52 : 37).copyWith(
            fontWeight: FontWeight.w800,
            shadows: const [Shadow(blurRadius: 16, color: Colors.black87)],
          ),
        ),
        const SizedBox(height: 9),
        Text(
          metadata.join('  ·  '),
          textAlign: TextAlign.center,
          style: const TextStyle(
              color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: FilledButton.icon(
                onPressed: onDetails,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(154, 46),
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
                icon: const Icon(Icons.info_outline_rounded, size: 20),
                label: const Text('More info'),
              ),
            ),
            const SizedBox(width: 10),
            Obx(() {
              final saved = stream.isInWatchlist(item.id, isTv: item.isTv);
              return IconButton.filled(
                tooltip: saved ? 'Remove from My List' : 'Add to My List',
                onPressed: () => stream.toggleWatchlist(item),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(46),
                  foregroundColor: saved ? movieAccent : Colors.white,
                  backgroundColor: Colors.white24,
                ),
                icon: Icon(saved ? Icons.check_rounded : Icons.add_rounded),
              );
            }),
          ],
        ),
      ],
    );
  }
}
