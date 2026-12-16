import 'package:zuno/ui/utils/brand.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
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

  @override
  void initState() {
    super.initState();
    _scheduleAutoAdvance();
  }

  void _scheduleAutoAdvance() {
    _autoTimer?.cancel();
    if (widget.slides.length <= 1) return;
    _autoTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || !_pages.hasClients || widget.slides.length <= 1) return;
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
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var index = 0; index < widget.slides.length; index++)
                      GestureDetector(
                        onTap: () => _pages.animateToPage(
                          index,
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                        ),
                        child: AnimatedContainer(
                          duration: Motion.medium,
                          curve: Motion.curve,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          height: 6,
                          width: _selected == index ? 20 : 6,
                          decoration: BoxDecoration(
                            color: _selected == index
                                ? kInk
                                : kInk.withValues(alpha: 0.35),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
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
    this.rating = 0,
    this.badge = 'ZUNO ORIGINAL',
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
        rating: movie.voteAverage,
        badge: 'ZUNO ORIGINAL',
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
        rating: show.voteAverage,
        badge: 'ZUNO SERIES',
        backdropUrl: show.backdropUrl,
        posterUrl: show.posterUrl,
        topInset: topInset,
        onDetails: onOpen,
        onPlay: onOpen,
      );

  final String title;
  final String? overview;
  final String year;
  final double rating;
  final String badge;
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
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPlay,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildArtwork(wide: wide),
              Padding(
                padding: EdgeInsets.fromLTRB(20, topInset + 96, 20, 10),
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
          ),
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
          )
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .scale(
                begin: const Offset(1.0, 1.0),
                end: const Offset(1.06, 1.06),
                duration: const Duration(seconds: 8),
                curve: Curves.easeInOut,
              ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xCCFFFFFF),
                Colors.transparent,
                Color(0xE0FFFFFF),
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
          badge,
          style: TextStyle(
            color: kInk.withValues(alpha: 0.88),
            fontWeight: FontWeight.w800,
            fontSize: 11,
            letterSpacing: 1.4,
          ),
        ).appear(index: 0, offset: 0.12),
        const SizedBox(height: 6),
        Text(
          title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: movieDisplayTitle(size: wide ? 52 : 36),
        ).appear(index: 1, offset: 0.08),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (rating > 0) ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF21B55B),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  rating.toStringAsFixed(1),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (year.isNotEmpty)
              Text(
                year,
                style: TextStyle(
                  color: kInk.withValues(alpha: 0.78),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        if (overview case final description? when description.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            description,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: kInk.withValues(alpha: 0.78),
              fontSize: 13,
              height: 1.38,
            ),
          ),
        ],
      ],
    );
  }
}
