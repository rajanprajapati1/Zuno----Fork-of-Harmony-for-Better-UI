import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/models/tv_show.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/movie_detail_screen.dart';
import 'package:zuno/ui/screens/Movies/movie_home_controller.dart';
import 'package:zuno/ui/screens/Movies/tv_show_detail_screen.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/movie_card.dart';
import 'package:zuno/ui/widgets/movie_shelf.dart';

class MovieSearchScreen extends StatefulWidget {
  const MovieSearchScreen({super.key});

  @override
  State<MovieSearchScreen> createState() => _MovieSearchScreenState();
}

class _MovieSearchScreenState extends State<MovieSearchScreen> {
  final _tmdbService = Get.find<TmdbService>();
  final _searchController = TextEditingController();

  List<Movie> _movies = [];
  List<TvShow> _shows = [];
  Timer? _debounce;
  int _request = 0;
  bool _isLoading = false;
  bool _searchFailed = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String input, {bool submitted = false}) {
    _debounce?.cancel();
    final query = input.trim();
    final request = ++_request;
    setState(() {
      _movies = [];
      _shows = [];
      _searchFailed = false;
      _isLoading = query.isNotEmpty;
    });
    if (query.isEmpty) return;

    if (submitted) {
      _search(query, request);
    } else {
      _debounce = Timer(
        const Duration(milliseconds: 500),
        () => _search(query, request),
      );
    }
  }

  Future<void> _search(String query, int request) async {
    try {
      final (movies, shows) = await (
        _tmdbService.searchMovies(query),
        _tmdbService.searchTvShows(query),
      ).wait;
      if (!mounted || request != _request) return;

      setState(() {
        _movies = movies;
        _shows = shows;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;

      setState(() {
        _searchFailed = true;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: movieBackground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding:
                  const EdgeInsets.fromLTRB(movieGutter, 12, movieGutter, 8),
              child: Text(
                'Search',
                style: movieTitle(size: 26, color: movieInk),
              ),
            ),
            Padding(
              padding:
                  const EdgeInsets.fromLTRB(movieGutter, 4, movieGutter, 14),
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                onSubmitted: (input) =>
                    _onSearchChanged(input, submitted: true),
                autofocus: true,
                textInputAction: TextInputAction.search,
                cursorColor: movieAccent,
                style: const TextStyle(color: movieInk, fontSize: 16),
                decoration: InputDecoration(
                  hintText: 'Search movies and series',
                  hintStyle: const TextStyle(color: movieMuted),
                  filled: true,
                  fillColor: movieSurface,
                  prefixIcon:
                      const Icon(Icons.search_rounded, color: movieMuted),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded,
                              color: movieMuted),
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
              ),
            ),
            Expanded(child: _buildResults(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildResults(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: movieAccent),
      );
    }

    if (_searchController.text.trim().isEmpty) {
      return _buildSuggestions(context);
    }

    if (_movies.isEmpty && _shows.isEmpty) {
      return Center(
        child: Text(
          _searchFailed ? 'Search unavailable. Try again.' : 'No results found',
          textAlign: TextAlign.center,
          style: const TextStyle(color: movieMuted),
        ),
      );
    }

    final topResults = [
      for (var index = 0; index < 3; index++) ...[
        if (index < _movies.length) _movieCard(_movies[index]),
        if (index < _shows.length) _seriesCard(_shows[index]),
      ],
    ];

    return ListView(
      key: ValueKey(_searchController.text.trim()),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: movieScrollClearance(context)),
      children: [
        MovieShelf(
          title: 'Top Results',
          format: MovieShelfFormat.mediumPoster,
          itemCount: topResults.length,
          itemBuilder: (_, index) => topResults[index],
        ),
        if (_movies.isNotEmpty && _shows.isNotEmpty) ...[
          MovieShelf(
            title: 'Movies (${_movies.length})',
            format: MovieShelfFormat.compactPoster,
            itemCount: _movies.length,
            itemBuilder: (_, index) => _movieCard(_movies[index]),
          ),
          MovieShelf(
            title: 'Series (${_shows.length})',
            format: MovieShelfFormat.compactPoster,
            itemCount: _shows.length,
            itemBuilder: (_, index) => _seriesCard(_shows[index]),
          ),
        ] else if (_movies.length > topResults.length ||
            _shows.length > topResults.length)
          MovieShelf(
            title: _movies.isNotEmpty ? 'More Movies' : 'More Series',
            format: MovieShelfFormat.compactPoster,
            itemCount: (_movies.isNotEmpty ? _movies.length : _shows.length) -
                topResults.length,
            itemBuilder: (_, index) => _movies.isNotEmpty
                ? _movieCard(_movies[index + topResults.length])
                : _seriesCard(_shows[index + topResults.length]),
          ),
      ],
    );
  }

  Widget _buildSuggestions(BuildContext context) {
    if (!Get.isRegistered<MovieHomeController>())
      return const SizedBox.shrink();
    final controller = Get.find<MovieHomeController>();

    return Obx(() {
      final movies = controller.trendingMovies.take(10).toList();
      final shows = controller.featuredSeries.take(10).toList();
      return ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.only(bottom: movieScrollClearance(context)),
        children: [
          MovieShelf(
            title: 'Trending Movies',
            format: MovieShelfFormat.mediumPoster,
            itemCount: movies.length,
            itemBuilder: (_, index) => _movieCard(movies[index]),
          ),
          MovieShelf(
            title: 'Trending Series',
            format: MovieShelfFormat.compactPoster,
            itemCount: shows.length,
            itemBuilder: (_, index) => _seriesCard(shows[index]),
          ),
        ],
      );
    });
  }

  MovieCard _movieCard(Movie movie) => MovieCard(
        movie: movie,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
              builder: (_) => MovieDetailScreen(movieId: movie.id)),
        ),
      );

  MovieCard _seriesCard(TvShow show) => MovieCard.series(
        show: show,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => TvShowDetailScreen(tvId: show.id)),
        ),
      );
}
