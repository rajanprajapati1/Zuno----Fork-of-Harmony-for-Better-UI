import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:share_plus/share_plus.dart';
import 'package:zuno/models/title_extras.dart';
import 'package:zuno/ui/screens/Movies/movie_home.dart';
import 'bottom_nav_bar.dart';
import 'movie_detail_actions.dart';
import 'movie_theme.dart';

class MovieDetailPage extends StatefulWidget {
  const MovieDetailPage(
      {super.key,
      required this.title,
      required this.extras,
      required this.poster,
      required this.backdrop,
      required this.subtitle,
      required this.summary,
      required this.facts,
      required this.actions,
      required this.sections,
      required this.shareUrl});
  final TitleExtras extras;
  final String title, poster, backdrop, subtitle, summary, facts, shareUrl;
  final Widget actions, sections;
  @override
  State<MovieDetailPage> createState() => _MovieDetailPageState();
}

class _MovieDetailPageState extends State<MovieDetailPage> {
  Color tint = const Color(0xff171717);
  String get artwork =>
      widget.extras.art ??
      (widget.poster.isEmpty ? widget.backdrop : widget.poster);

  @override
  void initState() {
    super.initState();
    _tint();
  }

  Future<void> _tint() async {
    if (artwork.isEmpty) return;
    try {
      final palette = await PaletteGenerator.fromImageProvider(
          CachedNetworkImageProvider(artwork),
          size: const Size(48, 72),
          maximumColorCount: 8);
      final color =
          palette.darkMutedColor?.color ?? palette.dominantColor?.color;
      if (mounted && color != null)
        setState(() => tint = Color.alphaBlend(const Color(0xC2070709), color));
    } catch (_) {/* Keep the neutral background if artwork is unavailable. */}
  }

  Widget _button(IconData icon, String label, VoidCallback onTap) =>
      SizedBox.square(
          dimension: 44,
          child: DockGlass(
              dark: true,
              child: Material(
                  type: MaterialType.transparency,
                  child: IconButton(
                      tooltip: label,
                      onPressed: onTap,
                      icon: Icon(icon, color: Colors.white, size: 21)))));

  Widget _hero(BuildContext context) {
    final height =
        (MediaQuery.sizeOf(context).width * 1.25).clamp(330.0, 610.0);
    final title = Text(widget.title,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: movieDisplayTitle(size: 38)
            .copyWith(fontWeight: FontWeight.w800, height: 1));
    final logo = widget.extras.logo;
    return ColoredBox(
        color: tint,
        child: Column(children: [
          SizedBox(
              height: height,
              child: Stack(fit: StackFit.expand, children: [
                if (artwork.isNotEmpty)
                  CachedNetworkImage(
                      imageUrl: artwork,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      errorWidget: (_, __, ___) => widget.backdrop.isEmpty
                          ? const SizedBox()
                          : CachedNetworkImage(
                              imageUrl: widget.backdrop,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => const SizedBox())),
                DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                      Colors.black38,
                      Colors.transparent,
                      Colors.transparent,
                      tint
                    ],
                            stops: const [
                      0,
                      .24,
                      .61,
                      1
                    ]))),
                Positioned(
                    bottom: 4,
                    left: 24,
                    right: 24,
                    child: Center(
                        child: Semantics(
                            header: true,
                            label: widget.title,
                            excludeSemantics: true,
                            child: logo == null || logo.isEmpty
                                ? title
                                : CachedNetworkImage(
                                    imageUrl: logo,
                                    width: 264,
                                    height: 76,
                                    fit: BoxFit.contain,
                                    alignment: Alignment.bottomCenter,
                                    fadeOutDuration: Duration.zero,
                                    fadeInDuration: Duration.zero,
                                    placeholder: (_, __) => title,
                                    errorWidget: (_, __, ___) => title)))),
              ])),
          Padding(
              padding:
                  const EdgeInsets.fromLTRB(movieGutter, 10, movieGutter, 16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(widget.subtitle,
                        textAlign: TextAlign.center,
                        style:
                            const TextStyle(fontSize: 15, color: Colors.white)),
                    const SizedBox(height: 17),
                    widget.actions,
                    if (widget.summary.isNotEmpty) ...[
                      const SizedBox(height: 11),
                      DetailSummary(widget.summary,
                          key: ValueKey(widget.summary))
                    ],
                    if (widget.facts.isNotEmpty) ...[
                      const SizedBox(height: 9),
                      Text(widget.facts,
                          style: const TextStyle(
                              fontSize: 14, color: Colors.white70))
                    ],
                  ])),
        ]));
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light
            .copyWith(statusBarColor: Colors.transparent),
        child: Theme(
            data: ThemeData.dark(),
            child: DefaultTextStyle(
                style: GoogleFonts.figtree(color: Colors.white, fontSize: 15),
                child: Stack(children: [
                  ListView(
                      padding: EdgeInsets.only(
                          bottom: movieScrollClearance(context)),
                      children: [_hero(context), widget.sections]),
                  Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                          child: Container(
                        height: MediaQuery.paddingOf(context).top + 75,
                        decoration: const BoxDecoration(
                            gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.black45, Colors.transparent])),
                      ))),
                  Positioned(
                      left: 16,
                      right: 16,
                      top: 8,
                      child: SafeArea(
                          bottom: false,
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _button(Icons.arrow_back_ios_new_rounded,
                                    'Back', () => Navigator.maybePop(context)),
                                Builder(
                                    builder: (ctx) => _button(
                                            Icons.ios_share_rounded, 'Share',
                                            () {
                                          final box = ctx.findRenderObject()
                                              as RenderBox;
                                          Share.share(
                                              '${widget.title}\n${widget.shareUrl}',
                                              sharePositionOrigin:
                                                  box.localToGlobal(
                                                          Offset.zero) &
                                                      box.size);
                                        })),
                              ]))),
                  MovieHome.detailDock(),
                ]))),
      );
}
