import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/movie_detail_screen.dart';
import 'package:zuno/ui/widgets/movie_card.dart';
import 'package:zuno/ui/widgets/movie_genre_tiles.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

class MovieGenreScreen extends StatefulWidget {
  const MovieGenreScreen({super.key});

  @override
  State<MovieGenreScreen> createState() => _MovieGenreScreenState();
}

class _MovieGenreScreenState extends State<MovieGenreScreen> {
  final TmdbService _tmdbService = Get.find<TmdbService>();
  List<Genre> _genres = [];
  Genre? _selectedGenre;
  List<Movie> _movies = [];
  bool _isLoadingGenres = true;
  bool _isLoadingMovies = false;

  @override
  void initState() {
    super.initState();
    _loadGenres();
  }

  Future<void> _loadGenres() async {
    try {
      final genres = await _tmdbService.getGenres();
      if (!mounted) return;
      setState(() {
        _genres = genres;
        _isLoadingGenres = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingGenres = false);
    }
  }

  Future<void> _selectGenre(Genre genre) async {
    setState(() {
      _selectedGenre = genre;
      _isLoadingMovies = true;
    });
    try {
      final movies = await _tmdbService.getMoviesByGenre(genre.id);
      if (!mounted) return;
      setState(() {
        _movies = movies;
        _isLoadingMovies = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingMovies = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: movieBackground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title
            Padding(
              padding:
                  const EdgeInsets.fromLTRB(movieGutter, 14, movieGutter, 10),
              child: Text(
                'Browse by Genre',
                style: movieTitle(size: 34, color: movieInk),
              ),
            ),

            if (_isLoadingGenres)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(
                  child: CircularProgressIndicator(color: movieAccent),
                ),
              )
            else
              MovieGenreTiles(
                genres: _genres,
                selectedId: _selectedGenre?.id,
                onSelected: (genre) {
                  if (genre != null) _selectGenre(genre);
                },
              ),
            const SizedBox(height: 12),

            // Movie grid
            Expanded(
              child: _selectedGenre == null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: movieSurface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: movieInk.withValues(alpha: 0.08),
                              ),
                            ),
                            child: Icon(
                              Icons.category_rounded,
                              color: movieAccent.withValues(alpha: 0.8),
                              size: 44,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Select a genre to browse',
                            style: GoogleFonts.plusJakartaSans(
                              color: movieInk.withValues(alpha: 0.55),
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    )
                  : _isLoadingMovies
                      ? const Center(
                          child: CircularProgressIndicator(color: movieAccent),
                        )
                      : _movies.isEmpty
                          ? Center(
                              child: Text(
                                'No movies found',
                                style: GoogleFonts.plusJakartaSans(
                                  color: movieInk.withValues(alpha: 0.55),
                                  fontSize: 15,
                                ),
                              ),
                            )
                          : GridView.builder(
                              padding: const EdgeInsets.fromLTRB(
                                  movieGutter, 8, movieGutter, 90),
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 160,
                                childAspectRatio: 0.55,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                              ),
                              itemCount: _movies.length,
                              itemBuilder: (context, index) {
                                return MovieCard(
                                  movie: _movies[index],
                                  width: double.infinity,
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => MovieDetailScreen(
                                            movieId: _movies[index].id),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
