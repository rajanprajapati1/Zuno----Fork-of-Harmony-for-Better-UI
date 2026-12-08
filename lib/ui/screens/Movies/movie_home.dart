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
import 'package:zuno/ui/widgets/made_by_refresh.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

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

  static const _browseTabs = {
    _MoviePage.home: _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    _MoviePage.series: _NavItem(
      Icons.video_library_outlined,
      Icons.video_library_rounded,
      'Series',
    ),
    _MoviePage.movies:
        _NavItem(Icons.movie_outlined, Icons.movie_rounded, 'Movies'),
    _MoviePage.sport: _NavItem(
        Icons.sports_soccer_outlined, Icons.sports_soccer_rounded, 'Sport'),
    _MoviePage.tv:
        _NavItem(Icons.live_tv_outlined, Icons.live_tv_rounded, 'TV'),
    _MoviePage.watchlist: _NavItem(
      Icons.bookmark_border_rounded,
      Icons.bookmark_rounded,
      'Watchlist',
    ),
  };

  static const _searchItem =
      _NavItem(Icons.search_outlined, Icons.search_rounded, 'Search');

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

    Widget feed = Padding(
      padding: EdgeInsets.only(top: hasArtwork ? 0 : topInset),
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
      feed = MadeByRefresh(
        isMovies: true,
        onSwitch: _switchToMusic,
        onSettings: () => SettingsScreen.open(context, isMovies: true),
        child: ScrollConfiguration(
          behavior: scrollBehavior.copyWith(
            dragDevices: {
              ...scrollBehavior.dragDevices,
              PointerDeviceKind.mouse
            },
          ),
          child: feed,
        ),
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
      child: Scaffold(
        extendBody: showBottomNav,
        body: feed,
        bottomNavigationBar: showBottomNav ? _buildGlassBottomNavBar() : null,
      ),
    );
  }

  Widget _buildGlassBottomNavBar() {
    final compact = MediaQuery.sizeOf(context).width < 360;
    return SafeArea(
      top: false,
      minimum: EdgeInsets.fromLTRB(compact ? 4 : 12, 6, compact ? 4 : 12, 12),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 530),
          child: Row(
            children: [
              Expanded(
                child: _GlassCapsule(
                  child: Row(
                    children: [
                      for (final entry in _browseTabs.entries)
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
              SizedBox(width: compact ? 4 : 8),
              _GlassCapsule(
                child: SizedBox(
                  width: compact ? 44 : 52,
                  child: _GlassNavItem(
                    item: _searchItem,
                    selected: _selected == _MoviePage.search,
                    onTap: () => _openPage(_MoviePage.search),
                  ),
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

class _GlassCapsule extends StatelessWidget {
  const _GlassCapsule({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(40);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
              color: Colors.black45, blurRadius: 20, offset: Offset(0, 6)),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0x99404040), Color(0xE0161616)],
              ),
              border: Border.all(color: const Color(0x55FFFFFF)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: child,
            ),
          ),
        ),
      ),
    );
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
    final radius = BorderRadius.circular(30);
    return Semantics(
      label: item.label,
      selected: selected,
      button: true,
      child: Tooltip(
        message: item.label,
        excludeFromSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            focusColor: const Color(0x44FFFFFF),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              height: 50,
              decoration: BoxDecoration(
                borderRadius: radius,
                color: selected ? const Color(0x30FFFFFF) : Colors.transparent,
                border: Border.all(
                  color:
                      selected ? const Color(0x38FFFFFF) : Colors.transparent,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selected ? item.activeIcon : item.icon,
                    size: 21,
                    color: selected ? movieAccent : movieMuted,
                  ),
                  const SizedBox(height: 3),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: SizedBox(
                      height: 13,
                      child: FittedBox(
                        child: ExcludeSemantics(
                          child: Text(
                            item.label,
                            style: TextStyle(
                              color: selected ? movieAccent : movieMuted,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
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
