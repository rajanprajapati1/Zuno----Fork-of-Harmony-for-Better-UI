import 'package:zuno/ui/utils/brand.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/ui/screens/Movies/movie_detail_screen.dart';
import 'package:zuno/ui/screens/Movies/movie_home_controller.dart';
import 'package:zuno/ui/screens/Movies/tv_show_detail_screen.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_banner.dart';
import 'package:zuno/ui/widgets/movie_card.dart';
import 'package:zuno/ui/widgets/movie_genre_tiles.dart';
import 'package:zuno/ui/widgets/movie_shelf.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class MovieDiscoverScreen extends StatelessWidget {
  const MovieDiscoverScreen({
    super.key,
    this.isHome = false,
    this.topInset = 0,
  });

  final bool isHome;
  final double topInset;

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<MovieHomeController>();
    final streamService = Get.find<MovieStreamService>();

    return Obx(() {
      if (controller.isLoading.isTrue) {
        const spinner = Center(
          child: CircularProgressIndicator(color: movieAccent),
        );
        return const CustomScrollView(
          physics:
              AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
          slivers: [SliverFillRemaining(hasScrollBody: false, child: spinner)],
        );
      }

      final selectedGenreId = isHome ? null : controller.selectedGenreId.value;
      final movies = controller.trendingMovies.take(isHome ? 3 : 5).toList();
      final series = controller.featuredSeries.take(isHome ? 2 : 0).toList();
      final slides = [
        for (final movie in movies)
          FeaturedScreening.movie(
            movie: movie,
            topInset: topInset,
            onOpen: () => _openDetail(context, movie),
          ),
        for (final show in series)
          FeaturedScreening.series(
            show: show,
            topInset: topInset,
            onOpen: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => TvShowDetailScreen(tvId: show.id),
            )),
          ),
      ];

      return ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        padding: EdgeInsets.zero,
        children: [
          if (slides.isNotEmpty)
            FeaturedCarousel(
              slides: slides,
              topInset: topInset,
            )
          else
            SizedBox(height: topInset),

          const SizedBox(height: 16),

          if (!isHome && controller.genres.isNotEmpty)
            MovieGenreTiles(
              genres: controller.genres.toList(),
              selectedId: selectedGenreId,
              onSelected: (genre) => controller.selectGenre(genre?.id),
              includeAll: true,
            ).appear(index: 1),

          const SizedBox(height: 12),

          // If a genre is selected, show genre filtered grid
          if (selectedGenreId != null)
            _buildGenreResults(context, controller)
          else ...[
            // Featured
            _buildMovieRow(
              context,
              title: 'Featured',
              movies: controller.trendingMovies,
              rowIndex: 2,
            ),

            // Continue Watching
            if (streamService.continueWatching.isNotEmpty)
              _buildContinueWatchingRow(context, streamService)
                  .appear(index: 3),

            if (controller.trendingMovies.length >= 3)
              _buildMovieRow(
                context,
                title: 'Top 10 Movies Today',
                format: MovieShelfFormat.largePoster,
                movies: controller.trendingMovies.take(10).toList(),
                showRank: true,
                rowIndex: 4,
              ),

            // Bollywood & Hindi
            _buildMovieRow(
              context,
              title: 'Bollywood & Hindi',
              format: MovieShelfFormat.mediumPoster,
              movies: controller.indianMovies,
              rowIndex: 4,
            ),

            // Popular
            _buildMovieRow(
              context,
              title: 'Popular',
              format: MovieShelfFormat.compactPoster,
              movies: controller.popularMovies,
              rowIndex: 5,
            ),

            // Now Playing
            _buildMovieRow(
              context,
              title: 'Now Playing',
              format: MovieShelfFormat.landscape,
              movies: controller.nowPlayingMovies,
              rowIndex: 6,
            ),

            // Top Rated
            _buildMovieRow(
              context,
              title: 'Top Rated',
              movies: controller.topRatedMovies,
              rowIndex: 7,
            ),

            // Upcoming
            _buildMovieRow(
              context,
              title: 'Coming Soon',
              format: MovieShelfFormat.largePoster,
              movies: controller.upcomingMovies,
              rowIndex: 8,
            ),
          ],

          SizedBox(height: movieScrollClearance(context)),
        ],
      );
    });
  }

  Widget _buildGenreResults(
      BuildContext context, MovieHomeController controller) {
    final selectedGenre = controller.genres.firstWhereOrNull(
      (g) => g.id == controller.selectedGenreId.value,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Text(
            selectedGenre?.name ?? 'Movies',
            style: movieSectionTitle(size: 22, color: kInk),
          ),
        ),
        if (controller.isLoadingGenre.isTrue)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: CircularProgressIndicator(color: movieAccent),
            ),
          )
        else if (controller.genreMovies.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: Text(
                'No movies found for this genre',
                style: GoogleFonts.plusJakartaSans(
                  color: kInk.withValues(alpha: 0.55),
                  fontSize: 14,
                ),
              ),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 165,
              childAspectRatio: 0.55,
              crossAxisSpacing: 12,
              mainAxisSpacing: 14,
            ),
            itemCount: controller.genreMovies.length,
            itemBuilder: (context, index) {
              final movie = controller.genreMovies[index];
              return MovieCard(
                movie: movie,
                width: double.infinity,
                onTap: () => _openDetail(context, movie),
              );
            },
          ),
      ],
    );
  }

  Widget _buildContinueWatchingRow(
      BuildContext context, MovieStreamService streamService) {
    final items = streamService.continueWatching;
    if (items.isEmpty) return const SizedBox.shrink();

    return MovieShelf(
      title: 'Continue Watching',
      format: MovieShelfFormat.landscape,
      itemCount: items.length,
      showYear: false,
      itemBuilder: (context, index) {
        final item = items[index];
        final imageUrl =
            item.backdropUrl.isNotEmpty ? item.backdropUrl : item.posterUrl;
        return TVFocusWrapper(
          onTap: () => _resumeItem(context, item),
          borderRadius: BorderRadius.circular(movieTileRadius),
          scaleFactor: 1.04,
          child: PressScale(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(movieTileRadius),
                          border: Border.all(
                            color: kInk.withValues(alpha: 0.08),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(movieTileRadius),
                          child: imageUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: imageUrl,
                                  fit: BoxFit.cover,
                                  placeholder: (_, __) =>
                                      Container(color: movieSurface),
                                  errorWidget: (_, __, ___) =>
                                      Container(color: movieSurface),
                                )
                              : Container(
                                  color: movieSurface,
                                  child: const Icon(Icons.play_circle_outline,
                                      color: Colors.black26, size: 40),
                                ),
                        ),
                      ),
                      // Subtle bottom gradient
                      ClipRRect(
                        borderRadius: BorderRadius.circular(movieTileRadius),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.72),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // Play badge
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: movieAccent.withValues(alpha: 0.9),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: movieInk,
                            size: 22,
                          ),
                        ),
                      ),
                      // Remove button
                      Positioned(
                        top: 6,
                        right: 6,
                        child: GestureDetector(
                          onTap: () => streamService.removeFromContinueWatching(
                              item.id,
                              isTv: item.isTv),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.7),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                          ),
                        ),
                      ),
                      // Progress / Episode info
                      if (item.isTv &&
                          item.season != null &&
                          item.episode != null)
                        Positioned(
                          bottom: 8,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'S${item.season} E${item.episode}',
                              style: GoogleFonts.plusJakartaSans(
                                color: movieAccent,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    color: kInk,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMovieRow(
    BuildContext context, {
    required String title,
    required List<Movie> movies,
    MovieShelfFormat format = MovieShelfFormat.mediumPoster,
    bool showRank = false,
    int rowIndex = 0,
  }) {
    if (movies.isEmpty) return const SizedBox.shrink();

    return MovieShelf(
      title: title,
      format: format,
      itemCount: movies.length,
      itemBuilder: (context, index) => MovieCard(
        movie: movies[index],
        artworkAspectRatio: format.aspectRatio,
        rank: showRank ? index + 1 : null,
        onTap: () => _openDetail(context, movies[index]),
      ),
    ).appear(index: rowIndex);
  }

  void _resumeItem(BuildContext context, WatchHistoryItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => item.isTv
            ? TvShowDetailScreen(tvId: item.id)
            : MovieDetailScreen(movieId: item.id),
      ),
    );
  }

  void _openDetail(BuildContext context, Movie movie) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MovieDetailScreen(movieId: movie.id),
      ),
    );
  }
}
