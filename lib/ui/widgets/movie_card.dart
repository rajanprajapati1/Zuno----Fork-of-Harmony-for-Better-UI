import 'package:zuno/ui/utils/brand.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/models/tv_show.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class MovieCard extends StatelessWidget {
  MovieCard({
    super.key,
    required Movie movie,
    this.onTap,
    this.width = 140,
    this.showTitle = true,
    this.rank,
    this.artworkAspectRatio = 2 / 3,
  })  : _title = movie.title,
        _year = movie.year,
        _posterUrl = movie.posterUrlSmall,
        _backdropUrl = movie.backdropUrl,
        _rating = movie.voteAverage > 0 ? movie.ratingText : null,
        _placeholderIcon = Icons.movie_outlined;

  MovieCard.series({
    super.key,
    required TvShow show,
    this.onTap,
    this.width = 140,
    this.showTitle = true,
    this.artworkAspectRatio = 2 / 3,
  })  : _title = show.name,
        _year = show.year,
        _posterUrl = show.posterUrlSmall,
        _backdropUrl = show.backdropUrl,
        _rating = show.voteAverage > 0 ? show.ratingText : null,
        _placeholderIcon = Icons.tv_outlined,
        rank = null;

  final String _title;
  final String _year;
  final String _posterUrl;
  final String _backdropUrl;
  final String? _rating;
  final IconData _placeholderIcon;
  final VoidCallback? onTap;
  final double width;
  final bool showTitle;
  final int? rank;
  final double artworkAspectRatio;

  @override
  Widget build(BuildContext context) {
    final artwork = artworkAspectRatio > 1 && _backdropUrl.isNotEmpty
        ? _backdropUrl
        : _posterUrl;
    final radius = BorderRadius.circular(movieTileRadius);
    final fallback = ColoredBox(
      color: movieSurface,
      child: Center(
        child: Icon(_placeholderIcon, color: movieMuted, size: 30),
      ),
    );

    return TVFocusWrapper(
      onTap: onTap,
      borderRadius: radius,
      scaleFactor: 1.04,
      child: PressScale(
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ClipRRect(
                  borderRadius: radius,
                  child: AspectRatio(
                    aspectRatio: artworkAspectRatio,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (artwork.isEmpty)
                          fallback
                        else
                          CachedNetworkImage(
                            imageUrl: artwork,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => fallback,
                            errorWidget: (_, __, ___) => fallback,
                          ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: movieOutline),
                            borderRadius: radius,
                          ),
                        ),
                        if (rank case final position?)
                          Positioned(
                            left: 7,
                            bottom: 7,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: movieAccent,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '$position',
                                  semanticsLabel: 'Rank $position',
                                  style: const TextStyle(
                                    color: movieInk,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                          )
                        else if (_rating case final rating?)
                          Positioned(
                            top: 7,
                            right: 7,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xD9090909),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                child: Text(
                                  rating,
                                  semanticsLabel: 'Rating $rating',
                                  style: const TextStyle(
                                    color: movieAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (showTitle) ...[
                const SizedBox(height: 8),
                Text(
                  _title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kInk,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (_year.isNotEmpty)
                  Text(
                    _year,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: movieMuted, fontSize: 11),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
