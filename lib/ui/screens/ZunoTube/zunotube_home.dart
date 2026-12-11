import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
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
    _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    _NavItem(Icons.search_outlined, Icons.search_rounded, 'Search'),
    _NavItem(Icons.video_library_outlined, Icons.video_library_rounded, 'Library'),
  ];

  void _switchMode(String mode) {
    Hive.box('AppPrefs').put('appMode', mode);
    Get.offAllNamed('/');
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 800;
    final page = switch (_selectedIndex) {
      0 => const _ZunoTubeFeedTab(key: ValueKey(0)),
      1 => const _ZunoTubeSearchTab(key: ValueKey(1)),
      _ => const _ZunoTubeLibraryTab(key: ValueKey(2)),
    };

    return Theme(
      data: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D0D10),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFF0033),
          secondary: kAccent,
          surface: Color(0xFF16161B),
        ),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF0D0D10),
        extendBody: !isWide,
        drawerEdgeDragWidth: 48,
        drawer: ZunoAppDrawer(
          currentMode: 'zunotube',
          onExplore: () => setState(() => _selectedIndex = 1),
          onRecents: () => setState(() => _selectedIndex = 2),
        ),
        body: isWide
            ? Row(
                children: [
                  _buildSidebar(context),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: 240.ms,
                      child: page,
                    ),
                  ),
                ],
              )
            : ZunoAppDrawer.edgeDetector(
                child: AnimatedSwitcher(
                  duration: 240.ms,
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
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.5),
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
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.5),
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
                const Icon(Icons.play_circle_filled_rounded,
                    color: Color(0xFFFF0033), size: 30),
                const SizedBox(width: 10),
                Text('ZunoTube',
                    style: headerFont(size: 22, color: Colors.white)),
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
                      child: Container(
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
                                  ? Colors.white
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
          _SwitchPill(
              icon: Icons.podcasts_rounded,
              label: 'Switch to Podcasts',
              onTap: () => _switchMode('podcasts')),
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

class _ZunoTubeFeedTab extends StatefulWidget {
  const _ZunoTubeFeedTab({super.key});

  @override
  State<_ZunoTubeFeedTab> createState() => _ZunoTubeFeedTabState();
}

class _ZunoTubeFeedTabState extends State<_ZunoTubeFeedTab> {
  final _service = Get.find<ZunoTubeService>();
  static const _categories = [
    'Trending',
    'Music',
    'Tech',
    'Gaming',
    'Podcasts',
    'Movies',
    'News',
    'Science',
  ];
  String _selected = _categories.first;
  bool _loading = true;
  List<YouTubeVideo> _videos = [];

  @override
  void initState() {
    super.initState();
    _load(_selected);
  }

  Future<void> _load(String cat) async {
    setState(() {
      _selected = cat;
      _loading = true;
    });
    final query = cat == 'Trending' ? 'trending videos today' : '$cat videos';
    final res =
        await _service.searchVideos(query).catchError((_) => <YouTubeVideo>[]);
    if (!mounted) return;
    setState(() {
      _videos = res;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top + 10;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(18, topPad, 18, 10),
          child: const Row(
            children: [
              Icon(Icons.play_circle_filled_rounded,
                  color: Color(0xFFFF0033), size: 26),
              SizedBox(width: 8),
              Text(
                'ZunoTube',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, idx) {
              final c = _categories[idx];
              final active = c == _selected;
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _load(c),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    c,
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
        const SizedBox(height: 10),
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: Color(0xFFFF0033)))
              : RefreshIndicator(
                  onRefresh: () => _load(_selected),
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                    itemCount: _videos.length,
                    itemBuilder: (context, idx) =>
                        _YouTubeFeedCard(video: _videos[idx]),
                  ),
                ),
        ),
      ],
    );
  }
}

class _ZunoTubeSearchTab extends StatefulWidget {
  const _ZunoTubeSearchTab({super.key});

  @override
  State<_ZunoTubeSearchTab> createState() => _ZunoTubeSearchTabState();
}

class _ZunoTubeSearchTabState extends State<_ZunoTubeSearchTab> {
  final _service = Get.find<ZunoTubeService>();
  final _ctrl = TextEditingController();
  bool _loading = false;
  List<YouTubeVideo> _results = [];

  Future<void> _search(String q) async {
    final query = q.trim();
    if (query.isEmpty) return;
    setState(() => _loading = true);
    final res =
        await _service.searchVideos(query).catchError((_) => <YouTubeVideo>[]);
    if (!mounted) return;
    setState(() {
      _results = res;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top + 14;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, topPad, 16, 12),
          child: TextField(
            controller: _ctrl,
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
            decoration: InputDecoration(
              hintText: 'Search YouTube…',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: const Color(0xFF1C1C22),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(100),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: Color(0xFFFF0033)))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                  itemCount: _results.length,
                  itemBuilder: (context, idx) =>
                      _YouTubeFeedCard(video: _results[idx]),
                ),
        ),
      ],
    );
  }
}

class _ZunoTubeLibraryTab extends StatelessWidget {
  const _ZunoTubeLibraryTab({super.key});

  @override
  Widget build(BuildContext context) {
    final service = Get.find<ZunoTubeService>();
    final topPad = MediaQuery.of(context).padding.top + 14;
    return Obx(() {
      final hist = service.historyVideos;
      final saved = service.savedVideos;
      return ListView(
        padding: EdgeInsets.fromLTRB(16, topPad, 16, 120),
        children: [
          const Text(
            'Library',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          const Text('Watch Later / Saved',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (saved.isEmpty)
            Text('No saved videos yet.',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.55)))
          else
            for (final v in saved) _YouTubeFeedCard(video: v),
          const SizedBox(height: 20),
          const Text('History',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (hist.isEmpty)
            Text('No watch history yet.',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.55)))
          else
            for (final v in hist) _YouTubeFeedCard(video: v),
        ],
      );
    });
  }
}

class _YouTubeFeedCard extends StatelessWidget {
  const _YouTubeFeedCard({required this.video});
  final YouTubeVideo video;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Get.to(() => ZunoTubePlayerScreen(video: video)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: CachedNetworkImage(
                      imageUrl: video.thumbnailUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(color: Colors.white10),
                    ),
                  ),
                ),
                if (video.durationText != null)
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        video.durationText!,
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              video.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              [
                video.channelName,
                if (video.viewCountText != null) video.viewCountText!,
                if (video.publishedAt != null) video.publishedAt!,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                color: Colors.white.withValues(alpha: 0.6),
              ),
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
