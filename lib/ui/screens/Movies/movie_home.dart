import 'package:zuno/ui/utils/brand.dart';
import 'dart:ui' show PointerDeviceKind;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:zuno/ui/widgets/bottom_nav_bar.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';
import 'package:zuno/ui/widgets/zuno_app_drawer.dart';

enum _MoviePage { home, series, movies, tv, search, watchlist }

class MovieHome extends StatefulWidget {
  const MovieHome({super.key});

  static final _scaffoldKey = GlobalKey<ScaffoldState>();

  static Widget detailDock() {
    final home =
        _scaffoldKey.currentContext?.findAncestorStateOfType<_MovieHomeState>();
    if (home == null) return const SizedBox.shrink();
    final route = ModalRoute.of(home.context);
    return home._buildGlassBottomNavBar(onSelect: (page) {
      if (route == null || !route.isActive) return;
      Navigator.of(home.context).popUntil((entry) => entry == route);
      home._openPage(page);
    });
  }

  @override
  State<MovieHome> createState() => _MovieHomeState();
}

class _MovieHomeState extends State<MovieHome> {
  _MoviePage _selected = _MoviePage.home;
  bool _headerHidden = false;

  bool _trackFeed(ScrollUpdateNotification event) {
    if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
    final hide = event.metrics.extentBefore > 48;
    if (hide != _headerHidden) setState(() => _headerHidden = hide);
    return false;
  }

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

  static const _bottomTabs = {
    _MoviePage.home: _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    _MoviePage.movies:
        _NavItem(Icons.movie_outlined, Icons.movie_rounded, 'Movies'),
    _MoviePage.tv:
        _NavItem(Icons.live_tv_outlined, Icons.live_tv_rounded, 'Live TV'),
    _MoviePage.watchlist: _NavItem(
        Icons.bookmark_border_rounded, Icons.bookmark_rounded, 'My List'),
  };

  void _openPage(_MoviePage page) {
    if (_selected == page) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _selected = page;
      _headerHidden = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final showBottomNav = MediaQuery.viewInsetsOf(context).bottom == 0;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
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
      _MoviePage.tv => const LiveTvScreen(key: ValueKey(_MoviePage.tv)),
      _MoviePage.search => const MovieSearchScreen(),
      _MoviePage.watchlist => const _WatchlistView(),
    };

    final hasTopBar =
        _selected != _MoviePage.search && _selected != _MoviePage.watchlist;

    final showHeader = hasTopBar && !(hasArtwork && _headerHidden);
    Widget feed = Padding(
      padding: EdgeInsets.only(
        top: hasArtwork ? 0 : topInset + (hasTopBar ? movieHeaderHeight : 0),
      ),
      child: Builder(
        builder: (context) => MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: hasArtwork
              ? NotificationListener<ScrollUpdateNotification>(
                  onNotification: _trackFeed,
                  child: content,
                )
              : content,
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
          onPrimary: kInk,
          secondary: movieAccentDeep,
          onSecondary: movieInk,
          surface: movieSurface,
        ),
      ),
      child: ZunoSyncDrawerHost(
        drawer: const ZunoAppDrawer(currentMode: 'movies'),
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light
              .copyWith(statusBarColor: Colors.transparent),
          child: Scaffold(
            key: MovieHome._scaffoldKey,
            body: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: reduceMotion ? Duration.zero : Motion.medium,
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
                    duration: reduceMotion ? Duration.zero : Motion.medium,
                    curve: Motion.curve,
                    offset: showHeader ? Offset.zero : const Offset(0, -1),
                    child: AnimatedOpacity(
                      duration: reduceMotion ? Duration.zero : Motion.fast,
                      opacity: showHeader ? 1 : 0,
                      child: IgnorePointer(
                        ignoring: !showHeader,
                        child: _buildMaxHeader(topInset),
                      ),
                    ),
                  ),
                ),
                if (showBottomNav) _buildGlassBottomNavBar(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMaxHeader(double topInset) {
    final title = _selected == _MoviePage.series
        ? 'Series'
        : _bottomTabs[_selected]?.label ?? 'Home';
    return Container(
      padding:
          EdgeInsets.fromLTRB(movieGutter, topInset + 4, movieGutter - 4, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: Row(children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: PopupMenuButton<_MoviePage>(
              tooltip: 'Browse films and series',
              onSelected: _openPage,
              itemBuilder: (_) => const [
                PopupMenuItem(value: _MoviePage.home, child: Text('Home')),
                PopupMenuItem(value: _MoviePage.movies, child: Text('Movies')),
                PopupMenuItem(value: _MoviePage.series, child: Text('Series')),
              ],
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                    child: Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: movieTitle(size: 30)
                            .copyWith(fontWeight: FontWeight.w800))),
                const Icon(Icons.expand_more_rounded, color: Colors.white70),
              ]),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Switch to Music',
          onPressed: _switchToMusic,
          icon: const Icon(Icons.music_note_rounded, color: Colors.white),
        ),
        IconButton.filled(
          tooltip: 'Settings',
          style: IconButton.styleFrom(
              backgroundColor: const Color(0xCC3A5264),
              foregroundColor: Colors.white),
          onPressed: () => SettingsScreen.open(context, isMovies: true),
          icon: const Icon(Icons.person_outline_rounded),
        ),
      ]),
    );
  }

  Widget _buildGlassBottomNavBar({ValueChanged<_MoviePage>? onSelect}) {
    final select = onSelect ?? _openPage;
    final activeTab =
        _selected == _MoviePage.series ? _MoviePage.movies : _selected;
    return Positioned(
      left: 14,
      right: 14,
      bottom: 8,
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SizedBox(
              height: 62,
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: DockGlass(
                        dark: true,
                        child: Material(
                          type: MaterialType.transparency,
                          child: Row(children: [
                            for (final entry in _bottomTabs.entries)
                              Expanded(
                                  child: _GlassNavItem(
                                item: entry.value,
                                selected: activeTab == entry.key,
                                onTap: () => select(entry.key),
                              )),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox.square(
                      dimension: 62,
                      child: DockGlass(
                        dark: true,
                        child: Material(
                          type: MaterialType.transparency,
                          child: IconButton(
                            tooltip: 'Search',
                            onPressed: () => select(_MoviePage.search),
                            color: _selected == _MoviePage.search
                                ? movieAccent
                                : movieInk,
                            icon: const Icon(Icons.search_rounded, size: 29),
                          ),
                        ),
                      ),
                    ),
                  ]),
            ),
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
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ExcludeSemantics(
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : Motion.fast,
              curve: Motion.curve,
              margin: const EdgeInsets.all(4),
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                color: selected ? const Color(0x32FFFFFF) : Colors.transparent,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(selected ? item.activeIcon : item.icon,
                      size: 23, color: selected ? movieAccent : movieInk),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        item.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          color: selected ? movieAccent : movieInk,
                          fontWeight: FontWeight.w600,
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
            Padding(
              padding:
                  const EdgeInsets.fromLTRB(movieGutter, 12, movieGutter, 10),
              child: Obx(() {
                final count = streamService.watchlist.length;
                return Row(
                  children: [
                    Text(
                      'My List',
                      style: movieTitle(size: 26, color: movieInk),
                    ),
                    const SizedBox(width: 10),
                    if (count > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: movieInk.withValues(alpha: 0.10),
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
                              color: movieInk.withValues(alpha: 0.08),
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
                          style: movieSectionTitle(size: 18, color: movieInk),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Save movies & TV shows to watch later',
                          style: GoogleFonts.plusJakartaSans(
                            color: movieInk.withValues(alpha: 0.5),
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return GridView.builder(
                  padding: EdgeInsets.fromLTRB(movieGutter, 4, movieGutter,
                      movieScrollClearance(context)),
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
                                        color: movieInk.withValues(alpha: 0.08),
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
                                                  color: Colors.white38,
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
                                                color: Colors.white38,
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
                                color: movieInk,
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
