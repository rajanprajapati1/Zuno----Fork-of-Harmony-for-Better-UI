import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'bottom_nav_bar.dart';
import 'movie_theme.dart';
import 'zuno_app_drawer.dart';

const animeAccent = Color(0xffc3a6ff);
const dramaAccent = Color(0xffffb7ae);

enum SeriesStyle {
  anime('Anime', animeAccent, Color(0xff24163e)),
  drama('K-Drama', dramaAccent, Color(0xff371c28));

  const SeriesStyle(this.label, this.accent, this.shadow);
  final String label;
  final Color accent, shadow;

  TextStyle title(double size) => this == anime
      ? movieDisplayTitle(size: size)
          .copyWith(fontWeight: FontWeight.w800, height: 1.02)
      : GoogleFonts.newsreader(
          fontSize: size + 3,
          color: Colors.white,
          height: 1.02,
          letterSpacing: -.9,
          fontWeight: FontWeight.w600);
}

class SeriesButton extends StatelessWidget {
  const SeriesButton(this.icon, this.label, this.action,
      {super.key, this.color = Colors.white});
  final IconData icon;
  final String label;
  final VoidCallback action;
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox.square(
      dimension: 44,
      child: DockGlass(
          dark: true,
          child: Material(
              type: MaterialType.transparency,
              child: IconButton(
                onPressed: action,
                tooltip: label,
                icon: Icon(icon, color: color, size: 23),
              ))));
}

class SeriesHeader extends StatelessWidget {
  const SeriesHeader(
      {super.key,
      required this.style,
      required this.top,
      required this.settings,
      this.search});
  final SeriesStyle style;
  final double top;
  final VoidCallback settings;
  final VoidCallback? search;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(movieGutter, top + 8, movieGutter, 24),
        decoration: const BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black54, Colors.transparent])),
        child: Row(children: [
          Expanded(
              child: Text(style.label,
                  style: movieDisplayTitle(size: 30)
                      .copyWith(fontWeight: FontWeight.w800))),
          if (search != null) ...[
            SeriesButton(Icons.search_rounded, 'Search', search!),
            const SizedBox(width: 8)
          ],
          SeriesButton(Icons.person_outline_rounded, 'Settings', settings),
          const SizedBox(width: 8),
          SeriesButton(Icons.menu_rounded, 'Open menu',
              () => ZunoSyncDrawerScope.maybeOf(context)?.open()),
        ]),
      );
}

class SeriesArtwork extends StatelessWidget {
  const SeriesArtwork(
      {super.key,
      required this.style,
      required this.poster,
      required this.banner,
      this.tint});
  final String poster, banner;
  final SeriesStyle style;
  final Color? tint;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final portrait = box.maxWidth < box.maxHeight * 1.12;
        final images = (portrait ? [poster, banner] : [banner, poster])
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList();
        Widget image(int index) {
          if (index >= images.length) return ColoredBox(color: style.shadow);
          return CachedNetworkImage(
              imageUrl: images[index],
              fit: BoxFit.cover,
              alignment: const Alignment(0, -.55),
              fadeInDuration: const Duration(milliseconds: 220),
              errorWidget: (_, __, ___) => image(index + 1));
        }

        return Stack(fit: StackFit.expand, children: [
          image(0),
          DecoratedBox(
              decoration: BoxDecoration(
                  gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black38,
              Colors.transparent,
              style.shadow.withValues(alpha: .15),
              Color.alphaBlend(Colors.black45, tint ?? style.shadow),
              tint != null ? Colors.black : style.shadow
            ],
            stops: const [0, .25, .48, .87, 1],
          ))),
        ]);
      });
}

class SeriesSlide {
  const SeriesSlide(
      {required this.title,
      required this.poster,
      required this.banner,
      required this.facts,
      required this.open,
      required this.saveButton,
      this.play,
      this.description});
  final String title, poster, banner, facts;
  final String? description;
  final VoidCallback open;
  final VoidCallback? play;
  final Widget saveButton;
}

class SeriesShowcase extends StatefulWidget {
  const SeriesShowcase(
      {super.key,
      required this.style,
      required this.slides,
      required this.top});
  final SeriesStyle style;
  final List<SeriesSlide> slides;
  final double top;
  @override
  State<SeriesShowcase> createState() => _SeriesShowcaseState();
}

class _SeriesShowcaseState extends State<SeriesShowcase> {
  final _pages = PageController();
  Timer? _timer;
  int _index = 0;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        !TickerMode.valuesOf(context).enabled;
    _schedule();
  }

  @override
  void didUpdateWidget(SeriesShowcase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slides.length != widget.slides.length) {
      _index = _index.clamp(0, widget.slides.length - 1);
      _schedule();
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (_reduced || widget.slides.length < 2) return;
    _timer = Timer.periodic(const Duration(seconds: 7), (_) {
      if (!_pages.hasClients ||
          !_pages.position.hasViewportDimension ||
          _pages.position.isScrollingNotifier.value ||
          ModalRoute.of(context)?.isCurrent == false) return;
      _go((_index + 1) % widget.slides.length);
    });
  }

  void _go(int i) {
    if (_reduced) {
      _pages.jumpToPage(i);
      return;
    }
    _pages.animateToPage(i,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOutCubic);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final height = (size.height * .69).clamp(420.0, 650.0);
    return SizedBox(
        height: height + widget.top * .5,
        child: ClipRRect(
          borderRadius:
              const BorderRadius.vertical(bottom: Radius.circular(34)),
          child: Stack(fit: StackFit.expand, children: [
            PageView.builder(
              scrollBehavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    ...ScrollConfiguration.of(context).dragDevices,
                    PointerDeviceKind.mouse
                  }),
              controller: _pages,
              itemCount: widget.slides.length,
              onPageChanged: (i) {
                setState(() => _index = i);
                _schedule();
              },
              itemBuilder: (_, i) => _page(widget.slides[i], size.width),
            ),
            if (widget.slides.length > 1)
              Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < widget.slides.length; i++)
                          Semantics(
                              button: true,
                              selected: i == _index,
                              label: widget.slides[i].title,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _go(i),
                                child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 17),
                                    child: AnimatedContainer(
                                      duration: _reduced
                                          ? Duration.zero
                                          : const Duration(milliseconds: 220),
                                      width: i == _index ? 26 : 6,
                                      height: 6,
                                      decoration: ShapeDecoration(
                                          shape: const StadiumBorder(),
                                          color: i == _index
                                              ? widget.style.accent
                                              : Colors.white38),
                                    )),
                              )),
                      ])),
          ]),
        ));
  }

  Widget _page(SeriesSlide slide, double width) {
    final style = widget.style;
    return Stack(fit: StackFit.expand, children: [
      GestureDetector(
          onTap: slide.open,
          excludeFromSemantics: true,
          child: SeriesArtwork(
              style: style, poster: slide.poster, banner: slide.banner)),
      Positioned(
          bottom: 48,
          left: movieGutter,
          right: movieGutter,
          child: Center(
              child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              GestureDetector(
                  onTap: slide.open,
                  child: Column(children: [
                    if (slide.description?.isNotEmpty == true) ...[
                      Text(slide.description!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: style.accent,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              letterSpacing: .4)),
                      const SizedBox(height: 8),
                    ],
                    Text(slide.title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: style.title(width < 370 ? 32 : 38)),
                    if (slide.facts.isNotEmpty) ...[
                      const SizedBox(height: 9),
                      Text(slide.facts,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14,
                              color: Colors.white,
                              fontWeight: FontWeight.w500))
                    ],
                  ])),
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(
                    child: FilledButton.icon(
                  onPressed: slide.play ?? slide.open,
                  style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      shape: const StadiumBorder(),
                      minimumSize: const Size(146, 46)),
                  icon: Icon(slide.play == null
                      ? Icons.info_outline_rounded
                      : Icons.play_arrow_rounded),
                  label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(slide.play == null ? 'View details' : 'Play',
                          maxLines: 1,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16))),
                )),
                const SizedBox(width: 10),
                slide.saveButton,
                if (slide.play != null) ...[
                  const SizedBox(width: 10),
                  SeriesButton(
                      Icons.info_outline_rounded, 'Details', slide.open)
                ],
              ]),
            ]),
          ))),
    ]);
  }
}

class SeriesDetailArtwork extends StatelessWidget {
  const SeriesDetailArtwork(
      {super.key,
      required this.style,
      required this.tint,
      required this.poster,
      required this.banner,
      required this.title,
      required this.subtitle,
      required this.facts,
      required this.action});
  final SeriesStyle style;
  final Color tint;
  final String poster, banner, title, subtitle, facts;
  final Widget action;
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    return Stack(children: [
      Positioned.fill(
          child: SeriesArtwork(
              style: style, tint: tint, poster: poster, banner: banner)),
      Padding(
          padding: EdgeInsets.fromLTRB(movieGutter, top + 8, movieGutter, 0),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              SeriesButton(Icons.arrow_back_ios_new_rounded, 'Back',
                  () => Navigator.maybePop(context)),
              action,
            ]),
            SizedBox(height: (size.height * .34).clamp(130.0, 340.0)),
            if (subtitle.isNotEmpty) ...[
              Text(subtitle,
                  style: TextStyle(
                      fontSize: 14,
                      color: style.accent,
                      fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 9),
            ],
            Text(title,
                textAlign: TextAlign.center,
                style: style.title(35),
                maxLines: 3,
                overflow: TextOverflow.ellipsis),
            if (facts.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(facts,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 14)),
            ],
          ])),
    ]);
  }
}
