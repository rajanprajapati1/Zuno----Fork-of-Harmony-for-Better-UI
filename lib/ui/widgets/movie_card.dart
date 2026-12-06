import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class MovieCard extends StatelessWidget {
  final Movie movie;
  final VoidCallback? onTap;
  final double width;
  final bool showTitle;

  const MovieCard({
    super.key,
    required this.movie,
    this.onTap,
    this.width = 140,
    this.showTitle = true,
  });

  @override
  Widget build(BuildContext context) {
    return TVFocusWrapper(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      scaleFactor: 1.06,
      child: PressScale(
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Poster
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                    width: 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        movie.posterUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: movie.posterUrlSmall,
                                fit: BoxFit.cover,
                                placeholder: (_, __) => Container(
                                  color: kSheetSurface,
                                  child: const Center(
                                    child: Icon(Icons.movie_rounded,
                                        color: Colors.white24, size: 36),
                                  ),
                                ),
                                errorWidget: (_, __, ___) => Container(
                                  color: kSheetSurface,
                                  child: const Center(
                                    child: Icon(Icons.broken_image_rounded,
                                        color: Colors.white24, size: 36),
                                  ),
                                ),
                              )
                            : Container(
                                color: kSheetSurface,
                                child: const Center(
                                  child: Icon(Icons.movie_rounded,
                                      color: Colors.white24, size: 36),
                                ),
                              ),
                        // Rating badge
                        if (movie.voteAverage > 0)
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
                                  color: Colors.white.withValues(alpha: 0.14),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.star_rounded,
                                      color: _ratingColor(movie.voteAverage),
                                      size: 13),
                                  const SizedBox(width: 3),
                                  Text(
                                    movie.ratingText,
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
              // Title & Year
              if (showTitle) ...[
                const SizedBox(height: 8),
                Text(
                  movie.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                ),
                if (movie.year.isNotEmpty)
                  Text(
                    movie.year,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Color _ratingColor(double rating) {
    if (rating >= 7.5) return kAccent;
    if (rating >= 5.0) return const Color(0xFFFFC857);
    return const Color(0xFFDB2360);
  }
}
