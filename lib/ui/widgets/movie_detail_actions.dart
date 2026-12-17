import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/material.dart';

class MovieDetailActions extends StatelessWidget {
  const MovieDetailActions(
      {super.key, required this.saved, required this.onSave, this.onPlay});
  final bool saved;
  final VoidCallback onSave;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        FilledButton.icon(
            style: FilledButton.styleFrom(
                minimumSize: const Size(160, 48),
                backgroundColor: const Color(0xfff7f7fa),
                foregroundColor: Colors.black,
                shape: const StadiumBorder(),
                textStyle: GoogleFonts.figtree(
                    fontWeight: FontWeight.w600, fontSize: 17)),
            onPressed: onPlay,
            icon: const Icon(Icons.play_arrow_rounded, size: 26),
            label: const Text('Play')),
        const SizedBox(width: 12),
        IconButton.filled(
            tooltip: saved ? 'Remove from My List' : 'Add to My List',
            style: IconButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: .17),
                foregroundColor: Colors.white,
                minimumSize: const Size.square(48),
                side: const BorderSide(color: Colors.white12)),
            onPressed: onSave,
            icon: Icon(saved ? Icons.check_rounded : Icons.add_rounded,
                size: 27)),
      ]);
}

class DetailSummary extends StatefulWidget {
  const DetailSummary(this.text, {super.key, this.lines = 2});
  final String text;
  final int lines;
  @override
  State<DetailSummary> createState() => _DetailSummaryState();
}

class _DetailSummaryState extends State<DetailSummary> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const style =
            TextStyle(fontSize: 15, height: 1.25, color: Color(0xffc6c6cb));
        final painter = TextPainter(
            text: TextSpan(
                text: widget.text,
                style: DefaultTextStyle.of(context).style.merge(style)),
            textDirection: Directionality.of(context),
            maxLines: widget.lines,
            textScaler: MediaQuery.textScalerOf(context))
          ..layout(maxWidth: box.maxWidth);
        final overflow = painter.didExceedMaxLines;
        painter.dispose();
        if (!overflow) return Text(widget.text, style: style);
        return InkWell(
            onTap: () => setState(() => expanded = !expanded),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                  child: Text(widget.text,
                      maxLines: expanded ? null : widget.lines,
                      overflow: expanded ? null : TextOverflow.ellipsis,
                      style: style)),
              Container(
                  margin: const EdgeInsets.only(left: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: const ShapeDecoration(
                      color: Colors.white12, shape: StadiumBorder()),
                  child: Text(expanded ? 'LESS' : 'MORE',
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600))),
            ]));
      });
}
