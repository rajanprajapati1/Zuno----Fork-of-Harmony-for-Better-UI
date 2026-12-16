import 'package:zuno/ui/utils/brand.dart';
import 'package:flutter/material.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

class MovieDetailSections extends StatefulWidget {
  const MovieDetailSections({super.key, required this.sections});

  final Map<String, Widget> sections;

  @override
  State<MovieDetailSections> createState() => _MovieDetailSectionsState();
}

class _MovieDetailSectionsState extends State<MovieDetailSections> {
  String? _selection;

  @override
  Widget build(BuildContext context) {
    if (widget.sections.isEmpty) return const SizedBox.shrink();

    final current = widget.sections.containsKey(_selection)
        ? _selection
        : widget.sections.keys.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final section in widget.sections.keys)
              ChoiceChip(
                label: Text(section),
                selected: section == current,
                showCheckmark: false,
                selectedColor: movieAccent,
                backgroundColor: movieSurface,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: section == current ? movieInk : kInk,
                ),
                side: const BorderSide(color: movieOutline),
                onSelected: (_) => setState(() => _selection = section),
              ),
          ],
        ),
        const SizedBox(height: 12),
        widget.sections[current]!,
      ],
    );
  }
}

class MovieSourcePicker extends StatelessWidget {
  const MovieSourcePicker({
    super.key,
    required this.sources,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<StreamSource> sources;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (var index = 0; index < sources.length; index++)
          ChoiceChip(
            label: Text('${sources[index].name} · ${sources[index].quality}'),
            selected: index == selectedIndex,
            showCheckmark: false,
            selectedColor: movieAccent,
            backgroundColor: movieSurface,
            labelStyle: TextStyle(
              color: index == selectedIndex ? movieInk : kInk,
            ),
            side: const BorderSide(color: movieOutline),
            onSelected: (_) => onSelected(index),
          ),
      ],
    );
  }
}
