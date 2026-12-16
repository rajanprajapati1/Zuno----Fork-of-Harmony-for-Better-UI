import 'package:zuno/ui/utils/brand.dart';
import 'package:flutter/material.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class MovieGenreTiles extends StatelessWidget {
  const MovieGenreTiles({
    super.key,
    required this.genres,
    required this.selectedId,
    required this.onSelected,
    this.includeAll = false,
  });

  final List<Genre> genres;
  final int? selectedId;
  final ValueChanged<Genre?> onSelected;
  final bool includeAll;

  @override
  Widget build(BuildContext context) {
    final height = 52 + MediaQuery.textScalerOf(context).scale(13) * 2.5;

    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 3),
        itemCount: genres.length + (includeAll ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final genre = includeAll && index == 0
              ? null
              : genres[index - (includeAll ? 1 : 0)];
          return _GenreTile(
            label: genre?.name ?? 'All',
            selected: genre?.id == selectedId,
            onTap: () => onSelected(genre),
          );
        },
      ),
    );
  }
}

class _GenreTile extends StatelessWidget {
  const _GenreTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, tint) = switch (label.toLowerCase()) {
      'action' => (Icons.bolt_rounded, const Color(0xFFAA584A)),
      'adventure' => (Icons.explore_outlined, const Color(0xFF447A70)),
      'animation' => (Icons.auto_awesome_outlined, const Color(0xFF74629D)),
      'comedy' => (
          Icons.sentiment_satisfied_alt_outlined,
          const Color(0xFF966733)
        ),
      'crime' || 'thriller' => (
          Icons.visibility_outlined,
          const Color(0xFF7E4C57)
        ),
      'documentary' => (Icons.public_rounded, const Color(0xFF4C7290)),
      'fantasy' || 'science fiction' => (
          Icons.nights_stay_outlined,
          const Color(0xFF56588D)
        ),
      _ => (Icons.grid_view_rounded, const Color(0xFF62676B)),
    };
    final radius = BorderRadius.circular(8);

    return SizedBox(
      width: label == 'All' ? 72 : 94,
      child: Semantics(
        button: true,
        selected: selected,
        child: TVFocusWrapper(
          onTap: onTap,
          borderRadius: radius,
          scaleFactor: 1,
          child: AnimatedContainer(
            duration: Motion.fast,
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: selected ? movieAccent : movieOutline),
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: selected
                    ? const [movieAccent, movieAccentDeep]
                    : [Color.lerp(movieSurface, tint, 0.52)!, movieSurface],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, size: 19, color: selected ? movieInk : movieAccent),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? movieInk : kInk,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
