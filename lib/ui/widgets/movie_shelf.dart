import 'package:flutter/material.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

enum MovieShelfFormat {
  landscape(16 / 9, 0.70, 190, 340),
  largePoster(2 / 3, 0.32, 105, 184),
  mediumPoster(2 / 3, 0.28, 96, 156),
  compactPoster(2 / 3, 0.25, 84, 132);

  const MovieShelfFormat(
    this.aspectRatio,
    this.widthFraction,
    this.minWidth,
    this.maxWidth,
  );

  final double aspectRatio;
  final double widthFraction;
  final double minWidth;
  final double maxWidth;
}

class MovieShelf extends StatelessWidget {
  const MovieShelf({
    super.key,
    required this.title,
    required this.format,
    required this.itemCount,
    required this.itemBuilder,
    this.showYear = true,
    this.gutter = movieGutter,
  });

  final String title;
  final MovieShelfFormat format;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool showYear;
  final double gutter;

  @override
  Widget build(BuildContext context) {
    if (itemCount == 0) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth * format.widthFraction)
            .clamp(format.minWidth, format.maxWidth);
        final textScaler = MediaQuery.textScalerOf(context);
        final captionHeight = textScaler.scale(13) * 1.4 +
            (showYear ? textScaler.scale(11) * 1.4 : 0) +
            12;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 4),
              child: Semantics(
                header: true,
                child: Text(title, style: movieSectionTitle(size: 20)),
              ),
            ),
            SizedBox(
              height: width / format.aspectRatio + captionHeight + 12,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 4),
                itemCount: itemCount,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) => SizedBox(
                  width: width,
                  child: itemBuilder(context, index),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }
}
