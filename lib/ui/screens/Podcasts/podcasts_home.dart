import 'package:flutter/services.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:zuno/models/podcast.dart';
import 'package:zuno/services/podcast_service.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:zuno/ui/screens/Podcasts/podcast_detail_screen.dart';
import 'package:zuno/ui/screens/Podcasts/podcast_player_screen.dart';
import 'package:zuno/ui/screens/Settings/settings_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/bottom_nav_bar.dart';
import 'package:zuno/ui/widgets/media_dock.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';
import 'package:zuno/ui/widgets/zuno_app_drawer.dart';

import 'podcast_glass.dart';

class PodcastsHome extends StatefulWidget {
  const PodcastsHome({super.key});

  @override
  State<PodcastsHome> createState() => _PodcastsHomeState();
}

class _PodcastsHomeState extends State<PodcastsHome> {
  int _selectedIndex = 0;
  final _visited = <int>{0};
  void _select(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _visited.add(index);
      _selectedIndex = index;
    });
  }

  @override
  void initState() {
    super.initState();
    if (!Get.isRegistered<PodcastService>()) {
      Get.put(PodcastService(), permanent: true);
    }
  }

  static const _navItems = [
    MediaDockItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    MediaDockItem(Icons.explore_outlined, Icons.explore_rounded, 'Explore'),
    MediaDockItem(
        Icons.ondemand_video_outlined, Icons.ondemand_video_rounded, 'Videos'),
    MediaDockItem(
        Icons.playlist_play_outlined, Icons.playlist_play_rounded, 'Activity'),
  ];

  void _switchMode(String mode) {
    Hive.box('AppPrefs').put('appMode', mode);
    Get.offAllNamed('/');
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 800;
    final pages = <Widget>[
      _PodcastsHomeTab(
        key: const ValueKey(0),
        onOpenExplore: () => _select(1),
      ),
      const _PodcastsExploreTab(key: ValueKey(1)),
      const _VideosTab(key: ValueKey(2)),
      const _SubscriptionsTab(key: ValueKey(3)),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark
            .copyWith(statusBarColor: Colors.transparent),
        child: Theme(
          data: ThemeData.light().copyWith(
            scaffoldBackgroundColor: Colors.white,
            colorScheme: const ColorScheme.light(
              primary: kAccent,
              onPrimary: kInk,
              secondary: kAccentDeep,
              surface: kGrouped,
            ),
          ),
          child: ZunoSyncDrawerHost(
            enabled: !isWide,
            drawer: ZunoAppDrawer(
              currentMode: 'podcasts',
              onExplore: () => _select(1),
              onRecents: () => _select(3),
            ),
            child: Scaffold(
              extendBody: !isWide,
              body: DecoratedBox(
                decoration: podcastBackground,
                child: Row(children: [
                  if (isWide) _buildSidebar(context),
                  Expanded(
                      child: IndexedStack(index: _selectedIndex, children: [
                    for (final (i, page) in pages.indexed)
                      if (_visited.contains(i))
                        TickerMode(enabled: i == _selectedIndex, child: page)
                      else
                        const SizedBox.shrink(),
                  ])),
                ]),
              ),
              bottomNavigationBar: isWide
                  ? null
                  : MediaDock(
                      selected: _selectedIndex,
                      items: _navItems,
                      onSelect: _select,
                    ),
            ),
          ),
        ));
  }

  Widget _buildSidebar(BuildContext context) {
    return Container(
      width: 205,
      height: double.infinity,
      margin: const EdgeInsets.only(top: 8, bottom: 8, right: 4),
      decoration: const BoxDecoration(
        color: kGrouped,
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
                Text('Zuno', style: headerFont(size: 24, color: kInk)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (var i = 0; i < _navItems.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: TVFocusWrapper(
                      onTap: () => _select(i),
                      borderRadius: BorderRadius.circular(100),
                      child: AnimatedContainer(
                        duration: 200.ms,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(100),
                          color: _selectedIndex == i
                              ? kInk.withValues(alpha: 0.08)
                              : Colors.transparent,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _selectedIndex == i
                                  ? _navItems[i].activeIcon
                                  : _navItems[i].icon,
                              color: _selectedIndex == i
                                  ? kAccent
                                  : Colors.grey[500],
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              _navItems[i].label,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: _selectedIndex == i
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: _selectedIndex == i
                                    ? kInk
                                    : Colors.grey[500],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ListTile(
                  leading: Icon(Icons.settings_outlined,
                      color: Colors.grey[500], size: 20),
                  title: Text('Settings',
                      style: TextStyle(fontSize: 14, color: Colors.grey[500])),
                  onTap: () => SettingsScreen.open(context),
                ),
              ],
            ),
          ),
          _SwitchPill(
              icon: Icons.music_note_rounded,
              label: 'Switch to Music',
              onTap: () => _switchMode('music')),
          _SwitchPill(
              icon: Icons.movie_rounded,
              label: 'Switch to Movies',
              onTap: () => _switchMode('movies')),
          _SwitchPill(
              icon: Icons.menu_book_rounded,
              label: 'Switch to Books',
              onTap: () => _switchMode('books')),
          Center(
            child: TextButton.icon(
              onPressed: SessionGuard.confirmLogout,
              style: TextButton.styleFrom(
                foregroundColor: kInk.withValues(alpha: 0.55),
              ),
              icon: const Icon(Icons.logout_rounded, size: 17),
              label: const Text('Log out', style: TextStyle(fontSize: 12.5)),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

class _PodcastHeader extends StatelessWidget {
  const _PodcastHeader(this.title);
  final String title;
  @override
  Widget build(BuildContext context) {
    final drawer = ZunoSyncDrawerScope.maybeOf(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          18, MediaQuery.paddingOf(context).top + 10, 18, 14),
      child: Row(children: [
        Expanded(child: Text(title, style: headerFont(color: kInk))),
        if (drawer != null && MediaQuery.sizeOf(context).width <= 800)
          PodcastGlassButton(Icons.menu_rounded, 'Open menu', drawer.open),
      ]),
    );
  }
}

double _clearance(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + 22;

class _PodcastsHomeTab extends StatefulWidget {
  const _PodcastsHomeTab({super.key, required this.onOpenExplore});
  final VoidCallback onOpenExplore;

  @override
  State<_PodcastsHomeTab> createState() => _PodcastsHomeTabState();
}

class _PodcastsHomeTabState extends State<_PodcastsHomeTab> {
  final _service = Get.find<PodcastService>();
  bool _loading = true;
  List<PodcastShow> _top = [];
  List<PodcastEpisode> _feedEpisodes = [];
  List<PodcastEpisode> _videoPodcasts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final subs = _service.subscriptions.toList();
    final results = await Future.wait([
      _service.getTopPodcasts(limit: 18).catchError((_) => <PodcastShow>[]),
      _service
          .searchYouTubeVideos('full podcast episode')
          .catchError((_) => <PodcastEpisode>[]),
    ]);
    final top = results[0] as List<PodcastShow>;
    final videos = results[1] as List<PodcastEpisode>;

    if (!mounted) return;
    setState(() {
      _top = top;
      _videoPodcasts = videos;
    });

    // Fetch latest episodes from subscribed shows (or top 2 shows if none)
    final feedSources = subs.isNotEmpty ? subs.take(3) : top.take(2);
    final epLists = await Future.wait(
      feedSources.map((s) =>
          _service.fetchFeedEpisodes(s).catchError((_) => <PodcastEpisode>[])),
    );
    final combined = <PodcastEpisode>[];
    for (final list in epLists) {
      combined.addAll(list.take(5));
    }

    if (!mounted) return;
    setState(() {
      _feedEpisodes = combined;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics()),
        padding: EdgeInsets.only(bottom: _clearance(context)),
        children: [
          const _PodcastHeader('Podcasts'),
          // Subscriptions horizontal strip (`80x80` rounded-square + `+` tile)
          Obx(() {
            final subs = _service.subscriptions;
            final shows = subs.isNotEmpty ? subs : _top.take(8).toList();
            return SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                itemCount: shows.length + 1,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, idx) {
                  if (idx == shows.length) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: widget.onOpenExplore,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: kAccent.withValues(alpha: 0.6),
                            width: 1.5,
                          ),
                          color: kInk.withValues(alpha: 0.04),
                        ),
                        child: const Icon(Icons.add_rounded,
                            color: kAccent, size: 28),
                      ),
                    );
                  }
                  final s = shows[idx];
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Get.to(() => PodcastDetailScreen(show: s)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: s.artworkUrl != null
                          ? CachedNetworkImage(
                              imageUrl: s.artworkUrl!,
                              width: 80,
                              height: 80,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              width: 80,
                              height: 80,
                              color: Colors.black12,
                              child: const Icon(Icons.podcasts_rounded,
                                  color: kAccent),
                            ),
                    ),
                  );
                },
              ),
            );
          }),

          const SizedBox(height: 6),
          Divider(
            height: 1,
            thickness: 0.8,
            color: kInk.withValues(alpha: 0.10),
          ),

          if (_loading)
            const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                    child: CircularProgressIndicator(color: kAccentDeep)))
          else if (_feedEpisodes.isEmpty && _videoPodcasts.isEmpty)
            TextButton(
                onPressed: _load,
                child: const Text('Reload episodes',
                    style: TextStyle(color: kAccentDeep))),
          for (final ep in _feedEpisodes) ...[
            _EpisodeCard(episode: ep),
            Divider(
              height: 1,
              thickness: 0.6,
              color: kInk.withValues(alpha: 0.08),
            ),
          ],

          if (_videoPodcasts.isNotEmpty) ...[
            const SizedBox(height: 18),
            _VideoShelf(
                title: 'YouTube Video Podcasts', videos: _videoPodcasts),
          ],
        ],
      ),
    );
  }
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({required this.episode});
  final PodcastEpisode episode;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => Get.to(() => PodcastPlayerScreen(episode: episode)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: episode.artworkUrl != null
                      ? CachedNetworkImage(
                          imageUrl: episode.artworkUrl!,
                          width: 36,
                          height: 36,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          width: 36,
                          height: 36,
                          color: Colors.black12,
                          child: const Icon(Icons.podcasts_rounded,
                              size: 18, color: kAccent),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        episode.showTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: kInk,
                        ),
                      ),
                      if (episode.publishedAt != null &&
                          episode.publishedAt!.isNotEmpty)
                        Text(
                          episode.publishedAt!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: kInk.withValues(alpha: 0.55),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              episode.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: kInk,
                height: 1.25,
              ),
            ),
            if (episode.description != null &&
                episode.description!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                episode.description!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  color: kInk.withValues(alpha: 0.65),
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(17),
                    color: kAccent,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.play_arrow_rounded,
                          color: kInk, size: 18),
                      const SizedBox(width: 4),
                      Text(
                        episode.durationText?.isNotEmpty == true
                            ? episode.durationText!
                            : 'Play',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: kInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Google Podcasts Explore + Search + Category Tabs (`News`, `Tech`, `Business`, ...)
class _PodcastsExploreTab extends StatefulWidget {
  const _PodcastsExploreTab({super.key});

  @override
  State<_PodcastsExploreTab> createState() => _PodcastsExploreTabState();
}

class _PodcastsExploreTabState extends State<_PodcastsExploreTab> {
  final _service = Get.find<PodcastService>();
  final _searchCtrl = TextEditingController();
  static const _categories = [
    'For You',
    'Technology',
    'Business',
    'Science',
    'Comedy',
    'News',
    'Culture',
  ];
  int _request = 0;
  String _selectedCat = _categories.first;
  bool _loading = true;
  List<PodcastShow> _shows = [];
  List<PodcastEpisode> _videos = [];

  @override
  void initState() {
    super.initState();
    _loadCategory(_selectedCat);
  }

  Future<void> _loadCategory(String cat) async {
    final request = ++_request;
    _searchCtrl.clear();
    setState(() {
      _selectedCat = cat;
      _loading = true;
    });
    final query = cat == 'For You' ? null : cat;
    final shows = await _service
        .getTopPodcasts(limit: 20, genre: query)
        .catchError((_) => <PodcastShow>[]);
    if (!mounted || request != _request) return;
    setState(() {
      _shows = shows;
      _videos = [];
      _loading = false;
    });
  }

  Future<void> _search(String q) async {
    final query = q.trim();
    if (query.isEmpty) {
      _loadCategory(_selectedCat);
      return;
    }
    final request = ++_request;
    setState(() => _loading = true);
    final res = await Future.wait([
      _service.searchPodcasts(query).catchError((_) => <PodcastShow>[]),
      _service.searchYouTubeVideos(query).catchError((_) => <PodcastEpisode>[]),
    ]);
    if (!mounted || request != _request) return;
    setState(() {
      _shows = res[0] as List<PodcastShow>;
      _videos = res[1] as List<PodcastEpisode>;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PodcastHeader('Explore'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: DockGlass(
              child: Material(
                  type: MaterialType.transparency,
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _search,
                    cursorColor: kAccentDeep,
                    decoration: InputDecoration(
                      hintText: 'Search podcasts and videos',
                      hintStyle:
                          const TextStyle(color: Colors.black54, fontSize: 15),
                      prefixIcon: const Icon(Icons.search_rounded, color: kInk),
                      suffixIcon: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _searchCtrl,
                        builder: (_, value, __) => value.text.isEmpty
                            ? const SizedBox.shrink()
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.cancel_rounded,
                                    color: Colors.black54),
                                onPressed: () => _loadCategory(_selectedCat),
                              ),
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ))),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, idx) {
              final c = _categories[idx];
              final active = c == _selectedCat;
              return _TopicPill(c, active, () => _loadCategory(c));
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kAccent))
              : ListView(
                  padding: EdgeInsets.fromLTRB(18, 16, 18, _clearance(context)),
                  children: [
                    if (_shows.isEmpty && _videos.isEmpty)
                      const Center(
                          child:
                              Text('No results. Try another topic or search.')),
                    if (_shows.isNotEmpty)
                      _ShowShelf(
                        title: _searchCtrl.text.isNotEmpty
                            ? 'Podcast Results'
                            : 'Popular & trending',
                        shows: _shows,
                      ),
                    for (final v in _videos) _VideoListTile(video: v),
                  ],
                ),
        ),
      ],
    );
  }
}

class _VideosTab extends StatefulWidget {
  const _VideosTab({super.key});

  @override
  State<_VideosTab> createState() => _VideosTabState();
}

class _VideosTabState extends State<_VideosTab> {
  final _service = Get.find<PodcastService>();
  static const _topics = [
    'Podcasts',
    'Tech Talks',
    'Documentaries',
    'Live Sessions',
    'Science',
    'Standup Comedy',
  ];
  String _selected = _topics.first;
  bool _loading = true;
  List<PodcastEpisode> _videos = [];

  @override
  void initState() {
    super.initState();
    _load(_selected);
  }

  Future<void> _load(String topic) async {
    setState(() {
      _selected = topic;
      _loading = true;
    });
    final res = await _service
        .searchYouTubeVideos('$topic full')
        .catchError((_) => <PodcastEpisode>[]);
    if (!mounted || _selected != topic) return;
    setState(() {
      _videos = res;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PodcastHeader('YouTube Videos'),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            itemCount: _topics.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, idx) {
              final t = _topics[idx];
              final active = t == _selected;
              return _TopicPill(t, active, () => _load(t));
            },
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kAccent))
              : _videos.isEmpty
                  ? Center(
                      child: TextButton(
                          onPressed: () => _load(_selected),
                          child: const Text('Retry loading videos',
                              style: TextStyle(color: kAccentDeep))))
                  : ListView.builder(
                      padding:
                          EdgeInsets.fromLTRB(18, 4, 18, _clearance(context)),
                      itemCount: _videos.length,
                      itemBuilder: (context, idx) =>
                          _VideoListTile(video: _videos[idx]),
                    ),
        ),
      ],
    );
  }
}

class _SubscriptionsTab extends StatelessWidget {
  const _SubscriptionsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final service = Get.find<PodcastService>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PodcastHeader('Subscriptions'),
        Expanded(
          child: Obx(() {
            final subs = service.subscriptions;
            if (subs.isEmpty) {
              return Center(
                child: Text(
                  'No subscribed podcasts yet.',
                  style: TextStyle(color: kInk.withValues(alpha: 0.55)),
                ),
              );
            }
            return ListView.builder(
              padding: EdgeInsets.fromLTRB(18, 4, 18, _clearance(context)),
              itemCount: subs.length,
              itemBuilder: (context, idx) {
                final s = subs[idx];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  onTap: () => Get.to(() => PodcastDetailScreen(show: s)),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: s.artworkUrl != null
                        ? CachedNetworkImage(
                            imageUrl: s.artworkUrl!,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            width: 56,
                            height: 56,
                            color: Colors.black12,
                            child: const Icon(Icons.podcasts_rounded,
                                color: kAccent),
                          ),
                  ),
                  title: Text(s.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(s.author,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: const Icon(Icons.chevron_right_rounded),
                );
              },
            );
          }),
        ),
      ],
    );
  }
}

class _ShowShelf extends StatelessWidget {
  const _ShowShelf({required this.title, required this.shows});
  final String title;
  final List<PodcastShow> shows;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: kInk,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 196,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: shows.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, idx) {
                final s = shows[idx];
                return PressScale(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Get.to(() => PodcastDetailScreen(show: s)),
                    child: SizedBox(
                      width: 124,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: s.artworkUrl != null
                                ? CachedNetworkImage(
                                    imageUrl: s.artworkUrl!,
                                    width: 124,
                                    height: 124,
                                    fit: BoxFit.cover,
                                  )
                                : Container(
                                    width: 124,
                                    height: 124,
                                    color: Colors.black12,
                                    child: const Icon(Icons.podcasts_rounded,
                                        color: kAccent, size: 36),
                                  ),
                          ),
                          const SizedBox(height: 7),
                          Text(s.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600)),
                          Text(s.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: kInk.withValues(alpha: 0.55))),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _VideoShelf extends StatelessWidget {
  const _VideoShelf({required this.title, required this.videos});
  final String title;
  final List<PodcastEpisode> videos;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: kInk,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 192,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: videos.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, idx) {
                final v = videos[idx];
                return PressScale(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Get.to(() => PodcastPlayerScreen(episode: v)),
                    child: SizedBox(
                      width: 210,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: CachedNetworkImage(
                                  imageUrl: v.artworkUrl ?? '',
                                  width: 210,
                                  height: 118,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              if (v.durationText != null)
                                Positioned(
                                  bottom: 6,
                                  right: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.black87,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(v.durationText!,
                                        style: const TextStyle(fontSize: 10.5)),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Text(v.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600)),
                          Text(v.showTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: kInk.withValues(alpha: 0.55))),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _VideoListTile extends StatelessWidget {
  const _VideoListTile({required this.video});
  final PodcastEpisode video;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Get.to(() => PodcastPlayerScreen(episode: video)),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: kGrouped,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kInk.withValues(alpha: 0.07)),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CachedNetworkImage(
                  imageUrl: video.artworkUrl ?? '',
                  width: 112,
                  height: 64,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(video.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(
                      [
                        video.showTitle,
                        if (video.durationText != null) video.durationText!,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11.5, color: kInk.withValues(alpha: 0.55)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchPill extends StatelessWidget {
  const _SwitchPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(100),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: kInk.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: kInk.withValues(alpha: 0.12)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: kAccent, size: 17),
              const SizedBox(width: 8),
              Text(label,
                  style: const TextStyle(
                      color: kInk,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopicPill extends StatelessWidget {
  const _TopicPill(this.title, this.active, this.onTap);
  final String title;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
      selected: active,
      button: true,
      child: Material(
          color: active ? kAccent : Colors.white70,
          shape: StadiumBorder(
              side: BorderSide(
                  color: active ? Colors.transparent : Colors.black12)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
              onTap: onTap,
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Center(
                      child: Text(title,
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: kInk)))))));
}
