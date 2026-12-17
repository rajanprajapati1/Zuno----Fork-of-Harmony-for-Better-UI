import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/video_player_screen.dart';
import 'package:zuno/ui/widgets/movie_detail_actions.dart';
import 'package:zuno/ui/widgets/movie_detail_backdrop.dart';
import 'package:zuno/ui/widgets/movie_detail_sections.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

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
                    style: TextStyle(color: movieInk),
                  ),
                )
              : _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final detail = _detail!;
    final sources = _streamService.getMovieSources(
      widget.movieId,
      imdbId: detail.imdbId,
    );

    final item = detail.movie;
    final title = item.title;
    final genres =
        detail.genres.whereType<Genre>().map((genre) => genre.name).toList();
    final id = detail.imdbId;
    final description = item.overview ?? detail.tagline ?? '';
    return MovieDetailPage(
      title: title,
      extras: detail.extras,
      poster: item.posterUrl,
      backdrop: item.backdropUrl,
      shareUrl: id != null && id.startsWith('tt')
          ? 'https://www.imdb.com/title/$id/'
          : 'https://www.themoviedb.org/movie/${item.id}',
      subtitle: ['Movie', ...genres.take(2)].join(' · '),
      summary: description,
      facts: [
        if (item.year.isNotEmpty) item.year,
        if (detail.runtimeText.isNotEmpty) detail.runtimeText,
        if (item.voteAverage > 0) '★ ${item.ratingText}',
        if (detail.extras.rating?.isNotEmpty == true) detail.extras.rating!
      ].join(' · '),
      actions: Obx(() => MovieDetailActions(
          saved: _streamService.isInWatchlist(item.id, isTv: false),
          onSave: () => _toggleWatchlist(item),
          onPlay: () => _playMovie(detail))),
      sections: MovieDetailSections(
        title: title,
        description: description,
        genres: genres.join(', '),
        extras: detail.extras,
        info: {'Released': item.year, 'Run Time': detail.runtimeText},
        videos: detail.trailers.whereType<MovieTrailer>().toList(),
        cast: detail.cast.whereType<CastMember>().toList(),
        sources: sources,
        selected: _selectedSourceIndex,
        onSelect: (index) => setState(() => _selectedSourceIndex = index),
        related: detail.similar.isEmpty
            ? null
            : DetailRail(
                title: 'Related',
                width: 100,
                height: 150,
                count: detail.similar.length,
                item: (i) {
                  final other = detail.similar[i];
                  return DetailTile(
                      url: other.posterUrl,
                      title: other.title,
                      poster: true,
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  MovieDetailScreen(movieId: other.id))));
                }),
      ),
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
          overview: movie.overview,
          cast: detail.cast,
          initialSourceIndex: _selectedSourceIndex,
        ),
      ),
    );
  }
}
