import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:zuno/models/kdrama_models.dart';
import 'package:zuno/ui/screens/KDrama/kdrama_detail_screen.dart';
import 'package:zuno/ui/screens/KDrama/kdrama_home_controller.dart';
import 'package:zuno/ui/screens/KDrama/kdrama_player_screen.dart';
import 'package:zuno/ui/screens/Settings/settings_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/media_dock.dart';
import 'package:zuno/ui/widgets/series_showcase.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_shelf.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/zuno_app_drawer.dart';

enum _KdramaTab { home, search, myList }

class KdramaHome extends StatefulWidget {
  const KdramaHome({super.key});

  @override
  State<KdramaHome> createState() => _KdramaHomeState();
}

class _KdramaHomeState extends State<KdramaHome> {
  late final KdramaHomeController _controller =
      Get.isRegistered<KdramaHomeController>()
          ? Get.find<KdramaHomeController>()
          : Get.put(KdramaHomeController());

  _KdramaTab _selected = _KdramaTab.home;
  bool _headerHidden = false;

  bool _trackFeed(ScrollUpdateNotification event) {
    if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
    final hide = event.metrics.extentBefore > 48;
    if (hide != _headerHidden) setState(() => _headerHidden = hide);
    return false;
  }

  void _selectTab(_KdramaTab tab) {
    if (_selected == tab) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _selected = tab;
      _headerHidden = false;
    });
  }

  void _openDetail(KdramaItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => KdramaDetailScreen(item: item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showBottomNav = MediaQuery.viewInsetsOf(context).bottom == 0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final hasTopBar = _selected == _KdramaTab.home;
    final showHeader = hasTopBar && !_headerHidden;

    final body = switch (_selected) {
      _KdramaTab.home => NotificationListener<ScrollUpdateNotification>(
          onNotification: _trackFeed,
          child: _KdramaDiscoverView(
            controller: _controller,
            topInset: topInset,
            onOpenDetail: _openDetail,
          ),
        ),
      _KdramaTab.search => _KdramaSearchView(
          controller: _controller,
          topInset: topInset,
          onOpenDetail: _openDetail,
        ),
      _KdramaTab.myList => _KdramaMyListView(
          controller: _controller,
          topInset: topInset,
          onOpenDetail: _openDetail,
        ),
    };

    return Theme(
      data: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: movieBackground,
        colorScheme: ColorScheme.dark(
          primary: dramaAccent,
          onPrimary: kInk,
          secondary: SeriesStyle.drama.shadow,
          onSecondary: movieInk,
          surface: movieSurface,
        ),
      ),
      child: ZunoSyncDrawerHost(
        drawer: const ZunoAppDrawer(currentMode: 'kdrama'),
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light
              .copyWith(statusBarColor: Colors.transparent),
          child: Scaffold(
            backgroundColor: movieBackground,
            body: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: reduceMotion ? Duration.zero : Motion.medium,
                  child: KeyedSubtree(
                    key: ValueKey(_selected),
                    child: body,
                  ),
                ),
                if (hasTopBar)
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
        style: SeriesStyle.drama,
        search: () => _selectTab(_KdramaTab.search),
        top: topInset,
        settings: () => SettingsScreen.open(context, isMovies: true),
      );

  Widget _buildGlassBottomNavBar() => Positioned(
        bottom: 0,
        left: 0,
        right: 0,
        child: MediaDock(
            dark: true,
            accent: dramaAccent,
            selected: _selected.index,
            onSelect: (i) => _selectTab(_KdramaTab.values[i]),
            items: const [
              MediaDockItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
              MediaDockItem(
                  Icons.search_outlined, Icons.search_rounded, 'Search'),
              MediaDockItem(Icons.bookmark_border_rounded,
                  Icons.bookmark_rounded, 'My List'),
            ]),
      );
}

class _KdramaDiscoverView extends StatelessWidget {
  final KdramaHomeController controller;
  final double topInset;
  final ValueChanged<KdramaItem> onOpenDetail;

  const _KdramaDiscoverView({
    required this.controller,
    required this.topInset,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (controller.isLoading.isTrue && controller.feed.value.isEmpty) {
        return const Center(
          child: CircularProgressIndicator(color: dramaAccent),
        );
      }

      final feed = controller.feed.value;
      if (feed.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.tv_off_rounded, color: movieMuted, size: 46),
                const SizedBox(height: 12),
                Text(
                  controller.errorMessage.value ?? 'No K-Dramas found.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: movieMuted, fontSize: 14),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () => controller.loadHomeFeed(forceRefresh: true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: dramaAccent,
                    foregroundColor: Colors.black,
                  ),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      }

      final heroItems = [
        feed.trending,
        feed.popular,
        feed.currentlyAiring,
        feed.topRated
      ].firstWhere((items) => items.isNotEmpty).take(5);

      return RefreshIndicator(
        color: dramaAccent,
        backgroundColor: movieSurface,
        onRefresh: () => controller.loadHomeFeed(forceRefresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: ClampingScrollPhysics(),
          ),
          padding: EdgeInsets.zero,
          children: [
            SeriesShowcase(style: SeriesStyle.drama, top: topInset, slides: [
              for (final item in heroItems)
                SeriesSlide(
                  title: item.title,
                  poster: item.posterUrl,
                  banner: item.backdropUrl,
                  description: item.originalTitle == item.title
                      ? null
                      : item.originalTitle,
                  facts: [
                    if (item.voteAverage > 0) '★ ${item.ratingText}',
                    if (item.year.isNotEmpty) item.year,
                    if (item.originalLanguage.isNotEmpty)
                      item.originalLanguage.toUpperCase(),
                  ].join('  ·  '),
                  open: () => onOpenDetail(item),
                  saveButton: Obx(() {
                    final saved = controller.isInWatchlist(item.id);
                    return SeriesButton(
                        saved ? Icons.check_rounded : Icons.add_rounded,
                        saved ? 'Remove from watchlist' : 'Add to watchlist',
                        () => controller.toggleWatchlist(item),
                        color: saved ? dramaAccent : Colors.white);
                  }),
                ),
            ]),
            const SizedBox(height: 18),
            if (controller.history.isNotEmpty)
              _buildContinueWatchingRail(context),
            if (feed.trending.isNotEmpty)
              _buildShelf(
                title: 'Trending Now',
                items: feed.trending,
                format: MovieShelfFormat.largePoster,
                showRank: true,
              ),
            if (feed.popular.isNotEmpty)
              _buildShelf(
                title: 'Across Asia',
                items: feed.popular,
                format: MovieShelfFormat.mediumPoster,
                showLanguageBadge: true,
              ),
            if (feed.currentlyAiring.isNotEmpty)
              _buildShelf(
                title: 'Currently Airing',
                items: feed.currentlyAiring,
                format: MovieShelfFormat.mediumPoster,
              ),
            if (feed.topRated.isNotEmpty)
              _buildShelf(
                title: 'Top Rated',
                items: feed.topRated,
                format: MovieShelfFormat.compactPoster,
              ),
            SizedBox(height: movieScrollClearance(context)),
          ],
        ),
      );
    });
  }

  Widget _buildContinueWatchingRail(BuildContext context) {
    final entries = controller.history;
    return MovieShelf(
      title: 'Continue Watching',
      format: MovieShelfFormat.landscape,
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final art = entry.item.backdropUrl.isNotEmpty
            ? entry.item.backdropUrl
            : entry.item.posterUrl;
        return GestureDetector(
          onTap: () => onOpenDetail(entry.item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(movieTileRadius),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (art.isNotEmpty)
                        CachedNetworkImage(
                          imageUrl: art,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) =>
                              Container(color: movieSurface),
                        )
                      else
                        Container(color: movieSurface),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Colors.black87],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 10,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: dramaAccent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'S${entry.season} · E${entry.episode}',
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 10.5,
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
                entry.item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: movieInk,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildShelf({
    required String title,
    required List<KdramaItem> items,
    required MovieShelfFormat format,
    bool showRank = false,
    bool showLanguageBadge = false,
  }) {
    return MovieShelf(
      title: title,
      format: format,
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return _KdramaPosterCard(
          item: item,
          rank: showRank ? index + 1 : null,
          showLanguageBadge: showLanguageBadge,
          onTap: () => onOpenDetail(item),
        );
      },
    );
  }
}

class _KdramaPosterCard extends StatelessWidget {
  final KdramaItem item;
  final int? rank;
  final bool showLanguageBadge;
  final VoidCallback onTap;

  const _KdramaPosterCard({
    required this.item,
    this.rank,
    this.showLanguageBadge = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(movieTileRadius);
    final poster = item.posterUrl;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: radius,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (poster.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: poster,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(color: movieSurface),
                      errorWidget: (_, __, ___) =>
                          Container(color: movieSurface),
                    )
                  else
                    Container(
                      color: movieSurface,
                      child: const Icon(Icons.tv_rounded, color: movieMuted),
                    ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: movieOutline),
                      borderRadius: radius,
                    ),
                  ),
                  if (rank != null)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: movieOutline),
                        ),
                        child: Text(
                          '#$rank',
                          style: const TextStyle(
                            color: dramaAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  if (showLanguageBadge)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          item.originalLanguage.toUpperCase(),
                          style: const TextStyle(
                            color: movieInk,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  if (item.voteAverage > 0)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '★ ${item.ratingText}',
                          style: const TextStyle(
                            color: dramaAccent,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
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
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (item.year.isNotEmpty)
            Text(
              item.year,
              maxLines: 1,
              style: const TextStyle(color: movieMuted, fontSize: 11),
            ),
        ],
      ),
    );
  }
}

class _KdramaSearchView extends StatefulWidget {
  final KdramaHomeController controller;
  final double topInset;
  final ValueChanged<KdramaItem> onOpenDetail;

  const _KdramaSearchView({
    required this.controller,
    required this.topInset,
    required this.onOpenDetail,
  });

  @override
  State<_KdramaSearchView> createState() => _KdramaSearchViewState();
}

class _KdramaSearchViewState extends State<_KdramaSearchView> {
  final TextEditingController _textController = TextEditingController();

  static const _languages = <(String?, String)>[
    (null, 'All'),
    ('ko', 'Korean'),
    ('zh', 'Chinese'),
    ('ja', 'Japanese'),
    ('th', 'Thai'),
  ];

  @override
  void initState() {
    super.initState();
    _textController.text = widget.controller.searchQuery.value;
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: widget.topInset + 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: movieGutter),
            child: Text(
              'Search Dramas',
              style: movieTitle(size: 26).copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: movieGutter),
            child: TextField(
              controller: _textController,
              style: const TextStyle(color: movieInk),
              textInputAction: TextInputAction.search,
              onChanged: widget.controller.onSearchChanged,
              onSubmitted: (q) => widget.controller.search(q),
              decoration: InputDecoration(
                hintText: 'Search Asian dramas',
                hintStyle: const TextStyle(color: movieMuted),
                prefixIcon: const Icon(Icons.search_rounded, color: movieMuted),
                suffixIcon: Obx(() {
                  if (widget.controller.searchQuery.value.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return IconButton(
                    onPressed: () {
                      _textController.clear();
                      widget.controller.clearSearch();
                    },
                    icon: const Icon(Icons.close_rounded, color: movieMuted),
                  );
                }),
                filled: true,
                fillColor: const Color(0xff1e1e24),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(32),
                  borderSide: const BorderSide(color: movieOutline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(32),
                  borderSide: const BorderSide(color: movieOutline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(32),
                  borderSide: const BorderSide(color: dramaAccent),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: Obx(() {
              final activeLang = widget.controller.selectedLanguage.value;
              return ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: movieGutter),
                itemCount: _languages.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final (code, label) = _languages[i];
                  final selected = activeLang == code;
                  return ChoiceChip(
                    label: Text(label),
                    selected: selected,
                    selectedColor: dramaAccent,
                    backgroundColor: movieSurface,
                    side: const BorderSide(color: movieOutline),
                    labelStyle: TextStyle(
                      color: selected ? Colors.black : movieInk,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                    onSelected: (_) =>
                        widget.controller.setLanguageFilter(code),
                  );
                },
              );
            }),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Obx(() {
              if (widget.controller.isSearching.isTrue) {
                return const Center(
                  child: CircularProgressIndicator(color: dramaAccent),
                );
              }
              final query = widget.controller.searchQuery.value.trim();
              final results = widget.controller.searchResults;
              if (query.isEmpty) {
                return const Center(
                  child: Text(
                    'Type a title to search Korean & Asian dramas',
                    style: TextStyle(color: movieMuted, fontSize: 14),
                  ),
                );
              }
              if (results.isEmpty) {
                return const Center(
                  child: Text(
                    'No matching dramas found',
                    style: TextStyle(color: movieMuted, fontSize: 14),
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
                  childAspectRatio: 0.56,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 14,
                ),
                itemCount: results.length,
                itemBuilder: (_, i) => _KdramaPosterCard(
                  item: results[i],
                  showLanguageBadge: true,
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

class _KdramaMyListView extends StatefulWidget {
  final KdramaHomeController controller;
  final double topInset;
  final ValueChanged<KdramaItem> onOpenDetail;

  const _KdramaMyListView({
    required this.controller,
    required this.topInset,
    required this.onOpenDetail,
  });

  @override
  State<_KdramaMyListView> createState() => _KdramaMyListViewState();
}

class _KdramaMyListViewState extends State<_KdramaMyListView> {
  int _segment = 0; // 0 = Watchlist, 1 = History, 2 = Downloads

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: widget.topInset + 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: movieGutter),
            child: Text(
              'My List',
              style: movieTitle(size: 26).copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: movieGutter),
            child: Row(
              children: [
                for (final (idx, label) in const [
                  (0, 'Watchlist'),
                  (1, 'History'),
                  (2, 'Downloads'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _segment == idx,
                      selectedColor: dramaAccent,
                      backgroundColor: movieSurface,
                      side: const BorderSide(color: movieOutline),
                      labelStyle: TextStyle(
                        color: _segment == idx ? Colors.black : movieInk,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                      onSelected: (_) => setState(() => _segment = idx),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Obx(() {
              if (_segment == 0) return _buildWatchlist(context);
              if (_segment == 1) return _buildHistory(context);
              return _buildDownloads(context);
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildWatchlist(BuildContext context) {
    final list = widget.controller.watchlist;
    if (list.isEmpty) {
      return const Center(
        child: Text(
          'Your K-Drama watchlist is empty.',
          style: TextStyle(color: movieMuted, fontSize: 14),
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
        childAspectRatio: 0.56,
        crossAxisSpacing: 10,
        mainAxisSpacing: 14,
      ),
      itemCount: list.length,
      itemBuilder: (_, i) => _KdramaPosterCard(
        item: list[i],
        onTap: () => widget.onOpenDetail(list[i]),
      ),
    );
  }

  Widget _buildHistory(BuildContext context) {
    final list = widget.controller.history;
    if (list.isEmpty) {
      return const Center(
        child: Text(
          'No watch history yet.',
          style: TextStyle(color: movieMuted, fontSize: 14),
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        movieGutter,
        4,
        movieGutter,
        movieScrollClearance(context),
      ),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final entry = list[i];
        return ListTile(
          tileColor: movieSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: movieOutline),
          ),
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: entry.item.posterUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: entry.item.posterUrl,
                    width: 48,
                    height: 68,
                    fit: BoxFit.cover,
                  )
                : Container(width: 48, height: 68, color: moviePanel),
          ),
          title: Text(
            entry.item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                const TextStyle(color: movieInk, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'S${entry.season} · E${entry.episode}'
            '${entry.episodeTitle != null ? ' — ${entry.episodeTitle}' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: movieMuted, fontSize: 12),
          ),
          trailing: IconButton(
            tooltip: 'Remove',
            onPressed: () => widget.controller.removeHistory(entry.item.id),
            icon: const Icon(Icons.close_rounded, color: movieMuted, size: 19),
          ),
          onTap: () => widget.onOpenDetail(entry.item),
        );
      },
    );
  }

  Widget _buildDownloads(BuildContext context) {
    final active = widget.controller.downloadProgress.entries.toList();
    final completed = widget.controller.downloads.values.toList()
      ..sort((a, b) => b.downloadedAt.compareTo(a.downloadedAt));

    if (active.isEmpty && completed.isEmpty) {
      return const Center(
        child: Text(
          'No downloaded episodes yet.',
          style: TextStyle(color: movieMuted, fontSize: 14),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        movieGutter,
        4,
        movieGutter,
        movieScrollClearance(context),
      ),
      children: [
        for (final entry in active)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: movieSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: movieOutline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Downloading (${entry.key}) · ${(entry.value * 100).round()}%',
                  style: const TextStyle(
                    color: movieInk,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: entry.value > 0 ? entry.value : null,
                  color: dramaAccent,
                  backgroundColor: moviePanel,
                ),
              ],
            ),
          ),
        for (final rec in completed)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              tileColor: movieSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: movieOutline),
              ),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: rec.posterPath != null && rec.posterPath!.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: rec.posterPath!.startsWith('http')
                            ? rec.posterPath!
                            : 'https://image.tmdb.org/t/p/w500${rec.posterPath}',
                        width: 46,
                        height: 64,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        width: 46,
                        height: 64,
                        color: moviePanel,
                        child:
                            const Icon(Icons.movie_outlined, color: movieMuted),
                      ),
              ),
              title: Text(
                rec.dramaTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: movieInk,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'S${rec.season} · E${rec.episode} — ${rec.episodeTitle}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: movieMuted, fontSize: 12),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Play offline',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => KdramaPlayerScreen(
                            drama: KdramaItem(
                              id: rec.dramaId,
                              title: rec.dramaTitle,
                              posterPath: rec.posterPath,
                            ),
                            episode: KdramaEpisode(
                              id: rec.key,
                              episodeNumber: rec.episode,
                              seasonNumber: rec.season,
                              title: rec.episodeTitle,
                            ),
                            localFilePath: rec.filePath,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.play_circle_filled_rounded,
                        color: dramaAccent),
                  ),
                  IconButton(
                    tooltip: 'Delete download',
                    onPressed: () => widget.controller.deleteDownload(rec.key),
                    icon: const Icon(Icons.delete_outline_rounded,
                        color: movieMuted),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
