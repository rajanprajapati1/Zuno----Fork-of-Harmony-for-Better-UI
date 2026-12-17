import 'package:flutter/services.dart';
import 'package:zuno/ui/widgets/media_dock.dart';
import 'package:zuno/ui/widgets/bottom_nav_bar.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:zuno/models/youtube_video.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:zuno/services/zunotube_service.dart';
import 'package:zuno/ui/screens/Settings/settings_screen.dart';
import 'package:zuno/ui/screens/ZunoTube/zunotube_player_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';
import 'package:zuno/ui/widgets/zuno_app_drawer.dart';

class ZunoTubeHome extends StatefulWidget {
  const ZunoTubeHome({super.key});

  @override
  State<ZunoTubeHome> createState() => _ZunoTubeHomeState();
}

class _ZunoTubeHomeState extends State<ZunoTubeHome> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    if (!Get.isRegistered<ZunoTubeService>()) {
      Get.put(ZunoTubeService(), permanent: true);
    }
  }

  static const _navItems = [
    MediaDockItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    MediaDockItem(Icons.search_outlined, Icons.search_rounded, 'Search'),
    MediaDockItem(
        Icons.video_library_outlined, Icons.video_library_rounded, 'Library'),
  ];

  void _switchMode(String mode) {
    Hive.box('AppPrefs').put('appMode', mode);
    Get.offAllNamed('/');
  }

  void _select(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 800;
    final content = IndexedStack(
      index: _selectedIndex,
      sizing: StackFit.expand,
      children: const [
        _ZunoTubeFeedTab(),
        _ZunoTubeSearchTab(),
        _ZunoTubeLibraryTab()
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark
          .copyWith(statusBarColor: Colors.transparent),
      child: Theme(
        data: ThemeData.light().copyWith(
          scaffoldBackgroundColor: Colors.white,
          colorScheme: const ColorScheme.light(
              primary: kAccentDeep,
              secondary: kAccent,
              onSecondary: kInk,
              surface: kGrouped),
        ),
        child: ZunoSyncDrawerHost(
          drawer: ZunoAppDrawer(
              currentMode: 'zunotube',
              onExplore: () => _select(1),
              onRecents: () => _select(2)),
          child: Scaffold(
            extendBody: !wide,
            body: DecoratedBox(
              decoration: const BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xfff6f9de), kGrouped, Colors.white],
                      stops: [0, .16, .45])),
              child: SafeArea(
                  bottom: false,
                  child: Row(children: [
                    if (wide) _buildSidebar(context),
                    Expanded(
                        child: Column(children: [
                      Padding(
                          padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                          child: Row(children: [
                            Expanded(
                                child: Text(
                                    _selectedIndex == 0
                                        ? 'ZunoTube'
                                        : _navItems[_selectedIndex].label,
                                    style: headerFont(color: kInk),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)),
                            Builder(
                                builder: (ctx) => SizedBox.square(
                                    dimension: 44,
                                    child: DockGlass(
                                      child: IconButton(
                                          tooltip: 'Open menu',
                                          icon: const Icon(Icons.menu_rounded,
                                              color: kInk),
                                          onPressed:
                                              ZunoSyncDrawerScope.maybeOf(ctx)
                                                  ?.open),
                                    ))),
                          ])),
                      Expanded(child: content),
                    ])),
                  ])),
            ),
            bottomNavigationBar: wide
                ? null
                : MediaDock(
                    selected: _selectedIndex,
                    onSelect: _select,
                    items: _navItems),
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    return Container(
      width: 225,
      height: double.infinity,
      margin: const EdgeInsets.only(top: 8, bottom: 8, right: 4),
      decoration: const BoxDecoration(
        color: kGrouped,
        borderRadius: BorderRadius.only(
          topRight: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.play_circle_filled_rounded,
                    color: kAccent, size: 30),
                const SizedBox(width: 10),
                Text('ZunoTube', style: headerFont(size: 22, color: kInk)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < _navItems.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: TVFocusWrapper(
                onTap: () => _select(i),
                borderRadius: BorderRadius.circular(100),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                        color: _selectedIndex == i ? kInk : Colors.grey[500],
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
                          color: _selectedIndex == i ? kInk : Colors.grey[500],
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
          _SwitchPill(
              icon: Icons.podcasts_rounded,
              label: 'Switch to Podcasts',
              onTap: () => _switchMode('podcasts')),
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

const _categories = [
  'Trending',
  'Music',
  'Tech',
  'Gaming',
  'Podcasts',
  'Movies',
  'News',
  'Science'
];

class _ZunoTubeFeedTab extends StatefulWidget {
  const _ZunoTubeFeedTab();
  @override
  State<_ZunoTubeFeedTab> createState() => _ZunoTubeFeedTabState();
}

class _ZunoTubeFeedTabState extends State<_ZunoTubeFeedTab> {
  String selected = _categories.first;
  @override
  Widget build(BuildContext context) => Column(children: [
        SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, index) {
                final category = _categories[index];
                final active = selected == category;
                return Semantics(
                    selected: active,
                    button: true,
                    child: Material(
                      shape: StadiumBorder(
                          side: BorderSide(
                              color: active ? kInk : Colors.black12)),
                      color: active ? kInk : Colors.white70,
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => setState(() => selected = category),
                        child: Center(
                            child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 17),
                                child: Text(category,
                                    style: TextStyle(
                                        color: active ? Colors.white : kInk,
                                        fontWeight: FontWeight.w600)))),
                      ),
                    ));
              },
            )),
        Expanded(
            child: _VideoResults(
                key: ValueKey(selected),
                query: selected == 'Trending'
                    ? 'trending videos today'
                    : '$selected videos')),
      ]);
}

class _ZunoTubeSearchTab extends StatefulWidget {
  const _ZunoTubeSearchTab();
  @override
  State<_ZunoTubeSearchTab> createState() => _ZunoTubeSearchTabState();
}

class _ZunoTubeSearchTabState extends State<_ZunoTubeSearchTab> {
  final _ctrl = TextEditingController();
  String query = '';
  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _search(String text) {
    FocusScope.of(context).unfocus();
    setState(() => query = text.trim());
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: DockGlass(
              child: Material(
                  type: MaterialType.transparency,
                  child: TextField(
                    controller: _ctrl,
                    onSubmitted: _search,
                    onChanged: (text) {
                      if (text.isEmpty) setState(() => query = '');
                    },
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Search YouTube',
                      prefixIcon: IconButton(
                          tooltip: 'Search',
                          onPressed: () => _search(_ctrl.text),
                          icon: const Icon(Icons.search_rounded)),
                      suffixIcon: ValueListenableBuilder(
                          valueListenable: _ctrl,
                          builder: (_, value, __) => value.text.isEmpty
                              ? const SizedBox.shrink()
                              : IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    _ctrl.clear();
                                    setState(() => query = '');
                                  },
                                  icon: const Icon(Icons.cancel_rounded))),
                    ),
                  )),
            )),
        Expanded(
            child: query.isNotEmpty
                ? _VideoResults(key: ValueKey(query), query: query)
                : ListView(
                    padding: _listInsets(context),
                    children: [
                      Text('Explore', style: sectionFont(color: kInk)),
                      const SizedBox(height: 8),
                      for (final category in _categories)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.trending_up_rounded,
                              color: kInk),
                          title: Text(category),
                          trailing:
                              const Icon(Icons.north_west_rounded, size: 18),
                          onTap: () {
                            _ctrl.text = category;
                            _search(category);
                          },
                        ),
                    ],
                  )),
      ]);
}

class _VideoResults extends StatefulWidget {
  const _VideoResults({required super.key, required this.query});
  final String query;
  @override
  State<_VideoResults> createState() => _VideoResultsState();
}

class _VideoResultsState extends State<_VideoResults> {
  Future<List<YouTubeVideo>> _load() =>
      Get.find<ZunoTubeService>().searchVideos(widget.query);
  late Future<List<YouTubeVideo>> results = _load();

  Future<void> _refresh() async {
    setState(() => results = _load());
    try {
      await results;
    } catch (_) {/* FutureBuilder displays the retry action. */}
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<YouTubeVideo>>(
        future: results,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done &&
              !snapshot.hasData)
            return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError || snapshot.data!.isEmpty) {
            return Center(
                child: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  snapshot.hasError
                      ? 'Couldn’t load videos'
                      : 'No videos found',
                  style: sectionFont(color: kInk)),
              TextButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try again')),
            ])));
          }
          return RefreshIndicator(
              onRefresh: _refresh,
              child: _VideoList(videos: snapshot.requireData));
        },
      );
}

class _ZunoTubeLibraryTab extends StatefulWidget {
  const _ZunoTubeLibraryTab();
  @override
  State<_ZunoTubeLibraryTab> createState() => _ZunoTubeLibraryTabState();
}

class _ZunoTubeLibraryTabState extends State<_ZunoTubeLibraryTab> {
  int selected = 0;
  @override
  Widget build(BuildContext context) {
    final service = Get.find<ZunoTubeService>();
    return Column(children: [
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: DockGlass(
              child: Padding(
            padding: const EdgeInsets.all(4),
            child: Row(children: [
              for (final (index, label) in ['Watch Later', 'History'].indexed)
                Expanded(
                    child: Semantics(
                        selected: selected == index,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            backgroundColor:
                                selected == index ? kInk : Colors.transparent,
                            foregroundColor:
                                selected == index ? Colors.white : kInk,
                          ),
                          onPressed: () => setState(() => selected = index),
                          child: Text(label),
                        ))),
            ]),
          ))),
      Expanded(child: Obx(() {
        final videos =
            (selected == 0 ? service.savedVideos : service.historyVideos)
                .toList();
        if (videos.isNotEmpty)
          return _VideoList(key: ValueKey(selected), videos: videos);
        return Center(
            child: SingleChildScrollView(
                padding: _listInsets(context),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      selected == 0
                          ? Icons.bookmark_border_rounded
                          : Icons.history_rounded,
                      size: 40,
                      color: kInk),
                  const SizedBox(height: 14),
                  Text(selected == 0 ? 'No saved videos yet' : 'No history yet',
                      style: sectionFont(color: kInk)),
                  const SizedBox(height: 6),
                  Text(
                      selected == 0
                          ? 'Tap the bookmark on a video to save it here.'
                          : 'Videos you watch will appear here.',
                      textAlign: TextAlign.center),
                ])));
      })),
    ]);
  }
}

EdgeInsets _listInsets(BuildContext context) =>
    EdgeInsets.fromLTRB(18, 16, 18, 20 + MediaQuery.paddingOf(context).bottom);

class _VideoList extends StatelessWidget {
  const _VideoList({super.key, required this.videos});
  final List<YouTubeVideo> videos;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final columns = (box.maxWidth / 320).floor().clamp(1, 5);
        return ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: _listInsets(context),
          itemCount: (videos.length / columns).ceil(),
          itemBuilder: (context, index) =>
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var col = 0; col < columns; col++) ...[
              if (col > 0) const SizedBox(width: 16),
              Expanded(
                  child: index * columns + col < videos.length
                      ? _YouTubeFeedCard(video: videos[index * columns + col])
                      : const SizedBox.shrink()),
            ],
          ]),
        );
      });
}

class _YouTubeFeedCard extends StatelessWidget {
  const _YouTubeFeedCard({required this.video});
  final YouTubeVideo video;
  @override
  Widget build(BuildContext context) {
    final service = Get.find<ZunoTubeService>();
    return Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Get.to(() => ZunoTubePlayerScreen(video: video)),
          child: Column(children: [
            ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(fit: StackFit.expand, children: [
                      CachedNetworkImage(
                          imageUrl: video.thumbnailUrl,
                          fit: BoxFit.cover,
                          placeholder: (_, __) =>
                              const ColoredBox(color: kGrouped),
                          errorWidget: (_, __, ___) => const ColoredBox(
                              color: kGrouped,
                              child: Icon(Icons.ondemand_video_rounded))),
                      if (video.durationText?.isNotEmpty == true)
                        Positioned(
                            right: 10,
                            bottom: 10,
                            child: DecoratedBox(
                              decoration: const ShapeDecoration(
                                  shape: StadiumBorder(
                                      side: BorderSide(color: Colors.white24)),
                                  color: Colors.black87),
                              child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 9, vertical: 4),
                                  child: Text(video.durationText!,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600))),
                            )),
                    ]))),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(video.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: sectionFont(size: 17, color: kInk)),
                    const SizedBox(height: 5),
                    Text(
                        [
                          video.channelName,
                          video.viewCountText,
                          video.publishedAt
                        ]
                            .whereType<String>()
                            .where((part) => part.isNotEmpty)
                            .join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.black54, fontSize: 13)),
                  ])),
              const SizedBox(width: 8),
              Obx(() {
                final saved = service.isSaved(video.id);
                return IconButton(
                  tooltip:
                      saved ? 'Remove from Watch Later' : 'Save to Watch Later',
                  style: IconButton.styleFrom(
                      backgroundColor: saved ? kAccent : kGrouped,
                      foregroundColor: kInk),
                  icon: Icon(
                      saved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 21),
                  onPressed: () => service.toggleSave(video),
                );
              }),
            ]),
          ]),
        ));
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
