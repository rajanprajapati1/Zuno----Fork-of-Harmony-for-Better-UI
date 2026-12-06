import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/movie_detail_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_card.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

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
      backgroundColor: const Color(0xFF0E0B0B),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Text(
                'Browse by Genre',
                style: headerFont(size: 34, color: Colors.white),
              ),
            ),

            // Genre chips
            if (_isLoadingGenres)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(
                  child: CircularProgressIndicator(color: kAccent),
                ),
              )
            else
              SizedBox(
                height: 46,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _genres.length,
                  itemBuilder: (context, index) {
                    final genre = _genres[index];
                    final isSelected = _selectedGenre?.id == genre.id;
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 2),
                      child: TVFocusWrapper(
                        onTap: () => _selectGenre(genre),
                        borderRadius: BorderRadius.circular(100),
                        child: PressScale(
                          child: AnimatedContainer(
                            duration: Motion.fast,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: isSelected ? kAccent : kSheetSurface,
                              borderRadius: BorderRadius.circular(100),
                              border: Border.all(
                                color: isSelected
                                    ? kAccent
                                    : Colors.white.withValues(alpha: 0.1),
                              ),
                            ),
                            child: Center(
                              child: Text(
                                genre.name,
                                style: GoogleFonts.plusJakartaSans(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white.withValues(alpha: 0.7),
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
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
                              color: kSheetSurface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                            child: Icon(
                              Icons.category_rounded,
                              color: kAccent.withValues(alpha: 0.8),
                              size: 44,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Select a genre to browse',
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white.withValues(alpha: 0.55),
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    )
                  : _isLoadingMovies
                      ? const Center(
                          child: CircularProgressIndicator(color: kAccent),
                        )
                      : _movies.isEmpty
                          ? Center(
                              child: Text(
                                'No movies found',
                                style: GoogleFonts.plusJakartaSans(
                                  color: Colors.white.withValues(alpha: 0.55),
                                  fontSize: 15,
                                ),
                              ),
                            )
                          : GridView.builder(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 8, 16, 90),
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
