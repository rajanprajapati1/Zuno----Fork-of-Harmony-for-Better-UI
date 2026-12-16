import 'package:zuno/ui/utils/brand.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:zuno/models/tv_show.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/tv_show_detail_screen.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_banner.dart';
import 'package:zuno/ui/widgets/movie_shelf.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class TvShowDiscoverScreen extends StatefulWidget {
  const TvShowDiscoverScreen({super.key, this.topInset = 0});

  final double topInset;

  @override
  State<TvShowDiscoverScreen> createState() => _TvShowDiscoverScreenState();
}

class _TvShowDiscoverScreenState extends State<TvShowDiscoverScreen> {
  final TmdbService _tmdbService = Get.find<TmdbService>();
  List<TvShow> _trending = [];
  List<TvShow> _popular = [];
  List<TvShow> _topRated = [];
  List<TvShow> _indian = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadContent();
  }

  Future<void> _loadContent() async {
    try {
      final results = await Future.wait([
        _tmdbService.getTrendingTv(),
        _tmdbService.getPopularTv(),
        _tmdbService.getTopRatedTv(),
        _tmdbService.discoverTvShows(),
      ]);
      if (!mounted) return;
      setState(() {
        _trending = results[0];
        _popular = results[1];
        _topRated = results[2];
        _indian = results[3];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: movieAccent),
      );
    }

    return RefreshIndicator(
      color: movieAccent,
      backgroundColor: movieSurface,
      onRefresh: () async {
        setState(() => _isLoading = true);
        await _loadContent();
      },
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          if (_trending.isNotEmpty)
            FeaturedCarousel(
              topInset: widget.topInset,
              slides: [
                for (final show in _trending.take(5))
                  FeaturedScreening.series(
                    show: show,
                    topInset: widget.topInset,
                    onOpen: () => _openDetail(show),
                  ),
              ],
            )
          else
            SizedBox(height: widget.topInset),
          const SizedBox(height: 20),
          _buildShowRow('Trending Shows', _trending,
              format: MovieShelfFormat.largePoster, rowIndex: 2),
          _buildShowRow('Indian Shows', _indian, rowIndex: 3),
          _buildShowRow('Popular', _popular,
              format: MovieShelfFormat.compactPoster, rowIndex: 4),
          _buildShowRow('Top Rated', _topRated, rowIndex: 5),
          SizedBox(height: movieScrollClearance(context)),
        ],
      ),
    );
  }

  Widget _buildShowRow(
    String title,
    List<TvShow> shows, {
    MovieShelfFormat format = MovieShelfFormat.mediumPoster,
    int rowIndex = 0,
  }) {
    if (shows.isEmpty) return const SizedBox.shrink();
    return MovieShelf(
      title: title,
      format: format,
      itemCount: shows.length,
      itemBuilder: (context, index) {
        final show = shows[index];
        return TVFocusWrapper(
          onTap: () => _openDetail(show),
          borderRadius: BorderRadius.circular(movieTileRadius),
          scaleFactor: 1.04,
          child: PressScale(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(movieTileRadius),
                      border: Border.all(
                        color: kInk.withValues(alpha: 0.08),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(movieTileRadius),
                      child: AspectRatio(
                        aspectRatio: 2 / 3,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            show.posterUrl.isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: show.posterUrlSmall,
                                    fit: BoxFit.cover,
                                    placeholder: (_, __) =>
                                        Container(color: movieSurface),
                                    errorWidget: (_, __, ___) => Container(
                                      color: movieSurface,
                                      child: const Icon(Icons.tv_rounded,
                                          color: Colors.black26, size: 36),
                                    ),
                                  )
                                : Container(
                                    color: movieSurface,
                                    child: const Icon(Icons.tv_rounded,
                                        color: Colors.black26, size: 36),
                                  ),
                            if (show.voteAverage > 0)
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.14),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.star_rounded,
                                          color: movieAccent, size: 12),
                                      const SizedBox(width: 3),
                                      Text(
                                        show.ratingText,
                                        style: GoogleFonts.plusJakartaSans(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  show.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    color: kInk,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                ),
                if (show.year.isNotEmpty)
                  Text(
                    show.year,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: kInk.withValues(alpha: 0.5),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ).appear(index: rowIndex);
  }

  void _openDetail(TvShow show) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TvShowDetailScreen(tvId: show.id),
    ));
  }
}
