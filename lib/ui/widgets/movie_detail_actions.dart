import 'package:zuno/ui/utils/brand.dart';
import 'package:flutter/material.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

class MovieDetailActions extends StatelessWidget {
  const MovieDetailActions({
    super.key,
    required this.saved,
    required this.onSave,
    this.onPlay,
    this.onTrailer,
    this.tagline,
    this.overview,
  });

  final bool saved;
  final VoidCallback onSave;
  final VoidCallback? onPlay;
  final VoidCallback? onTrailer;
  final String? tagline;
  final String? overview;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onPlay != null)
          FilledButton.icon(
            onPressed: onPlay,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              backgroundColor: movieAccent,
              foregroundColor: movieInk,
              textStyle: const TextStyle(fontWeight: FontWeight.w700),
            ),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Play'),
          ),
        if (tagline case final subtitle? when subtitle.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              subtitle,
              style: const TextStyle(
                  color: movieMuted, fontStyle: FontStyle.italic),
            ),
          ),
        if (overview case final summary? when summary.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              summary,
              style: const TextStyle(
                  color: kInk, fontSize: 14, height: 1.45),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          children: [
            OutlinedButton.icon(
              onPressed: onSave,
              style: OutlinedButton.styleFrom(
                foregroundColor: movieAccent,
                side: const BorderSide(color: movieOutline),
              ),
              icon: Icon(saved
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded),
              label: Text(saved ? 'In Watchlist' : 'Watchlist'),
            ),
            if (onTrailer != null)
              OutlinedButton.icon(
                onPressed: onTrailer,
                style: OutlinedButton.styleFrom(
                  foregroundColor: movieAccent,
                  side: const BorderSide(color: movieOutline),
                ),
                icon: const Icon(Icons.smart_display_outlined),
                label: const Text('Trailer'),
              ),
          ],
        ),
      ],
    );
  }
}
