import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:zuno/models/media_Item_builder.dart';
import 'package:zuno/ui/widgets/image_widget.dart';
import 'package:zuno/ui/widgets/now_playing_overlay.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/zuno_app_drawer.dart';
import 'package:zuno/ui/widgets/music_release_carousel.dart';

import '../Search/components/desktop_search_bar.dart';
import 'package:zuno/ui/screens/Search/search_screen_controller.dart';
import 'package:zuno/ui/widgets/animated_screen_transition.dart';
import '../Library/library_combined.dart';
import '../../widgets/modern_side_nav_bar.dart';
import '../Library/library.dart';
import '../Search/search_screen.dart';
import '../Settings/settings_screen_controller.dart';
import 'package:zuno/ui/player/player_controller.dart';
import 'package:zuno/ui/widgets/create_playlist_dialog.dart';
import '../../navigator.dart';
import '../../widgets/content_list_widget.dart';
import '../../widgets/quickpickswidget.dart';
import '../../widgets/shimmer_widgets/home_shimmer.dart';
import 'home_screen_controller.dart';
import '../Playlist/favourites_screen.dart';
import '../Library/library_controller.dart';
import 'package:zuno/models/quick_picks.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    final PlayerController playerController = Get.find<PlayerController>();
    final HomeScreenController homeScreenController =
        Get.find<HomeScreenController>();
    final SettingsScreenController settingsScreenController =
        Get.find<SettingsScreenController>();

    return ZunoSyncDrawerHost(
        drawer: ZunoAppDrawer(
          currentMode: 'music',
          onExplore: () => Get.toNamed(
            ScreenNavigationSetup.exploreScreen,
            id: ScreenNavigationSetup.id,
            arguments: 0,
          ),
        ),
        child: Scaffold(
        floatingActionButton: Obx(
          () => ((homeScreenController.tabIndex.value == 0 &&
                          !GetPlatform.isDesktop) ||
                      homeScreenController.tabIndex.value == 2) &&
                  settingsScreenController.isBottomNavBarEnabled.isFalse
              ? Obx(
                  () => Padding(
                    padding: EdgeInsets.only(
                        bottom: playerController.playerPanelMinHeight.value >
                                Get.mediaQuery.padding.bottom
                            ? playerController.playerPanelMinHeight.value -
                                Get.mediaQuery.padding.bottom
                            : playerController.playerPanelMinHeight.value),
                    child: SizedBox(
                      height: 60,
                      width: 60,
                      child: FittedBox(
                        child: FloatingActionButton(
                            focusElevation: 0,
                            shape: const RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.all(Radius.circular(14))),
                            elevation: 0,
                            onPressed: () async {
                              if (homeScreenController.tabIndex.value == 2) {
                                showDialog(
                                    context: context,
                                    builder: (context) =>
                                        const CreateNRenamePlaylistPopup());
                              } else {
                                Get.toNamed(ScreenNavigationSetup.searchScreen,
                                    id: ScreenNavigationSetup.id);
                              }
                              // file:///data/user/0/com.example.Zuno/cache/libCachedImageData/
                              //file:///data/user/0/com.example.Zuno/cache/just_audio_cache/
                            },
                            child: Icon(homeScreenController.tabIndex.value == 2
                                ? Icons.add
                                : Icons.search)),
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        body: Obx(() {
          final body = Stack(
            children: [
              Row(
                children: <Widget>[
                  // create a navigation rail
                  settingsScreenController.isBottomNavBarEnabled.isFalse
                      ? const ModernSideNavBar()
                      : const SizedBox(
                          width: 0,
                        ),
                  //const VerticalDivider(thickness: 1, width: 2),
                  Expanded(
                    child: _TabSwipe(
                        enabled: settingsScreenController
                            .isBottomNavBarEnabled.isTrue,
                        child: Obx(() => AnimatedScreenTransition(
                            enabled: settingsScreenController
                                .isTransitionAnimationDisabled.isFalse,
                            resverse:
                                homeScreenController.reverseAnimationtransiton,
                            horizontalTransition: settingsScreenController
                                .isBottomNavBarEnabled.isTrue,
                            child: Center(
                              key: ValueKey<int>(
                                  homeScreenController.tabIndex.value),
                              child: const Body(),
                            )))),
                  ),
                ],
              ),
            ],
          );
          if (homeScreenController.tabIndex.value != 0) {
            return body;
          }
          final scrollBehavior = ScrollConfiguration.of(context);
          return ScrollConfiguration(
            behavior: scrollBehavior.copyWith(dragDevices: {
              ...scrollBehavior.dragDevices,
              PointerDeviceKind.mouse,
            }),
            child: body,
          );
        })));
  }
}

class Body extends StatelessWidget {
  const Body({
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final homeScreenController = Get.find<HomeScreenController>();
    final settingsScreenController = Get.find<SettingsScreenController>();
    final size = MediaQuery.of(context).size;
    final topPadding = GetPlatform.isDesktop
        ? 85.0
        : context.isLandscape
            ? 50.0
            : size.height < 750
                ? 80.0
                : 85.0;

    Widget content;
    final tab = homeScreenController.tabIndex.value;
    if (tab == 0) {
      return _buildHomeTab(context, homeScreenController, topPadding);
    } else if (settingsScreenController.isBottomNavBarEnabled.isTrue) {
      // Bottom tabs: Home, Search, Library, Favourites
      content = switch (tab) {
        1 => const SearchScreen(),
        2 => const CombinedLibrary(),
        3 => const FavouritesScreen(),
        _ => Center(child: Text("$tab")),
      };
    } else if (homeScreenController.tabIndex.value == 1) {
      content = const SongsLibraryWidget();
    } else if (homeScreenController.tabIndex.value == 2) {
      content = const PlaylistNAlbumLibraryWidget(isAlbumContent: false);
    } else if (homeScreenController.tabIndex.value == 3) {
      content = const PlaylistNAlbumLibraryWidget();
    } else if (homeScreenController.tabIndex.value == 4) {
      content = const LibraryArtistWidget();
    } else {
      content = Center(
        child: Text("${homeScreenController.tabIndex.value}"),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 10),
      child: content,
    );
  }

  Widget _buildHomeTab(BuildContext context,
      HomeScreenController homeScreenController, double topPadding) {
    return Stack(
      children: [
        GestureDetector(
          onTap: () {
            // for Desktop search bar
            if (GetPlatform.isDesktop) {
              final sscontroller = Get.find<SearchScreenController>();
              if (sscontroller.focusNode.hasFocus) {
                sscontroller.focusNode.unfocus();
              }
            }
          },
          child: Obx(
            () => homeScreenController.networkError.isTrue
                ? SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(
                        parent: ClampingScrollPhysics()),
                    child: SizedBox(
                      height: MediaQuery.of(context).size.height - 180,
                      child: Column(
                        children: [
                          Expanded(
                            child: Center(
                              child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      "networkError1".tr,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(
                                      height: 10,
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 15, vertical: 10),
                                      decoration: BoxDecoration(
                                          color: Theme.of(context)
                                              .textTheme
                                              .titleLarge!
                                              .color,
                                          borderRadius:
                                              BorderRadius.circular(10)),
                                      child: InkWell(
                                        onTap: () {
                                          homeScreenController
                                              .loadContentFromNetwork();
                                        },
                                        child: Text(
                                          "retry".tr,
                                          style: TextStyle(
                                              color: Theme.of(context)
                                                  .canvasColor),
                                        ),
                                      ),
                                    ),
                                  ]),
                            ),
                          )
                        ],
                      ),
                    ),
                  )
                : Obx(() {
                    // dispose all detachached scroll controllers
                    homeScreenController.disposeDetachedScrollControllers();
                    final trendingSongs =
                        homeScreenController.featuredTrendingSongs;
                    final releases = homeScreenController.featuredReleases;
                    final hasCarousel =
                        homeScreenController.isContentFetched.value &&
                            (trendingSongs.isNotEmpty || releases.isNotEmpty);
                    final topInset = GetPlatform.isDesktop
                        ? topPadding
                        : MediaQuery.paddingOf(context).top;
                    final items = homeScreenController.isContentFetched.value
                        ? [
                            if (trendingSongs.isNotEmpty || releases.isNotEmpty)
                              MusicReleaseCarousel(
                                key: ValueKey(trendingSongs.isNotEmpty
                                    ? 'songs_${trendingSongs.length}_${trendingSongs.first.id}'
                                    : 'albums_${releases.length}'),
                                topInset: topInset,
                                songs: trendingSongs,
                                onPlaySong: (song) =>
                                    Get.find<PlayerController>()
                                        .pushSongToQueue(song),
                                albums: releases,
                                onOpen: (album) => Get.toNamed(
                                  ScreenNavigationSetup.albumScreen,
                                  id: ScreenNavigationSetup.id,
                                  arguments: [album, album.browseId],
                                ),
                              ),
                            const _ExploreShortcutRow(),
                            if (!GetPlatform.isDesktop) const _RecentlyPlayed(),
                            Obx(() {
                              final scrollController = ScrollController();
                              homeScreenController.contentScrollControllers
                                  .add(scrollController);
                              return QuickPicksWidget(
                                  content:
                                      homeScreenController.quickPicks.value,
                                  scrollController: scrollController);
                            }),
                            // Added: Your Favorites section from library
                            Obx(() {
                              final libSongsController =
                                  Get.find<LibrarySongsController>();
                              if (libSongsController.librarySongsList.isEmpty)
                                return const SizedBox.shrink();

                              final favSongs = libSongsController
                                  .librarySongsList
                                  .where((s) => s.extras?['isFavorite'] == true)
                                  .toList();

                              if (favSongs.isEmpty)
                                return const SizedBox.shrink();

                              final scrollController = ScrollController();
                              homeScreenController.contentScrollControllers
                                  .add(scrollController);

                              return QuickPicksWidget(
                                content: QuickPicks(
                                  favSongs.length > 20
                                      ? favSongs.sublist(0, 20)
                                      : favSongs,
                                  title: "Your Favorites",
                                ),
                                scrollController: scrollController,
                              );
                            }),
                            ...getWidgetList(homeScreenController.middleContent,
                                homeScreenController),
                            ...getWidgetList(homeScreenController.fixedContent,
                                homeScreenController)
                          ]
                        : [const HomeShimmer()];
                    return ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(
                          parent: ClampingScrollPhysics()),
                      padding: EdgeInsets.only(
                          bottom: 200,
                          top: hasCarousel
                              ? 0
                              : (GetPlatform.isDesktop
                                  ? topPadding
                                  : MediaQuery.of(context).padding.top + 4)),
                      itemCount: items.length,
                      // sections fade/slide in, staggered from the top
                      itemBuilder: (context, index) {
                        final item = items[index];
                        if (item is MusicReleaseCarousel) return item;
                        return Padding(
                          padding: const EdgeInsets.only(left: 20, right: 10),
                          child: item.appear(index: index),
                        );
                      },
                    );
                  }),
          ),
        ),
        if (GetPlatform.isDesktop)
          Align(
            alignment: Alignment.topCenter,
            child: LayoutBuilder(builder: (context, constraints) {
              return SizedBox(
                width: constraints.maxWidth > 800
                    ? 800
                    : (constraints.maxWidth - 40).clamp(0.0, 800.0),
                child: const Padding(
                    padding: EdgeInsets.only(top: 15.0),
                    child: DesktopSearchBar()),
              );
            }),
          )
      ],
    );
  }

  List<Widget> getWidgetList(
      dynamic list, HomeScreenController homeScreenController) {
    return list
        .map((content) {
          final scrollController = ScrollController();
          homeScreenController.contentScrollControllers.add(scrollController);
          return ContentListWidget(
              content: content, scrollController: scrollController);
        })
        .whereType<Widget>()
        .toList();
  }
}

class _ExploreShortcutRow extends StatelessWidget {
  const _ExploreShortcutRow();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 14),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _ShortcutPill(
              icon: Icons.explore_rounded,
              label: 'Browse releases',
              onTap: () => Get.toNamed(
                ScreenNavigationSetup.exploreScreen,
                id: ScreenNavigationSetup.id,
                arguments: 0,
              ),
            ),
            const SizedBox(width: 8),
            _ShortcutPill(
              icon: Icons.trending_up_rounded,
              label: 'Charts',
              onTap: () => Get.toNamed(
                ScreenNavigationSetup.exploreScreen,
                id: ScreenNavigationSetup.id,
                arguments: 1,
              ),
            ),
            const SizedBox(width: 8),
            _ShortcutPill(
              icon: Icons.palette_rounded,
              label: 'Moods & Genres',
              onTap: () => Get.toNamed(
                ScreenNavigationSetup.exploreScreen,
                id: ScreenNavigationSetup.id,
                arguments: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutPill extends StatelessWidget {
  const _ShortcutPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: kAccent),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// Swipe left/right on a tab page to move to the next/previous bottom-nav
/// tab. Horizontal scrollers inside (carousels, swipeable rows) win the
/// gesture first, so they keep working.
class _TabSwipe extends StatefulWidget {
  const _TabSwipe({required this.enabled, required this.child});
  final bool enabled;
  final Widget child;

  @override
  State<_TabSwipe> createState() => _TabSwipeState();
}

class _TabSwipeState extends State<_TabSwipe> {
  static const _tabCount = 4;
  double _dx = 0;

  void _end(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final dx = _dx;
    _dx = 0;
    // needs either a flick or a clear drag distance
    if (v.abs() < 350 && dx.abs() < 90) return;
    final c = Get.find<HomeScreenController>();
    final next = c.tabIndex.value + ((v != 0 ? v : dx) < 0 ? 1 : -1);
    if (next < 0 || next >= _tabCount) return;
    HapticFeedback.selectionClick();
    c.onBottonBarTabSelected(next);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || GetPlatform.isDesktop) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _dx = 0,
      onHorizontalDragUpdate: (d) => _dx += d.delta.dx,
      onHorizontalDragEnd: _end,
      child: widget.child,
    );
  }
}

/// "Recently played" row of square covers, read from the LIBRP history box.
class _RecentlyPlayed extends StatelessWidget {
  const _RecentlyPlayed();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Box>(
      future: Hive.openBox("LIBRP"),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        return ValueListenableBuilder(
          valueListenable: snap.data!.listenable(),
          builder: (context, Box box, _) {
            final songs = box.values
                .map((e) => MediaItemBuilder.fromJson(e))
                .toList()
                .reversed
                .take(15)
                .toList();
            if (songs.isEmpty) return const SizedBox.shrink();
            final playerController = Get.find<PlayerController>();
            final textColor =
                Theme.of(context).textTheme.titleLarge?.color ?? Colors.white;
            return Padding(
              padding: const EdgeInsets.only(bottom: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 12),
                    child: Text('Recently played',
                        style: sectionFont(color: textColor)),
                  ),
                  SizedBox(
                    height: 132,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(left: 2, right: 10),
                      itemCount: songs.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, i) => PressScale(
                          child: InkWell(
                        onTap: () => playerController.pushSongToQueue(songs[i]),
                        child: SizedBox(
                          width: 100,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Stack(children: [
                                ImageWidget(song: songs[i], size: 100),
                                NowPlayingOverlay(
                                    songId: songs[i].id, size: 100),
                              ]),
                              const SizedBox(height: 7),
                              Text(songs[i].title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: textColor.withValues(alpha: 0.75),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ),
                      )),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
