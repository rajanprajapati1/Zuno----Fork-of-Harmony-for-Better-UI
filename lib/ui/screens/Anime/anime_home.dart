import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:zuno/models/anime_models.dart';
import 'package:zuno/ui/screens/Anime/anime_detail_screen.dart';
import 'package:zuno/ui/screens/Anime/anime_home_controller.dart';
import 'package:zuno/ui/screens/Anime/anime_player_screen.dart';
import 'package:zuno/ui/screens/Settings/settings_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/media_dock.dart';
import 'package:zuno/ui/widgets/series_showcase.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/movie_shelf.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';
import 'package:zuno/ui/widgets/zuno_app_drawer.dart';

enum _AnimeTab { home, search, library }

class AnimeHome extends StatefulWidget {
  const AnimeHome({super.key});

  @override
  State<AnimeHome> createState() => _AnimeHomeState();
}

class _AnimeHomeState extends State<AnimeHome> {
  late final AnimeHomeController _controller =
      Get.isRegistered<AnimeHomeController>()
          ? Get.find<AnimeHomeController>()
          : Get.put(AnimeHomeController());

  _AnimeTab _selected = _AnimeTab.home;
  bool _headerHidden = false;

  bool _trackFeed(ScrollUpdateNotification event) {
    if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
    final hide = event.metrics.extentBefore > 48;
    if (hide != _headerHidden) setState(() => _headerHidden = hide);
    return false;
  }

  void _openTab(_AnimeTab tab) {
    if (_selected == tab) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _selected = tab;
      _headerHidden = false;
    });
  }

  void _openDetail(AnimeItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AnimeDetailScreen(item: item)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showBottomNav = MediaQuery.viewInsetsOf(context).bottom == 0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final hasArtwork = _selected == _AnimeTab.home;
    final showHeader = hasArtwork && !_headerHidden;

    final content = switch (_selected) {
      _AnimeTab.home => NotificationListener<ScrollUpdateNotification>(
          onNotification: _trackFeed,
          child: _AnimeDiscoverFeed(
            controller: _controller,
            topInset: topInset,
            onOpenDetail: _openDetail,
          ),
        ),
      _AnimeTab.search => _AnimeSearchTab(
          controller: _controller,
          onOpenDetail: _openDetail,
        ),
      _AnimeTab.library => _AnimeLibraryTab(
          controller: _controller,
          onOpenDetail: _openDetail,
        ),
    };

    return Theme(
      data: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: movieBackground,
        colorScheme: ColorScheme.dark(
          primary: animeAccent,
          onPrimary: kInk,
          secondary: SeriesStyle.anime.shadow,
          onSecondary: movieInk,
          surface: movieSurface,
        ),
      ),
      child: ZunoSyncDrawerHost(
        drawer: const ZunoAppDrawer(currentMode: 'anime'),
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light
              .copyWith(statusBarColor: Colors.transparent),
          child: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: reduceMotion ? Duration.zero : Motion.medium,
                  switchInCurve: Motion.curve,
                  switchOutCurve: Curves.easeIn,
                  child: KeyedSubtree(
                    key: ValueKey(_selected),
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: hasArtwork,
                      child: content,
                    ),
                  ),
                ),
                if (hasArtwork)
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
                          child: _buildHeader(topInset),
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

  Widget _buildHeader(double topInset) => SeriesHeader(
        style: SeriesStyle.anime,
        top: topInset,
        settings: () => SettingsScreen.open(context, isMovies: true),
      );

  Widget _buildGlassBottomNavBar() => Positioned(
        bottom: 0,
        left: 0,
        right: 0,
        child: MediaDock(
            dark: true,
            accent: animeAccent,
            selected: _selected.index,
            onSelect: (i) => _openTab(_AnimeTab.values[i]),
            items: const [
              MediaDockItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
              MediaDockItem(
                  Icons.search_outlined, Icons.search_rounded, 'Search'),
              MediaDockItem(Icons.bookmark_border_rounded,
                  Icons.bookmark_rounded, 'Library'),
            ]),
      );
}

class _AnimeDiscoverFeed extends StatelessWidget {
  final AnimeHomeController controller;
  final double topInset;
  final ValueChanged<AnimeItem> onOpenDetail;

  const _AnimeDiscoverFeed({
    required this.controller,
    required this.topInset,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (controller.isLoading.isTrue && controller.homeFeed.value.isEmpty) {
        return const Center(
          child: CircularProgressIndicator(color: animeAccent),
        );
      }

      final feed = controller.homeFeed.value;
      if (feed.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded,
                    color: movieMuted, size: 42),
                const SizedBox(height: 12),
                Text(
                  controller.errorMessage.value ?? 'No anime available yet.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: movieMuted),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () => controller.loadHomeFeed(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                  style: FilledButton.styleFrom(
                    backgroundColor: animeAccent,
                    foregroundColor: kInk,
                  ),
                ),
              ],
            ),
          ),
        );
      }

      final heroItems = [
        feed.trending,
        feed.popular,
        feed.topAiring,
        feed.recentlyUpdated
      ].firstWhere((items) => items.isNotEmpty).take(5);

      return RefreshIndicator(
        color: animeAccent,
        backgroundColor: movieSurface,
        onRefresh: () => controller.loadHomeFeed(showSpinner: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: ClampingScrollPhysics(),
          ),
          padding: EdgeInsets.zero,
          children: [
            SeriesShowcase(style: SeriesStyle.anime, top: topInset, slides: [
              for (final item in heroItems)
                SeriesSlide(
                  title: item.title,
                  poster: item.coverImage,
                  banner: item.bannerImage ?? '',
                  description: item.genres.take(3).join('  ·  '),
                  facts: [
                    if (item.averageScore != null)
                      '★ ${(item.averageScore! / 10).toStringAsFixed(1)}',
                    if (item.seasonYear != null) '${item.seasonYear}',
                    if (item.format?.isNotEmpty == true) item.format!,
                    if (item.episodes != null) '${item.episodes} episodes',
                  ].join('  ·  '),
                  play: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => AnimePlayerScreen(anime: item, episodes: [
                            AnimeEpisode(
                                id: '${item.id}_ep_1',
                                number: 1,
                                title: 'Episode 1')
                          ]))),
                  open: () => onOpenDetail(item),
                  saveButton: Obx(() {
                    final saved = controller.isInWatchlist(item.id);
                    return SeriesButton(
                        saved ? Icons.check_rounded : Icons.add_rounded,
                        saved ? 'Remove from watchlist' : 'Add to watchlist',
                        () => controller.toggleWatchlist(item),
                        color: saved ? animeAccent : Colors.white);
                  }),
                ),
            ]),
            const SizedBox(height: 18),
            if (controller.watchHistory.isNotEmpty)
              _ContinueWatchingShelf(
                entries: controller.watchHistory.take(10).toList(),
                onOpenDetail: onOpenDetail,
              ),
            if (feed.trending.isNotEmpty)
              _AnimeShelf(
                title: 'Trending Now',
                items: feed.trending,
                showRank: true,
                onTapItem: onOpenDetail,
              ),
            if (feed.popular.isNotEmpty)
              _AnimeShelf(
                title: 'Fan Favourites',
                items: feed.popular,
                onTapItem: onOpenDetail,
              ),
            if (feed.topAiring.isNotEmpty)
              _AnimeShelf(
                title: 'On Air',
                items: feed.topAiring,
                onTapItem: onOpenDetail,
              ),
            if (feed.recentlyUpdated.isNotEmpty)
              _AnimeShelf(
                title: 'Recently Updated',
                items: feed.recentlyUpdated,
                onTapItem: onOpenDetail,
              ),
            SizedBox(height: movieScrollClearance(context)),
          ],
        ),
      );
    });
  }
}

class _ContinueWatchingShelf extends StatelessWidget {
  final List<AnimeWatchHistoryEntry> entries;
  final ValueChanged<AnimeItem> onOpenDetail;

  const _ContinueWatchingShelf({
    required this.entries,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: movieGutter, vertical: 4),
          child: Text('Continue Watching', style: movieSectionTitle(size: 20)),
        ),
        SizedBox(
          height: 164,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
                horizontal: movieGutter, vertical: 6),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final img = entry.anime.bannerImage?.isNotEmpty == true
                  ? entry.anime.bannerImage!
                  : entry.anime.coverImage;
              return SizedBox(
                width: 220,
                child: TVFocusWrapper(
                  onTap: () => onOpenDetail(entry.anime),
                  borderRadius: BorderRadius.circular(movieTileRadius),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(movieTileRadius),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (img.isNotEmpty)
                                CachedNetworkImage(
                                  imageUrl: img,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) =>
                                      const ColoredBox(color: movieSurface),
                                )
                              else
                                const ColoredBox(color: movieSurface),
                              const Center(
                                child: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: Colors.black54,
                                  child: Icon(Icons.play_arrow_rounded,
                                      color: Colors.white),
                                ),
                              ),
                              if (entry.progress > 0)
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: LinearProgressIndicator(
                                    value: entry.progress,
                                    minHeight: 3,
                                    backgroundColor: Colors.white24,
                                    color: animeAccent,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        entry.anime.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: movieInk,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'EP ${entry.episodeNumber} · ${entry.isDub ? 'Dub' : 'Sub'}',
                        style: const TextStyle(color: movieMuted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
      ],
    );
  }
}

class _AnimeShelf extends StatelessWidget {
  final String title;
  final List<AnimeItem> items;
  final bool showRank;
  final ValueChanged<AnimeItem> onTapItem;

  const _AnimeShelf({
    required this.title,
    required this.items,
    this.showRank = false,
    required this.onTapItem,
  });

  @override
  Widget build(BuildContext context) {
    return MovieShelf(
        title: title,
        format: showRank
            ? MovieShelfFormat.largePoster
            : MovieShelfFormat.mediumPoster,
        itemCount: items.length,
        itemBuilder: (_, index) => _AnimePosterCard(
            item: items[index],
            rank: showRank ? index + 1 : null,
            onTap: () => onTapItem(items[index])));
  }
}

class _AnimePosterCard extends StatelessWidget {
  final AnimeItem item;
  final int? rank;
  final VoidCallback onTap;

  const _AnimePosterCard({
    required this.item,
    this.rank,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TVFocusWrapper(
      onTap: onTap,
      borderRadius: BorderRadius.circular(movieTileRadius),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(movieTileRadius),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (item.coverImage.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: item.coverImage,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) =>
                          const ColoredBox(color: movieSurface),
                    )
                  else
                    const ColoredBox(color: movieSurface),
                  if (item.averageScore != null)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '★ ${(item.averageScore! / 10).toStringAsFixed(1)}',
                          style: const TextStyle(
                            color: animeAccent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  if (rank != null)
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: animeAccent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '#$rank',
                          style: const TextStyle(
                            color: kInk,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: movieInk,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (item.episodes != null || item.seasonYear != null)
            Text(
              [
                if (item.seasonYear != null) '${item.seasonYear}',
                if (item.episodes != null) '${item.episodes} EP',
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: movieMuted, fontSize: 11),
            ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Search Tab
// -----------------------------------------------------------------------------

class _AnimeSearchTab extends StatefulWidget {
  final AnimeHomeController controller;
  final ValueChanged<AnimeItem> onOpenDetail;

  const _AnimeSearchTab({
    required this.controller,
    required this.onOpenDetail,
  });

  @override
  State<_AnimeSearchTab> createState() => _AnimeSearchTabState();
}

class _AnimeSearchTabState extends State<_AnimeSearchTab> {
  final _textController = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _textController.text = widget.controller.searchQuery.value;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _textController.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    setState(() {});
    _debounce = Timer(
      const Duration(milliseconds: 450),
      () => widget.controller.searchAnime(value),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(movieGutter, 12, movieGutter, 8),
            child: Text('Search Anime', style: movieTitle(size: 26)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(movieGutter, 4, movieGutter, 14),
            child: TextField(
              controller: _textController,
              onChanged: _onChanged,
              onSubmitted: widget.controller.searchAnime,
              textInputAction: TextInputAction.search,
              cursorColor: animeAccent,
              style: const TextStyle(color: movieInk, fontSize: 16),
              decoration: InputDecoration(
                hintText: 'Search anime titles',
                hintStyle: const TextStyle(color: movieMuted),
                filled: true,
                fillColor: const Color(0xff1e1e24),
                prefixIcon: const Icon(Icons.search_rounded, color: movieMuted),
                suffixIcon: _textController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon:
                            const Icon(Icons.close_rounded, color: movieMuted),
                        onPressed: () {
                          _debounce?.cancel();
                          _textController.clear();
                          widget.controller.clearSearch();
                          setState(() {});
                        },
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(32),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (widget.controller.isSearching.isTrue) {
                return const Center(
                  child: CircularProgressIndicator(color: animeAccent),
                );
              }
              if (widget.controller.searchError.value != null) {
                return Center(
                  child: Text(
                    widget.controller.searchError.value!,
                    style: const TextStyle(color: movieMuted),
                  ),
                );
              }
              if (widget.controller.searchQuery.value.isEmpty) {
                return Center(
                  child: Text(
                    'Type to search AniList & MyAnimeList',
                    style: GoogleFonts.plusJakartaSans(
                      color: movieMuted,
                      fontSize: 14,
                    ),
                  ),
                );
              }
              final results = widget.controller.searchResults;
              if (results.isEmpty) {
                return const Center(
                  child: Text(
                    'No anime matched your query.',
                    style: TextStyle(color: movieMuted),
                  ),
                );
              }
              return GridView.builder(
                padding: EdgeInsets.fromLTRB(
                  movieGutter,
                  4,
                  movieGutter,
                  movieScrollClearance(context),
                ),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 155,
                  childAspectRatio: 0.58,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 14,
                ),
                itemCount: results.length,
                itemBuilder: (_, i) => _AnimePosterCard(
                  item: results[i],
                  onTap: () => widget.onOpenDetail(results[i]),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Library (Watchlist & Downloads) Tab
// -----------------------------------------------------------------------------

class _AnimeLibraryTab extends StatefulWidget {
  final AnimeHomeController controller;
  final ValueChanged<AnimeItem> onOpenDetail;

  const _AnimeLibraryTab({
    required this.controller,
    required this.onOpenDetail,
  });

  @override
  State<_AnimeLibraryTab> createState() => _AnimeLibraryTabState();
}

class _AnimeLibraryTabState extends State<_AnimeLibraryTab> {
  int _segment = 0; // 0 = Watchlist, 1 = Downloads

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding:
                const EdgeInsets.fromLTRB(movieGutter, 12, movieGutter, 10),
            child: Row(
              children: [
                Text('Library', style: movieTitle(size: 26)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: movieSurface,
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(color: movieOutline),
                  ),
                  child: Row(
                    children: [
                      _segChip('Watchlist', 0),
                      _segChip('Downloads', 1),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _segment == 0
                ? _buildWatchlist(context)
                : _buildDownloads(context),
          ),
        ],
      ),
    );
  }

  Widget _segChip(String label, int index) {
    final active = _segment == index;
    return GestureDetector(
      onTap: () => setState(() => _segment = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? animeAccent : Colors.transparent,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? kInk : movieMuted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildWatchlist(BuildContext context) {
    return Obx(() {
      final list = widget.controller.watchlist;
      if (list.isEmpty) {
        return const Center(
          child: Text(
            'Your anime watchlist is empty.',
            style: TextStyle(color: movieMuted),
          ),
        );
      }
      return GridView.builder(
        padding: EdgeInsets.fromLTRB(
          movieGutter,
          8,
          movieGutter,
          movieScrollClearance(context),
        ),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 155,
          childAspectRatio: 0.58,
          crossAxisSpacing: 12,
          mainAxisSpacing: 14,
        ),
        itemCount: list.length,
        itemBuilder: (_, i) => _AnimePosterCard(
          item: list[i],
          onTap: () => widget.onOpenDetail(list[i]),
        ),
      );
    });
  }

  Widget _buildDownloads(BuildContext context) {
    return Obx(() {
      final list = widget.controller.sortedDownloads;
      if (list.isEmpty) {
        return const Center(
          child: Text(
            'No downloaded episodes yet.',
            style: TextStyle(color: movieMuted),
          ),
        );
      }
      return ListView.separated(
        padding: EdgeInsets.fromLTRB(
          movieGutter,
          8,
          movieGutter,
          movieScrollClearance(context),
        ),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final task = list[i];
          final isDownloading =
              task.status == AnimeDownloadStatus.downloading ||
                  task.status == AnimeDownloadStatus.queued;
          final isCompleted = task.status == AnimeDownloadStatus.completed &&
              File(task.savePath).existsSync();

          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: movieSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: movieOutline),
            ),
            child: Row(
              children: [
                Icon(
                  isCompleted
                      ? Icons.download_done_rounded
                      : isDownloading
                          ? Icons.downloading_rounded
                          : Icons.error_outline_rounded,
                  color: isCompleted
                      ? animeAccent
                      : isDownloading
                          ? movieInk
                          : Colors.redAccent,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${task.animeTitle} · EP ${task.episodeNumber}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: movieInk,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (isDownloading) ...[
                        LinearProgressIndicator(
                          value: task.totalBytes > 0 ? task.progress : null,
                          backgroundColor: Colors.white12,
                          color: animeAccent,
                          minHeight: 3,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          task.totalBytes > 0
                              ? '${(task.progress * 100).toStringAsFixed(0)}%'
                              : 'Starting...',
                          style:
                              const TextStyle(color: animeAccent, fontSize: 11),
                        ),
                      ] else
                        Text(
                          isCompleted
                              ? 'Ready for offline playback'
                              : (task.error ?? task.status.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isCompleted ? movieMuted : Colors.redAccent,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                if (isCompleted)
                  IconButton(
                    tooltip: 'Play offline',
                    icon: const Icon(Icons.play_circle_fill_rounded,
                        color: animeAccent, size: 28),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AnimePlayerScreen(
                            anime: AnimeItem(
                              id: 0,
                              title: task.animeTitle,
                            ),
                            episodes: [
                              AnimeEpisode(
                                id: task.id,
                                number: task.episodeNumber,
                                title: 'Episode ${task.episodeNumber}',
                              ),
                            ],
                            localFilePath: task.savePath,
                          ),
                        ),
                      );
                    },
                  ),
                if (isDownloading)
                  IconButton(
                    tooltip: 'Cancel',
                    icon: const Icon(Icons.close_rounded, color: movieMuted),
                    onPressed: () => widget.controller.cancelDownload(task.id),
                  )
                else
                  IconButton(
                    tooltip: 'Delete',
                    icon: const Icon(Icons.delete_outline_rounded,
                        color: movieMuted),
                    onPressed: () => widget.controller.removeDownload(task.id),
                  ),
              ],
            ),
          );
        },
      );
    });
  }
}
