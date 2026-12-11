import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:zuno/models/podcast.dart';
import 'package:zuno/services/podcast_service.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:zuno/ui/screens/Podcasts/podcast_detail_screen.dart';
import 'package:zuno/ui/screens/Podcasts/podcast_player_screen.dart';
import 'package:zuno/ui/screens/Settings/settings_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';
import 'package:zuno/ui/widgets/zuno_app_drawer.dart';

class PodcastsHome extends StatefulWidget {
  const PodcastsHome({super.key});

  @override
  State<PodcastsHome> createState() => _PodcastsHomeState();
}

class _PodcastsHomeState extends State<PodcastsHome> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    if (!Get.isRegistered<PodcastService>()) {
      Get.put(PodcastService(), permanent: true);
    }
  }

  static const _navItems = [
    _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    _NavItem(Icons.explore_outlined, Icons.explore_rounded, 'Explore'),
    _NavItem(Icons.ondemand_video_outlined, Icons.ondemand_video_rounded, 'Videos'),
    _NavItem(Icons.playlist_play_outlined, Icons.playlist_play_rounded, 'Activity'),
  ];

  void _switchMode(String mode) {
    Hive.box('AppPrefs').put('appMode', mode);
    Get.offAllNamed('/');
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 800;
    final page = switch (_selectedIndex) {
      0 => _GooglePodcastsHomeTab(
          key: const ValueKey(0),
          onOpenExplore: () => setState(() => _selectedIndex = 1),
        ),
      1 => const _GooglePodcastsExploreTab(key: ValueKey(1)),
      2 => const _VideosTab(key: ValueKey(2)),
      _ => const _SubscriptionsTab(key: ValueKey(3)),
    };

    return Theme(
      data: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D0D10),
        colorScheme: const ColorScheme.dark(
          primary: kAccent,
          secondary: kAccentDeep,
          surface: Color(0xFF16161B),
        ),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF0D0D10),
        extendBody: !isWide,
        drawerEdgeDragWidth: 48,
        drawer: ZunoAppDrawer(
          currentMode: 'podcasts',
          onExplore: () => setState(() => _selectedIndex = 1),
          onRecents: () => setState(() => _selectedIndex = 3),
        ),
        body: isWide
            ? Row(
                children: [
                  _buildSidebar(context),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: 240.ms,
                      switchInCurve: Curves.easeOutCubic,
                      child: page,
                    ),
                  ),
                ],
              )
            : ZunoAppDrawer.edgeDetector(
                child: AnimatedSwitcher(
                  duration: 240.ms,
                  switchInCurve: Curves.easeOutCubic,
                  child: page,
                ),
              ),
        bottomNavigationBar: isWide ? null : _buildGlassBottomBar(),
      ),
    );
  }

  Widget _buildGlassBottomBar() {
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
                Colors.white.withValues(alpha: 0.08),
                Colors.white.withValues(alpha: 0.14),
              ],
            ),
            border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
            ),
          ),
          child: Row(
            children: [
              for (var i = 0; i < _navItems.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _selectedIndex = i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _selectedIndex == i
                              ? _navItems[i].activeIcon
                              : _navItems[i].icon,
                          color: _selectedIndex == i
                              ? kAccent
                              : Colors.white.withValues(alpha: 0.55),
                          size: 22,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _navItems[i].label,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: _selectedIndex == i
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: _selectedIndex == i
                                ? kAccent
                                : Colors.white.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    return Container(
      width: 205,
      height: double.infinity,
      margin: const EdgeInsets.only(top: 8, bottom: 8, right: 4),
      decoration: const BoxDecoration(
        color: Color(0xFF121216),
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
                Text('Zuno', style: headerFont(size: 24, color: Colors.white)),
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
                      onTap: () => setState(() => _selectedIndex = i),
                      borderRadius: BorderRadius.circular(100),
                      child: AnimatedContainer(
                        duration: 200.ms,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(100),
                          color: _selectedIndex == i
                              ? Colors.white.withValues(alpha: 0.08)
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
                                    ? Colors.white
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
                foregroundColor: Colors.white.withValues(alpha: 0.55),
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

/// Google Podcasts iOS Home:
/// - Centered app bar with podcast icon + wordmark
/// - Horizontal Subscriptions strip (`80x80` rounded-square artworks + `+` tile)
/// - `1px` hairline divider
/// - Stacked Episode cards / Top Podcasts
class _GooglePodcastsHomeTab extends StatefulWidget {
  const _GooglePodcastsHomeTab({super.key, required this.onOpenExplore});
  final VoidCallback onOpenExplore;

  @override
  State<_GooglePodcastsHomeTab> createState() => _GooglePodcastsHomeTabState();
}

class _GooglePodcastsHomeTabState extends State<_GooglePodcastsHomeTab> {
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
      _top = top;
      _videoPodcasts = videos;
      _feedEpisodes = combined;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top + 8;
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: kAccent));
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(0, topPad, 0, 120),
        children: [
          // Google Podcasts centered header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.podcasts_rounded, color: kAccent, size: 22),
                const SizedBox(width: 8),
                Text(
                  'Zuno Podcasts',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),

          // Subscriptions horizontal strip (`80x80` rounded-square + `+` tile)
          Obx(() {
            final subs = _service.subscriptions;
            final shows = subs.isNotEmpty ? subs : _top.take(8).toList();
            return SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                itemCount: shows.length + 1,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, idx) {
                  if (idx == shows.length) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: widget.onOpenExplore,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: kAccent.withValues(alpha: 0.6),
                            width: 1.5,
                          ),
                          color: Colors.white.withValues(alpha: 0.04),
                        ),
                        child: const Icon(Icons.add_rounded,
                            color: kAccent, size: 28),
                      ),
                    );
                  }
                  final s = shows[idx];
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => Get.to(() => PodcastDetailScreen(show: s)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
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
                              color: Colors.white10,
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
            color: Colors.white.withValues(alpha: 0.10),
          ),

          // Google Podcasts Episode Feed Cards
          for (final ep in _feedEpisodes) ...[
            _GoogleEpisodeCard(episode: ep),
            Divider(
              height: 1,
              thickness: 0.6,
              color: Colors.white.withValues(alpha: 0.08),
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

class _GoogleEpisodeCard extends StatelessWidget {
  const _GoogleEpisodeCard({required this.episode});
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
                          color: Colors.white10,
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
                          color: Colors.white,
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
                            color: Colors.white.withValues(alpha: 0.55),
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
                color: Colors.white,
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
                  color: Colors.white.withValues(alpha: 0.65),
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
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.play_arrow_rounded,
                          color: kAccent, size: 18),
                      const SizedBox(width: 4),
                      Text(
                        episode.durationText?.isNotEmpty == true
                            ? episode.durationText!
                            : 'Play',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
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
class _GooglePodcastsExploreTab extends StatefulWidget {
  const _GooglePodcastsExploreTab({super.key});

  @override
  State<_GooglePodcastsExploreTab> createState() =>
      _GooglePodcastsExploreTabState();
}

class _GooglePodcastsExploreTabState extends State<_GooglePodcastsExploreTab> {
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
    setState(() {
      _selectedCat = cat;
      _loading = true;
    });
    final query = cat == 'For You' ? null : cat;
    final shows = await _service
        .getTopPodcasts(limit: 20, genre: query)
        .catchError((_) => <PodcastShow>[]);
    if (!mounted) return;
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
    setState(() => _loading = true);
    final res = await Future.wait([
      _service.searchPodcasts(query).catchError((_) => <PodcastShow>[]),
      _service.searchYouTubeVideos(query).catchError((_) => <PodcastEpisode>[]),
    ]);
    if (!mounted) return;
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
    final topPad = MediaQuery.of(context).padding.top + 10;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(18, topPad, 18, 10),
          child: const Center(
            child: Text(
              'Explore',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: TextField(
            controller: _searchCtrl,
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
            decoration: InputDecoration(
              hintText: 'Search podcasts & YouTube videos',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: const Color(0xFF1C1C22),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(100),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 20),
            itemBuilder: (context, idx) {
              final c = _categories[idx];
              final active = c == _selectedCat;
              return InkWell(
                onTap: () => _loadCategory(c),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      c,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: active ? kAccent : Colors.white60,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 2.5,
                      width: 28,
                      color: active ? kAccent : Colors.transparent,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        Divider(
          height: 1,
          thickness: 0.6,
          color: Colors.white.withValues(alpha: 0.10),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kAccent))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 120),
                  children: [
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
    if (!mounted) return;
    setState(() {
      _videos = res;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top + 14;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(18, topPad, 18, 12),
          child: const Text(
            'YouTube Videos',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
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
              return InkWell(
                borderRadius: BorderRadius.circular(100),
                onTap: () => _load(t),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active
                        ? kAccent
                        : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    t,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.black : Colors.white70,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kAccent))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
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
    final topPad = MediaQuery.of(context).padding.top + 14;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(18, topPad, 18, 12),
          child: const Text(
            'Subscriptions',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        Expanded(
          child: Obx(() {
            final subs = service.subscriptions;
            if (subs.isEmpty) {
              return Center(
                child: Text(
                  'No subscribed podcasts yet.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.55)),
                ),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
              itemCount: subs.length,
              itemBuilder: (context, idx) {
                final s = subs[idx];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  onTap: () => Get.to(() => PodcastDetailScreen(show: s)),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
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
                            color: Colors.white10,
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
              color: Colors.white,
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
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => Get.to(() => PodcastDetailScreen(show: s)),
                    child: SizedBox(
                      width: 124,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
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
                                    color: Colors.white10,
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
                                  color: Colors.white.withValues(alpha: 0.55))),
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
              color: Colors.white,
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
                                  color: Colors.white.withValues(alpha: 0.55))),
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
            color: const Color(0xFF16161B),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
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
                          fontSize: 11.5,
                          color: Colors.white.withValues(alpha: 0.55)),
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

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const _NavItem(this.icon, this.activeIcon, this.label);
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
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: kAccent, size: 17),
              const SizedBox(width: 8),
              Text(label,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}
