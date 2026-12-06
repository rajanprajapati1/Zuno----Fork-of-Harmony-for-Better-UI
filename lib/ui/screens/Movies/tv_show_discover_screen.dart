import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:zuno/models/tv_show.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/tv_show_detail_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class TvShowDiscoverScreen extends StatefulWidget {
  const TvShowDiscoverScreen({super.key});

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
        child: CircularProgressIndicator(color: kAccent),
      );
    }

    return RefreshIndicator(
      color: kAccent,
      backgroundColor: kSheetSurface,
      onRefresh: () async {
        setState(() => _isLoading = true);
        await _loadContent();
      },
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          // Header
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Text(
                'TV Shows',
                style: headerFont(size: 36, color: Colors.white),
              ).appear(index: 0),
            ),
          ),

          // Hero banner
          if (_trending.isNotEmpty)
            _buildHeroBanner(_trending.first).appear(index: 1),

          const SizedBox(height: 20),
          _buildShowRow('Trending Shows', _trending, rowIndex: 2),
          _buildShowRow('Indian Shows', _indian, rowIndex: 3),
          _buildShowRow('Popular', _popular, rowIndex: 4),
          _buildShowRow('Top Rated', _topRated, rowIndex: 5),
          const SizedBox(height: 90),
        ],
      ),
    );
  }

  Widget _buildHeroBanner(TvShow show) {
    final bannerHeight =
        MediaQuery.of(context).size.width > 800 ? 400.0 : 290.0;
    return TVFocusWrapper(
      onTap: () => _openDetail(show),
      borderRadius: BorderRadius.circular(18),
      scaleFactor: 1.0,
      child: Container(
        height: bannerHeight,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (show.backdropUrl.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: show.backdropUrl,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(color: kSheetSurface),
                  errorWidget: (_, __, ___) => Container(color: kSheetSurface),
                )
              else
                Container(color: kSheetSurface),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      const Color(0xFF0E0B0B).withValues(alpha: 0.3),
                      const Color(0xFF0E0B0B).withValues(alpha: 0.92),
                    ],
                    stops: const [0.0, 0.4, 1.0],
                  ),
                ),
              ),
              Positioned(
                bottom: 20,
                left: 20,
                right: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      show.name,
                      style: headerFont(size: 28, color: Colors.white),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    if (show.overview != null && show.overview!.isNotEmpty)
                      Text(
                        show.overview!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    const SizedBox(height: 14),
                    TVFocusWrapper(
                      onTap: () => _openDetail(show),
                      borderRadius: BorderRadius.circular(100),
                      child: PressScale(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 10),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [kAccent, kAccentDeep],
                            ),
                            borderRadius: BorderRadius.circular(100),
                            boxShadow: [
                              BoxShadow(
                                color: kAccent.withValues(alpha: 0.35),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.play_arrow_rounded,
                                  color: Colors.white, size: 22),
                              const SizedBox(width: 6),
                              Text(
                                'Watch Now',
                                style: GoogleFonts.plusJakartaSans(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShowRow(String title, List<TvShow> shows, {int rowIndex = 0}) {
    if (shows.isEmpty) return const SizedBox.shrink();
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
            itemCount: shows.length,
            itemBuilder: (context, index) {
              final show = shows[index];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: TVFocusWrapper(
                  onTap: () => _openDetail(show),
                  borderRadius: BorderRadius.circular(14),
                  scaleFactor: 1.06,
                  child: PressScale(
                    child: SizedBox(
                      width: 140,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: AspectRatio(
                                aspectRatio: 2 / 3,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    show.posterUrl.isNotEmpty
                                        ? CachedNetworkImage(
                                            imageUrl: show.posterUrlSmall,
                                            fit: BoxFit.cover,
                                            placeholder: (_, __) => Container(
                                                color: kSheetSurface),
                                            errorWidget: (_, __, ___) =>
                                                Container(
                                              color: kSheetSurface,
                                              child: const Icon(
                                                  Icons.tv_rounded,
                                                  color: Colors.white24,
                                                  size: 36),
                                            ),
                                          )
                                        : Container(
                                            color: kSheetSurface,
                                            child: const Icon(Icons.tv_rounded,
                                                color: Colors.white24,
                                                size: 36),
                                          ),
                                    if (show.voteAverage > 0)
                                      Positioned(
                                        top: 8,
                                        right: 8,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 7, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: Colors.black
                                                .withValues(alpha: 0.72),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: Colors.white
                                                  .withValues(alpha: 0.14),
                                              width: 0.8,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.star_rounded,
                                                  color: kAccent, size: 12),
                                              const SizedBox(width: 3),
                                              Text(
                                                show.ratingText,
                                                style:
                                                    GoogleFonts.plusJakartaSans(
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
                          const SizedBox(height: 8),
                          Text(
                            show.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                            ),
                          ),
                          if (show.year.isNotEmpty)
                            Text(
                              show.year,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.5),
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
        const SizedBox(height: 8),
      ],
    ).appear(index: rowIndex);
  }

  void _openDetail(TvShow show) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TvShowDetailScreen(tvId: show.id),
    ));
  }
}
