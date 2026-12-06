import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/ui/screens/Movies/movie_detail_screen.dart';
import 'package:zuno/ui/screens/Movies/movie_home_controller.dart';
import 'package:zuno/ui/screens/Movies/tv_show_detail_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_banner.dart';
import 'package:zuno/ui/widgets/movie_card.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class MovieDiscoverScreen extends StatelessWidget {
  const MovieDiscoverScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<MovieHomeController>();
    final streamService = Get.find<MovieStreamService>();

    return Obx(() {
      if (controller.isLoading.isTrue) {
        return const Center(
          child: CircularProgressIndicator(color: kAccent),
        );
      }

      final selectedGenreId = controller.selectedGenreId.value;

      return RefreshIndicator(
        color: kAccent,
        backgroundColor: kSheetSurface,
        onRefresh: controller.refresh,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // Hero Banner
            if (controller.bannerMovie != null)
              MovieBanner(
                movie: controller.bannerMovie!,
                onTap: () => _openDetail(context, controller.bannerMovie!),
                onPlayTap: () => _openDetail(context, controller.bannerMovie!),
              ).appear(index: 0),

            const SizedBox(height: 16),

            // Genre Filter Chips
            if (controller.genres.isNotEmpty)
              _buildGenreChips(controller).appear(index: 1),

            const SizedBox(height: 12),

            // If a genre is selected, show genre filtered grid
            if (selectedGenreId != null)
              _buildGenreResults(context, controller)
            else ...[
              // Continue Watching
              if (streamService.continueWatching.isNotEmpty)
                _buildContinueWatchingRow(context, streamService)
                    .appear(index: 2),

              // Top 10 Today (Netflix-style numbered row)
              if (controller.trendingMovies.length >= 3)
                _buildTopTenRow(
                  context,
                  movies: controller.trendingMovies.take(10).toList(),
                  rowIndex: 3,
                ),

              // Trending Now
              _buildMovieRow(
                context,
                title: 'Trending Now',
                movies: controller.trendingMovies,
                rowIndex: 4,
              ),

              // Bollywood & Hindi
              _buildMovieRow(
                context,
                title: 'Bollywood & Hindi',
                movies: controller.indianMovies,
                rowIndex: 4,
              ),

              // Popular
              _buildMovieRow(
                context,
                title: 'Popular',
                movies: controller.popularMovies,
                rowIndex: 5,
              ),

              // Now Playing
              _buildMovieRow(
                context,
                title: 'Now Playing',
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
                movies: controller.upcomingMovies,
                rowIndex: 8,
              ),
            ],

            const SizedBox(height: 90),
          ],
        ),
      );
    });
  }

  Widget _buildGenreChips(MovieHomeController controller) {
    final selectedId = controller.selectedGenreId.value;
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        children: [
          _GenreChip(
            label: 'All',
            selected: selectedId == null,
            onTap: () => controller.selectGenre(null),
          ),
          ...controller.genres.map(
            (genre) => _GenreChip(
              label: genre.name,
              selected: selectedId == genre.id,
              onTap: () => controller.selectGenre(genre.id),
            ),
          ),
        ],
      ),
    );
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
            style: sectionFont(size: 22, color: Colors.white),
          ),
        ),
        if (controller.isLoadingGenre.isTrue)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: CircularProgressIndicator(color: kAccent),
            ),
          )
        else if (controller.genreMovies.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: Text(
                'No movies found for this genre',
                style: GoogleFonts.plusJakartaSans(
                  color: Colors.white.withValues(alpha: 0.55),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
          child: Text(
            'Continue Watching',
            style: sectionFont(size: 20, color: Colors.white),
          ),
        ),
        SizedBox(
          height: 175,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final imageUrl = item.backdropUrl.isNotEmpty
                  ? item.backdropUrl
                  : item.posterUrl;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: TVFocusWrapper(
                  onTap: () => _resumeItem(context, item),
                  borderRadius: BorderRadius.circular(14),
                  scaleFactor: 1.05,
                  child: PressScale(
                    child: SizedBox(
                      width: 220,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.08),
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: imageUrl.isNotEmpty
                                        ? CachedNetworkImage(
                                            imageUrl: imageUrl,
                                            fit: BoxFit.cover,
                                            placeholder: (_, __) => Container(
                                                color: kSheetSurface),
                                            errorWidget: (_, __, ___) =>
                                                Container(color: kSheetSurface),
                                          )
                                        : Container(
                                            color: kSheetSurface,
                                            child: const Icon(
                                                Icons.play_circle_outline,
                                                color: Colors.white24,
                                                size: 40),
                                          ),
                                  ),
                                ),
                                // Subtle bottom gradient
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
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
                                      color: kAccent.withValues(alpha: 0.9),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.play_arrow_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                  ),
                                ),
                                // Remove button
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: GestureDetector(
                                    onTap: () => streamService
                                        .removeFromContinueWatching(item.id,
                                            isTv: item.isTv),
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.black.withValues(alpha: 0.7),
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
                                        color:
                                            Colors.black.withValues(alpha: 0.7),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'S${item.season} E${item.episode}',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: kAccent,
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
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _buildTopTenRow(
    BuildContext context, {
    required List<Movie> movies,
    int rowIndex = 0,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: kAccent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'TOP 10',
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Movies Today',
                style: sectionFont(size: 20, color: Colors.white),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 220,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: movies.length,
            itemBuilder: (context, index) {
              final movie = movies[index];
              final rank = index + 1;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: TVFocusWrapper(
                  onTap: () => _openDetail(context, movie),
                  borderRadius: BorderRadius.circular(14),
                  child: PressScale(
                    child: SizedBox(
                      width: 168,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 0,
                            bottom: -8,
                            child: Stack(
                              children: [
                                Text(
                                  '$rank',
                                  style: headerFont(size: 116).copyWith(
                                    foreground: Paint()
                                      ..style = PaintingStyle.stroke
                                      ..strokeWidth = 3.5
                                      ..color =
                                          Colors.white.withValues(alpha: 0.55),
                                  ),
                                ),
                                Text(
                                  '$rank',
                                  style: headerFont(
                                    size: 116,
                                    color: const Color(0xFF0E0B0B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            right: 0,
                            top: 0,
                            bottom: 6,
                            width: 126,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: movie.posterUrlSmall.isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: movie.posterUrlSmall,
                                      fit: BoxFit.cover,
                                      placeholder: (_, __) =>
                                          Container(color: kSheetSurface),
                                      errorWidget: (_, __, ___) => Container(
                                        color: kSheetSurface,
                                        child: const Icon(Icons.movie_rounded,
                                            color: Colors.white38),
                                      ),
                                    )
                                  : Container(
                                      color: kSheetSurface,
                                      child: const Icon(Icons.movie_rounded,
                                          color: Colors.white38),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
      ],
    ).appear(index: rowIndex);
  }

  Widget _buildMovieRow(
    BuildContext context, {
    required String title,
    required List<Movie> movies,
    int rowIndex = 0,
  }) {
    if (movies.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
          child: Text(
            title,
            style: sectionFont(size: 20, color: Colors.white),
          ),
        ),
        SizedBox(
          height: 256,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: movies.length,
            itemBuilder: (context, index) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: MovieCard(
                  movie: movies[index],
                  onTap: () => _openDetail(context, movies[index]),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
      ],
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

class _GenreChip extends StatelessWidget {
  const _GenreChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: TVFocusWrapper(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: PressScale(
          child: AnimatedContainer(
            duration: Motion.fast,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? kAccent : kSheetSurface,
              borderRadius: BorderRadius.circular(100),
              border: Border.all(
                color: selected
                    ? kAccent
                    : Colors.white.withValues(alpha: 0.1),
              ),
            ),
            child: Center(
              child: Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  color: selected
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.7),
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
