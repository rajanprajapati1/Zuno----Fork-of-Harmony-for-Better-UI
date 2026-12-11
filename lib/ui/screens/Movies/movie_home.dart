import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:zuno/services/iptv_service.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/live_tv_screen.dart';
import 'package:zuno/ui/screens/Movies/movie_detail_screen.dart';
import 'package:zuno/ui/screens/Movies/movie_discover_screen.dart';
import 'package:zuno/ui/screens/Movies/movie_home_controller.dart';
import 'package:zuno/ui/screens/Movies/movie_search_screen.dart';
import 'package:zuno/ui/screens/Movies/tv_show_detail_screen.dart';
import 'package:zuno/ui/screens/Movies/tv_show_discover_screen.dart';
import 'package:zuno/ui/screens/Settings/settings_screen.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';
import 'package:zuno/ui/widgets/zuno_app_drawer.dart';

enum _MoviePage { home, series, movies, sport, tv, search, watchlist }

class MovieHome extends StatefulWidget {
  const MovieHome({super.key});

  @override
  State<MovieHome> createState() => _MovieHomeState();
}

class _MovieHomeState extends State<MovieHome> {
  _MoviePage _selected = _MoviePage.home;

  @override
  void initState() {
    super.initState();
    if (!Get.isRegistered<TmdbService>()) Get.put(TmdbService());
    if (!Get.isRegistered<IptvService>()) Get.put(IptvService());
    if (!Get.isRegistered<MovieStreamService>()) {
      Get.put(MovieStreamService());
    }
    if (!Get.isRegistered<MovieHomeController>()) {
      Get.put(MovieHomeController());
    }
  }

  static const _topTabs = [
    (_MoviePage.home, 'Home'),
    (_MoviePage.series, 'Series'),
    (_MoviePage.movies, 'Movies'),
    (_MoviePage.tv, 'Live TV'),
    (_MoviePage.sport, 'Sport'),
  ];

  static const _bottomTabs = {
    _MoviePage.home: _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    _MoviePage.watchlist: _NavItem(
      Icons.bookmark_border_rounded,
      Icons.bookmark_rounded,
      'Watchlist',
    ),
    _MoviePage.tv:
        _NavItem(Icons.live_tv_outlined, Icons.live_tv_rounded, 'Live TV'),
    _MoviePage.search:
        _NavItem(Icons.search_outlined, Icons.search_rounded, 'Search'),
  };

  void _openPage(_MoviePage page) {
    if (_selected == page) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _selected = page);
  }

  @override
  Widget build(BuildContext context) {
    final showBottomNav = MediaQuery.viewInsetsOf(context).bottom == 0;

    final hasArtwork = switch (_selected) {
      _MoviePage.home || _MoviePage.series || _MoviePage.movies => true,
      _ => false,
    };
    final topInset = MediaQuery.paddingOf(context).top;

    final content = switch (_selected) {
      _MoviePage.home || _MoviePage.movies => MovieDiscoverScreen(
          key: ValueKey(_selected),
          isHome: _selected == _MoviePage.home,
          topInset: topInset,
        ),
      _MoviePage.series => TvShowDiscoverScreen(topInset: topInset),
      _MoviePage.sport => const LiveTvScreen(
          key: ValueKey(_MoviePage.sport),
          sportsOnly: true,
        ),
      _MoviePage.tv => const LiveTvScreen(key: ValueKey(_MoviePage.tv)),
      _MoviePage.search => const MovieSearchScreen(),
      _MoviePage.watchlist => const _WatchlistView(),
    };

    final hasTopBar = _selected != _MoviePage.search &&
        _selected != _MoviePage.watchlist;

    Widget feed = Padding(
      padding: EdgeInsets.only(
        top: hasArtwork ? 0 : topInset + (hasTopBar ? 96 : 0),
      ),
      child: Builder(
        builder: (context) => MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: content,
        ),
      ),
    );

    if (_selected == _MoviePage.home || _selected == _MoviePage.movies) {
      final scrollBehavior = ScrollConfiguration.of(context);
      feed = ScrollConfiguration(
        behavior: scrollBehavior.copyWith(
          dragDevices: {
            ...scrollBehavior.dragDevices,
            PointerDeviceKind.mouse,
          },
        ),
        child: feed,
      );
    }

    return Theme(
      data: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: movieBackground,
        colorScheme: const ColorScheme.dark(
          primary: movieAccent,
          onPrimary: movieInk,
          secondary: movieAccentDeep,
          onSecondary: movieInk,
          surface: movieSurface,
        ),
      ),
      child: ZunoSyncDrawerHost(
        drawer: const ZunoAppDrawer(currentMode: 'movies'),
        child: Scaffold(
          extendBody: showBottomNav,
          body: Stack(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Motion.curve,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.018),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(_selected),
                    child: feed,
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: AnimatedSlide(
                    duration: Motion.medium,
                    curve: Motion.curve,
                    offset: hasTopBar ? Offset.zero : const Offset(0, -1),
                    child: AnimatedOpacity(
                      duration: Motion.fast,
                      opacity: hasTopBar ? 1 : 0,
                      child: IgnorePointer(
                        ignoring: !hasTopBar,
                        child: _buildHboTopBar(topInset),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          bottomNavigationBar: showBottomNav ? _buildGlassBottomNavBar() : null,
        ),
      ),
    );
  }

  Widget _buildHboTopBar(double topInset) {
    return Container(
        padding: EdgeInsets.fromLTRB(16, topInset + 8, 12, 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: 0.78),
              Colors.black.withValues(alpha: 0.35),
              Colors.transparent,
            ],
            stops: const [0.0, 0.65, 1.0],
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                RichText(
                  text: const TextSpan(
                    children: [
                      TextSpan(
                        text: 'ZUNO',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.6,
                        ),
                      ),
                      TextSpan(
                        text: ' max',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Switch to Music',
                  onPressed: _switchToMusic,
                  icon: const Icon(Icons.music_note_rounded,
                      color: Colors.white, size: 22),
                ),
                IconButton(
                  tooltip: 'Settings',
                  onPressed: () =>
                      SettingsScreen.open(context, isMovies: true),
                  icon: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Icon(Icons.person_rounded,
                        color: Colors.white, size: 17),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (page, label) in _topTabs)
                    Padding(
                      padding: const EdgeInsets.only(right: 22),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _openPage(page),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              label,
                              style: TextStyle(
                                color: _selected == page
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.70),
                                fontSize: 15,
                                fontWeight: _selected == page
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 5),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              height: 2.5,
                              width: _selected == page ? 34 : 0,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
  }

  Widget _buildGlassBottomNavBar() {
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          height: 50 + bottomInset,
          padding: EdgeInsets.only(bottom: bottomInset),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: 0.10),
                Colors.white.withValues(alpha: 0.16),
              ],
            ),
            border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
            ),
          ),
          child: Row(
            children: [
              for (final entry in _bottomTabs.entries)
                Expanded(
                  child: _GlassNavItem(
                    item: entry.value,
                    selected: _selected == entry.key,
                    onTap: () => _openPage(entry.key),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _switchToMusic() {
    Hive.box('AppPrefs').put('appMode', 'music');
    Get.offAllNamed('/');
  }
}

class _GlassNavItem extends StatelessWidget {
  const _GlassNavItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: item.label,
      selected: selected,
      button: true,
      child: Tooltip(
        message: item.label,
        excludeFromSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: 28,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: selected
                    ? RadialGradient(colors: [
                        Colors.white.withValues(alpha: 0.22),
                        Colors.white.withValues(alpha: 0.0),
                      ])
                    : null,
              ),
              child: Center(
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 250),
                  scale: selected ? 1.05 : 1.0,
                  child: Icon(
                    selected ? item.activeIcon : item.icon,
                    size: 25,
                    color: selected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.45),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WatchlistView extends StatelessWidget {
  const _WatchlistView();

  @override
  Widget build(BuildContext context) {
    final streamService = Get.find<MovieStreamService>();

    return Scaffold(
      backgroundColor: movieBackground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
              child: Obx(() {
                final count = streamService.watchlist.length;
                return Row(
                  children: [
                    Text(
                      'My List',
                      style: movieTitle(size: 26, color: Colors.white),
                    ),
                    const SizedBox(width: 10),
                    if (count > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          '$count',
                          style: GoogleFonts.plusJakartaSans(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                );
              }),
            ),
            Expanded(
              child: Obx(() {
                final items = streamService.watchlist;
                if (items.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: movieSurface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                          child: Icon(
                            Icons.bookmark_border_rounded,
                            color: movieAccent.withValues(alpha: 0.85),
                            size: 44,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Your watchlist is empty',
                          style:
                              movieSectionTitle(size: 18, color: Colors.white),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Save movies & TV shows to watch later',
                          style: GoogleFonts.plusJakartaSans(
                            color: Colors.white.withValues(alpha: 0.5),
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return GridView.builder(
                  padding: EdgeInsets.fromLTRB(
                      16, 4, 16, movieScrollClearance(context)),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 165,
                    childAspectRatio: 0.56,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 14,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return TVFocusWrapper(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => item.isTv
                                ? TvShowDetailScreen(tvId: item.id)
                                : MovieDetailScreen(movieId: item.id),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(movieTileRadius),
                      scaleFactor: 1.06,
                      child: PressScale(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(
                                          movieTileRadius),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.08),
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                          movieTileRadius),
                                      child: item.posterUrl.isNotEmpty
                                          ? CachedNetworkImage(
                                              imageUrl: item.posterUrl,
                                              fit: BoxFit.cover,
                                              placeholder: (_, __) => Container(
                                                  color: movieSurface),
                                              errorWidget: (_, __, ___) =>
                                                  Container(
                                                color: movieSurface,
                                                child: Icon(
                                                  item.isTv
                                                      ? Icons.tv_rounded
                                                      : Icons.movie_rounded,
                                                  color: Colors.white24,
                                                  size: 36,
                                                ),
                                              ),
                                            )
                                          : Container(
                                              color: movieSurface,
                                              child: Icon(
                                                item.isTv
                                                    ? Icons.tv_rounded
                                                    : Icons.movie_rounded,
                                                color: Colors.white24,
                                                size: 36,
                                              ),
                                            ),
                                    ),
                                  ),
                                  // Type badge
                                  Positioned(
                                    top: 8,
                                    left: 8,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black
                                            .withValues(alpha: 0.72),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        item.isTv ? 'TV' : 'MOVIE',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: movieAccent,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Remove button
                                  Positioned(
                                    top: 6,
                                    right: 6,
                                    child: GestureDetector(
                                      onTap: () =>
                                          streamService.toggleWatchlist(item),
                                      child: Container(
                                        padding: const EdgeInsets.all(5),
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.72),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.close_rounded,
                                          color: Colors.white,
                                          size: 15,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const _NavItem(this.icon, this.activeIcon, this.label);
}
