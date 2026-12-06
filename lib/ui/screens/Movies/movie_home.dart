import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:zuno/services/iptv_service.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/live_tv_screen.dart';
import 'package:zuno/ui/screens/Movies/movie_detail_screen.dart';
import 'package:zuno/ui/screens/Movies/movie_discover_screen.dart';
import 'package:zuno/ui/screens/Movies/movie_home_controller.dart';
import 'package:zuno/ui/screens/Movies/movie_search_screen.dart';
import 'package:zuno/ui/screens/Movies/tv_show_detail_screen.dart';
import 'package:zuno/ui/screens/Movies/tv_show_discover_screen.dart';
import 'package:zuno/ui/screens/Settings/settings_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class MovieHome extends StatefulWidget {
  const MovieHome({super.key});

  @override
  State<MovieHome> createState() => _MovieHomeState();
}

class _MovieHomeState extends State<MovieHome> {
  int _selectedIndex = 0;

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

  final _contentPages = const [
    MovieDiscoverScreen(),
    TvShowDiscoverScreen(),
    LiveTvScreen(),
    MovieSearchScreen(),
    _WatchlistView(),
  ];

  static const _mobileNavItems = [
    _NavItem(Icons.movie_outlined, Icons.movie_rounded, 'Movies'),
    _NavItem(Icons.tv_outlined, Icons.tv_rounded, 'TV Shows'),
    _NavItem(Icons.live_tv_outlined, Icons.live_tv_rounded, 'Live TV'),
    _NavItem(Icons.search_outlined, Icons.search_rounded, 'Search'),
    _NavItem(Icons.bookmark_border_rounded, Icons.bookmark_rounded, 'Watchlist'),
  ];

  static const _sidebarItems = [
    _NavItem(Icons.movie_outlined, Icons.movie_rounded, 'Movies'),
    _NavItem(Icons.tv_outlined, Icons.tv_rounded, 'TV Shows'),
    _NavItem(Icons.live_tv_outlined, Icons.live_tv_rounded, 'Live TV'),
    _NavItem(Icons.search_outlined, Icons.search_rounded, 'Search'),
    _NavItem(Icons.bookmark_border_rounded, Icons.bookmark_rounded, 'Watchlist'),
    _NavItem(Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
  ];

  void _onNavTap(int i) {
    if (i == 5) {
      _openSettingsSheet();
      return;
    }
    setState(() => _selectedIndex = i);
  }

  void _openSettingsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, controller) => Container(
          decoration: const BoxDecoration(
            color: kSheetSurface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Expanded(
                child: SettingsScreen(isBottomNavActive: true),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWideScreen = MediaQuery.of(context).size.width > 800;

    return Theme(
      data: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0E0B0B),
        colorScheme: const ColorScheme.dark(
          primary: kAccent,
          secondary: kAccentDeep,
          surface: kSheetSurface,
        ),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF0E0B0B),
        extendBody: !isWideScreen,
        body: isWideScreen
            ? Row(
                children: [
                  _buildModernSidebar(context),
                  Expanded(child: _contentPages[_selectedIndex]),
                ],
              )
            : Stack(
                children: [
                  _contentPages[_selectedIndex],
                  // Compact top-right quick actions for Music switcher & Settings on mobile
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 8,
                    right: 14,
                    child: _buildMobileTopActions(),
                  ),
                ],
              ),
        bottomNavigationBar: isWideScreen ? null : _buildGlassBottomNavBar(),
      ),
    );
  }

  Widget _buildMobileTopActions() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(100),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.14),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _TopIconButton(
                icon: Icons.music_note_rounded,
                tooltip: 'Switch to Music',
                onTap: _switchToMusic,
              ),
              const SizedBox(width: 2),
              _TopIconButton(
                icon: Icons.settings_rounded,
                tooltip: 'Settings',
                onTap: _openSettingsSheet,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGlassBottomNavBar() {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          height: 54 + bottomInset,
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
              for (var i = 0; i < _mobileNavItems.length; i++)
                Expanded(
                  child: _GlassNavItem(
                    item: _mobileNavItems[i],
                    selected: _selectedIndex == i,
                    onTap: () => _onNavTap(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModernSidebar(BuildContext context) {
    return Container(
      width: 200,
      height: double.infinity,
      margin: const EdgeInsets.only(top: 8, bottom: 8, right: 4),
      decoration: const BoxDecoration(
        color: Color(0xFF0F0F0F),
        borderRadius: BorderRadius.only(
          topRight: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              children: [
                Image.asset('assets/logo.png', width: 32, height: 32),
                const SizedBox(width: 10),
                Text(
                  'Zuno',
                  style: headerFont(size: 24, color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < _sidebarItems.length; i++)
                    _buildSidebarItem(_sidebarItems[i], i),
                ],
              ),
            ),
          ),
          // Switch to Music
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            child: TVFocusWrapper(
              onTap: _switchToMusic,
              borderRadius: BorderRadius.circular(100),
              child: PressScale(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.music_note_rounded,
                          color: kAccent, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        'Switch to Music',
                        style: GoogleFonts.plusJakartaSans(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: TextButton.icon(
              onPressed: SessionGuard.confirmLogout,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white.withValues(alpha: 0.55),
              ),
              icon: const Icon(Icons.logout_rounded, size: 17),
              label: Text(
                'Log out',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildSidebarItem(_NavItem item, int index) {
    final isSelected = _selectedIndex == index;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: TVFocusWrapper(
        onTap: () => _onNavTap(index),
        borderRadius: BorderRadius.circular(100),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(100),
            color: isSelected
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.transparent,
          ),
          child: Row(
            children: [
              Icon(
                isSelected ? item.activeIcon : item.icon,
                color: isSelected ? kAccent : Colors.grey[500],
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                item.label,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                  color: isSelected ? Colors.white : Colors.grey[500],
                  letterSpacing: -0.3,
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

class _TopIconButton extends StatelessWidget {
  const _TopIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TVFocusWrapper(
      onTap: onTap,
      borderRadius: BorderRadius.circular(100),
      child: Tooltip(
        message: tooltip,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, color: Colors.white, size: 20),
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
    return InkResponse(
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
                ? RadialGradient(
                    colors: [
                      kAccent.withValues(alpha: 0.28),
                      kAccent.withValues(alpha: 0.0),
                    ],
                  )
                : null,
          ),
          child: Center(
            child: AnimatedScale(
              duration: const Duration(milliseconds: 250),
              scale: selected ? 1.08 : 1.0,
              child: Icon(
                selected ? item.activeIcon : item.icon,
                size: 24,
                color: selected
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.45),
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
      backgroundColor: const Color(0xFF0E0B0B),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Text(
                'Watchlist',
                style: headerFont(size: 36, color: Colors.white),
              ),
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
                            color: kSheetSurface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                          child: Icon(
                            Icons.bookmark_border_rounded,
                            color: kAccent.withValues(alpha: 0.85),
                            size: 44,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Your watchlist is empty',
                          style: sectionFont(size: 18, color: Colors.white),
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
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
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
                      borderRadius: BorderRadius.circular(14),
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
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.08),
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: item.posterUrl.isNotEmpty
                                          ? CachedNetworkImage(
                                              imageUrl: item.posterUrl,
                                              fit: BoxFit.cover,
                                              placeholder: (_, __) => Container(
                                                  color: kSheetSurface),
                                              errorWidget: (_, __, ___) =>
                                                  Container(
                                                color: kSheetSurface,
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
                                              color: kSheetSurface,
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
                                        color:
                                            Colors.black.withValues(alpha: 0.72),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        item.isTv ? 'TV' : 'MOVIE',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: kAccent,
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
