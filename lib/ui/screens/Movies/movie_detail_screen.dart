import 'package:zuno/ui/utils/brand.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/video_player_screen.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_detail_actions.dart';
import 'package:zuno/ui/widgets/movie_detail_backdrop.dart';
import 'package:zuno/ui/widgets/movie_detail_sections.dart';
import 'package:zuno/ui/widgets/movie_card.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/movie_shelf.dart';

class MovieDetailScreen extends StatefulWidget {
  final int movieId;
  const MovieDetailScreen({super.key, required this.movieId});

  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  static const Color _bgColor = movieBackground;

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
              child: CircularProgressIndicator(color: movieAccent),
            )
          : _detail == null
              ? const Center(
                  child: Text(
                    'Failed to load movie',
                    style: TextStyle(color: kInk),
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
        MovieDetailBackdrop(
          backdropUrl: movie.backdropUrl,
          posterUrl: movie.posterUrl,
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                Semantics(
                  header: true,
                  child: Text(movie.title, style: movieTitle(size: 28)),
                ),
                const SizedBox(height: 8),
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
                          color: moviePanel,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded,
                                color: movieAccent, size: 14),
                            const SizedBox(width: 3),
                            Text(
                              movie.ratingText,
                              style: const TextStyle(
                                color: kInk,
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
                          color: movieSurface,
                          border: Border.all(
                              color: kInk.withValues(alpha: 0.12)),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          g.name,
                          style: const TextStyle(
                              color: kInk, fontSize: 12),
                        ),
                      );
                    }).toList(),
                  ).appear(index: 3),
                const SizedBox(height: 20),

                Obx(() => MovieDetailActions(
                      saved:
                          _streamService.isInWatchlist(movie.id, isTv: false),
                      tagline: detail.tagline,
                      overview: movie.overview,
                      onSave: () => _toggleWatchlist(movie),
                      onTrailer: detail.mainTrailer == null
                          ? null
                          : () => _launchTrailer(detail.mainTrailer!),
                      onPlay: () => _playMovie(detail),
                    )).appear(index: 4),
                const SizedBox(height: 20),
                MovieDetailSections(
                  sections: {
                    if (detail.similar.isNotEmpty)
                      'Related': MovieShelf(
                        title: 'Similar Movies',
                        format: MovieShelfFormat.compactPoster,
                        itemCount: detail.similar.length,
                        itemBuilder: (context, index) => MovieCard(
                          movie: detail.similar[index],
                          onTap: () => Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                              builder: (_) => MovieDetailScreen(
                                movieId: detail.similar[index].id,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (detail.cast.isNotEmpty)
                      'Cast': SizedBox(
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
                                      backgroundColor: movieSurface,
                                      backgroundImage:
                                          actor.profileUrl.isNotEmpty
                                              ? CachedNetworkImageProvider(
                                                  actor.profileUrl)
                                              : null,
                                      child: actor.profileUrl.isEmpty
                                          ? const Icon(Icons.person,
                                              color: Colors.black54, size: 30)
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
                    if (sources.isNotEmpty)
                      'Sources': MovieSourcePicker(
                        sources: sources,
                        selectedIndex: _selectedSourceIndex,
                        onSelected: (index) =>
                            setState(() => _selectedSourceIndex = index),
                      ),
                  },
                ),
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
