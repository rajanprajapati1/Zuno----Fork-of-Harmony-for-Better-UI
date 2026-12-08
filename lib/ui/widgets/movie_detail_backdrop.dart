import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

class MovieDetailBackdrop extends StatelessWidget {
  const MovieDetailBackdrop({
    super.key,
    required this.backdropUrl,
    required this.posterUrl,
  });

  final String backdropUrl;
  final String posterUrl;

  @override
  Widget build(BuildContext context) {
    final hasBackdrop = backdropUrl.isNotEmpty;
    final artworkUrl = hasBackdrop ? backdropUrl : posterUrl;
    final height =
        (MediaQuery.sizeOf(context).width * 9 / 16).clamp(180.0, 420.0);

    return SliverAppBar(
      expandedHeight: height,
      pinned: true,
      automaticallyImplyLeading: false,
      backgroundColor: movieBackground,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      actions: [
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 12),
          child: IconButton.filled(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            style: IconButton.styleFrom(
              minimumSize: const Size.square(44),
              backgroundColor: const Color(0xBF171717),
              foregroundColor: Colors.white,
              side: const BorderSide(color: movieOutline),
            ),
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: movieSurface),
            if (artworkUrl.isNotEmpty)
              CachedNetworkImage(
                imageUrl: artworkUrl,
                fit: BoxFit.cover,
                alignment: hasBackdrop ? Alignment.center : Alignment.topCenter,
                errorWidget: (_, __, ___) =>
                    const ColoredBox(color: movieSurface),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, movieBackground],
                  stops: [0.78, 1],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
