import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/video_player_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_card.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class MovieDetailScreen extends StatefulWidget {
  final int movieId;
  const MovieDetailScreen({super.key, required this.movieId});

  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  static const Color _bgColor = Color(0xFF0E0B0B);

  final TmdbService _tmdbService = Get.find<TmdbService>();
  late final MovieStreamService _streamService =
      Get.isRegistered<MovieStreamService>()
          ? Get.find<MovieStreamService>()
          : MovieStreamService();

  MovieDetail? _detail;
  bool _isLoading = true;
  int _selectedSourceIndex = 0;

  @override
  void initState() {
    super.initState();
    _streamService.ensureInitialized();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    try {
      final detail = await _tmdbService.getMovieDetails(widget.movieId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: kAccent),
            )
          : _detail == null
              ? const Center(
                  child: Text(
                    'Failed to load movie',
                    style: TextStyle(color: Colors.white),
                  ),
                )
              : _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final detail = _detail!;
    final movie = detail.movie;
    final sources = _streamService.getMovieSources(
      widget.movieId,
      imdbId: detail.imdbId,
    );

    return CustomScrollView(
      slivers: [
        // Backdrop with back button
        SliverAppBar(
          expandedHeight: 300,
          pinned: true,
          backgroundColor: _bgColor,
          leading: TVFocusWrapper(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(20),
            focusColor: kAccent,
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.arrow_back, color: Colors.white),
            ),
          ),
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(
              fit: StackFit.expand,
              children: [
                if (movie.backdropUrl.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: movie.backdropUrl,
                    fit: BoxFit.cover,
                  ),
                // Bottom gradient
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        _bgColor.withValues(alpha: 0.82),
                        _bgColor,
                      ],
                      stops: const [0.3, 0.78, 1.0],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Content
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title
                Text(
                  movie.title,
                  style: headerFont(size: 32, color: Colors.white),
                ).appear(index: 0),
                const SizedBox(height: 8),

                // Tagline
                if (detail.tagline != null && detail.tagline!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      detail.tagline!,
                      style: TextStyle(
                        color: Colors.grey[400],
                        fontSize: 15,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ).appear(index: 1),

                // Meta row
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (movie.voteAverage > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF21D07A),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star,
                                color: Colors.white, size: 14),
                            const SizedBox(width: 3),
                            Text(
                              movie.ratingText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (movie.year.isNotEmpty)
                      Text(
                        movie.year,
                        style: TextStyle(color: Colors.grey[400], fontSize: 14),
                      ),
                    if (detail.runtimeText.isNotEmpty)
                      Text(
                        detail.runtimeText,
                        style: TextStyle(color: Colors.grey[400], fontSize: 14),
                      ),
                  ],
                ).appear(index: 2),
                const SizedBox(height: 12),

                // Genres
                if (detail.genres.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: detail.genres.map((g) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: kSheetSurface,
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12)),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          g.name,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 12),
                        ),
                      );
                    }).toList(),
                  ).appear(index: 3),
                const SizedBox(height: 20),

                // Play + Watchlist Row
                Row(
                  children: [
                    Expanded(
                      child: PressScale(
                        child: TVFocusWrapper(
                          onTap: () => _playMovie(detail),
                          borderRadius: BorderRadius.circular(12),
                          focusColor: kAccent,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [kAccent, kAccentDeep],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.play_arrow_rounded,
                                    color: Colors.white, size: 26),
                                SizedBox(width: 8),
                                Text(
                                  'Play',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Obx(() {
                      final inWatchlist =
                          _streamService.isInWatchlist(movie.id, isTv: false);
                      return PressScale(
                        child: TVFocusWrapper(
                          onTap: () => _toggleWatchlist(movie),
                          borderRadius: BorderRadius.circular(12),
                          focusColor: kAccent,
                          child: Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: inWatchlist
                                  ? kAccent.withValues(alpha: 0.18)
                                  : kSheetSurface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: inWatchlist
                                    ? kAccent
                                    : Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                            child: Center(
                              child: PopSwitcher(
                                child: Icon(
                                  inWatchlist
                                      ? Icons.bookmark_rounded
                                      : Icons.bookmark_border_rounded,
                                  key: ValueKey(inWatchlist),
                                  color: inWatchlist ? kAccent : Colors.white,
                                  size: 24,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ).appear(index: 4),
                const SizedBox(height: 10),

                // Watch Trailer button
                if (detail.mainTrailer != null)
                  PressScale(
                    child: TVFocusWrapper(
                      onTap: () => _launchTrailer(detail.mainTrailer!),
                      borderRadius: BorderRadius.circular(12),
                      focusColor: kAccent,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: kSheetSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14)),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.play_circle_outline,
                                color: Colors.white, size: 22),
                            SizedBox(width: 8),
                            Text(
                              'Watch Trailer',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ).appear(index: 5),
                const SizedBox(height: 18),

                // Servers / Sources Selector
                if (sources.isNotEmpty) ...[
                  Text(
                    'Servers / Sources',
                    style: sectionFont(size: 16, color: Colors.white),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: sources.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final src = sources[index];
                        final selected = index == _selectedSourceIndex;
                        return TVFocusWrapper(
                          onTap: () =>
                              setState(() => _selectedSourceIndex = index),
                          borderRadius: BorderRadius.circular(20),
                          focusColor: kAccent,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: selected ? kAccent : kSheetSurface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: selected
                                    ? kAccent
                                    : Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  src.name,
                                  style: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : Colors.white70,
                                    fontSize: 12.5,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  src.quality,
                                  style: TextStyle(
                                    color: selected
                                        ? Colors.white.withValues(alpha: 0.9)
                                        : Colors.grey[500],
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 22),
                ],

                // Overview
                if (movie.overview != null && movie.overview!.isNotEmpty) ...[
                  Text(
                    'Overview',
                    style: sectionFont(size: 19, color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    movie.overview!,
                    style: TextStyle(
                      color: Colors.grey[300],
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                // Cast
                if (detail.cast.isNotEmpty) ...[
                  Text(
                    'Cast',
                    style: sectionFont(size: 19, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 140,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: detail.cast.length,
                      itemBuilder: (context, index) {
                        final actor = detail.cast[index];
                        return Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: SizedBox(
                            width: 80,
                            child: Column(
                              children: [
                                CircleAvatar(
                                  radius: 35,
                                  backgroundColor: kSheetSurface,
                                  backgroundImage: actor.profileUrl.isNotEmpty
                                      ? CachedNetworkImageProvider(
                                          actor.profileUrl)
                                      : null,
                                  child: actor.profileUrl.isEmpty
                                      ? const Icon(Icons.person,
                                          color: Colors.white54, size: 30)
                                      : null,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  actor.name,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 11),
                                ),
                                if (actor.character != null)
                                  Text(
                                    actor.character!,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.grey[500],
                                      fontSize: 10,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Similar Movies
                if (detail.similar.isNotEmpty) ...[
                  Text(
                    'Similar Movies',
                    style: sectionFont(size: 19, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 260,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: detail.similar.length,
                      itemBuilder: (context, index) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: MovieCard(
                            movie: detail.similar[index],
                            onTap: () {
                              Navigator.pushReplacement(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => MovieDetailScreen(
                                    movieId: detail.similar[index].id,
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ],

                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _toggleWatchlist(Movie movie) {
    _streamService.toggleWatchlist(
      WatchHistoryItem(
        id: movie.id,
        title: movie.title,
        posterPath: movie.posterPath ?? '',
        backdropPath: movie.backdropPath ?? '',
        isTv: false,
      ),
    );
  }

  void _playMovie(MovieDetail detail) {
    final movie = detail.movie;
    _streamService.recordWatch(
      WatchHistoryItem(
        id: movie.id,
        title: movie.title,
        posterPath: movie.posterPath ?? '',
        backdropPath: movie.backdropPath ?? '',
        isTv: false,
      ),
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen.movie(
          title: movie.title,
          tmdbId: widget.movieId,
          imdbId: detail.imdbId,
          initialSourceIndex: _selectedSourceIndex,
        ),
      ),
    );
  }

  Future<void> _launchTrailer(MovieTrailer trailer) async {
    final uri = Uri.parse(trailer.youtubeUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
