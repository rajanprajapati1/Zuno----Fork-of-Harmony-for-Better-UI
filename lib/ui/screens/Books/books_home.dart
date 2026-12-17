import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:zuno/models/book.dart';
import 'package:zuno/services/books_service.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:zuno/ui/screens/Books/book_detail_screen.dart';
import 'package:zuno/ui/screens/Books/book_reader_screen.dart';
import 'package:zuno/ui/screens/Settings/settings_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';
import 'package:zuno/ui/widgets/zuno_app_drawer.dart';

class _BookNavItem {
  const _BookNavItem(this.icon, this.activeIcon, this.label);
  final IconData icon;
  final IconData activeIcon;
  final String label;
}

class BooksHome extends StatefulWidget {
  const BooksHome({super.key});

  @override
  State<BooksHome> createState() => _BooksHomeState();
}

class _BooksHomeState extends State<BooksHome> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    if (!Get.isRegistered<BooksService>()) {
      Get.put(BooksService(), permanent: true);
    }
  }

  static const _navItems = [
    _BookNavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    _BookNavItem(Icons.explore_outlined, Icons.explore_rounded, 'Explore'),
    _BookNavItem(Icons.search_outlined, Icons.search_rounded, 'Search'),
    _BookNavItem(Icons.bookmarks_outlined, Icons.bookmarks_rounded, 'Library'),
  ];

  static const _tabTitles = ['Books', 'Explore', 'Search', 'Library'];

  void _switchMode(String mode) {
    Hive.box('AppPrefs').put('appMode', mode);
    Get.offAllNamed('/');
  }

  void _openSettingsSheet() {
    SettingsScreen.open(context);
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 800;
    final page = switch (_selectedIndex) {
      0 => _BooksDiscoverTab(
          key: const ValueKey(0),
          onSeeAllLibrary: () => setState(() => _selectedIndex = 3),
        ),
      1 => const _BooksGenresTab(key: ValueKey(1)),
      2 => const _BooksSearchTab(key: ValueKey(2)),
      _ => const _BooksLibraryTab(key: ValueKey(3)),
    };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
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
            currentMode: 'books',
            onExplore: () => setState(() => _selectedIndex = 1),
            onRecents: () => setState(() => _selectedIndex = 3),
          ),
          child: Scaffold(
            backgroundColor: Colors.white,
            extendBody: !isWide,
            body: isWide
                ? Row(
                    children: [
                      _buildSidebar(context),
                      Expanded(
                        child: Stack(
                          children: [
                            AnimatedSwitcher(
                              duration: 240.ms,
                              switchInCurve: Curves.easeOutCubic,
                              child: page,
                            ),
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: _BooksGlassHeader(
                                title: _tabTitles[_selectedIndex],
                                showDrawerButton: false,
                                showSearchButton: _selectedIndex != 2,
                                onSearchTap: () =>
                                    setState(() => _selectedIndex = 2),
                                onSettingsTap: _openSettingsSheet,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : Stack(
                    children: [
                      AnimatedSwitcher(
                        duration: 240.ms,
                        switchInCurve: Curves.easeOutCubic,
                        child: page,
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: _BooksGlassHeader(
                          title: _tabTitles[_selectedIndex],
                          showDrawerButton: true,
                          showSearchButton: _selectedIndex != 2,
                          onSearchTap: () => setState(() => _selectedIndex = 2),
                          onSettingsTap: _openSettingsSheet,
                        ),
                      ),
                    ],
                  ),
            bottomNavigationBar: isWide
                ? null
                : _BooksGlassBottomNav(
                    items: _navItems,
                    selected: _selectedIndex,
                    onSelect: (index) => setState(() => _selectedIndex = index),
                  ),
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
                  _SidebarTile(
                    item: _navItems[i],
                    selected: _selectedIndex == i,
                    onTap: () => setState(() => _selectedIndex = i),
                  ),
                _SidebarTile(
                  item: const _BookNavItem(
                      Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
                  selected: false,
                  onTap: _openSettingsSheet,
                ),
              ],
            ),
          ),
          _SidebarSwitchButton(
            icon: Icons.music_note_rounded,
            label: 'Switch to Music',
            onTap: () => _switchMode('music'),
          ),
          _SidebarSwitchButton(
            icon: Icons.movie_rounded,
            label: 'Switch to Movies',
            onTap: () => _switchMode('movies'),
          ),
          Center(
            child: TextButton.icon(
              onPressed: SessionGuard.confirmLogout,
              style: TextButton.styleFrom(
                foregroundColor: kInk.withValues(alpha: 0.55),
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
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

class _BooksGlassHeader extends StatelessWidget {
  const _BooksGlassHeader({
    required this.title,
    required this.showDrawerButton,
    required this.showSearchButton,
    required this.onSearchTap,
    required this.onSettingsTap,
  });

  final String title;
  final bool showDrawerButton;
  final bool showSearchButton;
  final VoidCallback onSearchTap;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          padding: EdgeInsets.fromLTRB(14, topPad + 8, 14, 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.74),
            border: Border(
              bottom: BorderSide(
                color: kInk.withValues(alpha: 0.08),
                width: 0.75,
              ),
            ),
          ),
          child: Row(
            children: [
              if (showDrawerButton) ...[
                _HeaderGlassIconButton(
                  icon: Icons.menu_rounded,
                  tooltip: 'Menu',
                  onTap: () => ZunoSyncDrawerScope.maybeOf(context)?.open(),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.newsreader(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: kInk,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              if (showSearchButton) ...[
                _HeaderGlassIconButton(
                  icon: Icons.search_rounded,
                  tooltip: 'Search',
                  onTap: onSearchTap,
                ),
                const SizedBox(width: 8),
              ],
              _HeaderGlassIconButton(
                icon: Icons.person_outline_rounded,
                tooltip: 'Settings',
                onTap: onSettingsTap,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderGlassIconButton extends StatelessWidget {
  const _HeaderGlassIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(100),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: kInk.withValues(alpha: 0.06),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.7),
              width: 0.8,
            ),
          ),
          child: Icon(icon, size: 19, color: kInk),
        ),
      ),
    );
  }
}

class _BooksGlassBottomNav extends StatelessWidget {
  const _BooksGlassBottomNav({
    required this.items,
    required this.selected,
    required this.onSelect,
  });

  final List<_BookNavItem> items;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0 || items.isEmpty) {
      return const SizedBox.shrink();
    }
    final instant = MediaQuery.disableAnimationsOf(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SizedBox(
              height: 62,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(32),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(alpha: 0.78),
                            const Color(0xFFF3F3F7).withValues(alpha: 0.68),
                          ],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.85),
                          width: 1,
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedAlign(
                            duration: instant
                                ? Duration.zero
                                : const Duration(milliseconds: 260),
                            curve: Motion.curve,
                            alignment: AlignmentDirectional(
                              items.length == 1
                                  ? 0
                                  : 2 * selected / (items.length - 1) - 1,
                              0,
                            ),
                            child: FractionallySizedBox(
                              widthFactor: 1 / items.length,
                              heightFactor: 1,
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: DecoratedBox(
                                  decoration: ShapeDecoration(
                                    color: kAccent,
                                    shape: const StadiumBorder(),
                                    shadows: [
                                      BoxShadow(
                                        color: kAccent.withValues(alpha: 0.35),
                                        blurRadius: 12,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Material(
                            type: MaterialType.transparency,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final (index, item) in items.indexed)
                                  Expanded(child: _tab(index, item)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(int index, _BookNavItem item) => Semantics(
        selected: selected == index,
        button: true,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            onSelect(index);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  selected == index ? item.activeIcon : item.icon,
                  color: kInk,
                  size: 24,
                ),
                SizedBox(
                  height: 17,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      item.label,
                      maxLines: 1,
                      style: const TextStyle(
                        color: kInk,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _BooksDiscoverTab extends StatefulWidget {
  const _BooksDiscoverTab({super.key, required this.onSeeAllLibrary});
  final VoidCallback onSeeAllLibrary;

  @override
  State<_BooksDiscoverTab> createState() => _BooksDiscoverTabState();
}

class _BooksDiscoverTabState extends State<_BooksDiscoverTab> {
  final _service = Get.find<BooksService>();
  int _loadGeneration = 0;
  int _pendingSections = 0;

  List<Book> _popular = [];
  List<Book> _trending = [];
  List<Book> _archiveClassics = [];
  List<Book> _standardEbooks = [];
  List<Book> _googleFree = [];
  List<Book> _doabBooks = [];
  List<Book> _audiobooks = [];
  List<Book> _sciFi = [];
  List<Book> _mystery = [];
  List<Book> _fantasy = [];
  List<Book> _history = [];
  List<Book> _philosophy = [];
  List<Book> _adventure = [];
  List<Book> _romance = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning!';
    if (h < 17) return 'Good afternoon!';
    return 'Good evening!';
  }

  void _fireSection(
    int generation,
    Future<List<Book>> future,
    void Function(List<Book> books) assign,
  ) {
    _pendingSections++;
    future.then((books) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        assign(books);
        _pendingSections = math.max(0, _pendingSections - 1);
      });
    }).catchError((_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _pendingSections = math.max(0, _pendingSections - 1);
      });
    });
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _pendingSections = 0;
    });

    _fireSection(generation, _service.getPopularFreeBooks(), (b) => _popular = b);
    _fireSection(generation, _service.getTrendingBooks(), (b) => _trending = b);
    _fireSection(
        generation, _service.getTrendingFreeArchive(), (b) => _archiveClassics = b);
    _fireSection(
        generation, _service.getStandardEbooks(), (b) => _standardEbooks = b);
    _fireSection(
        generation,
        _service.getGoogleFreeBooks('bestseller fiction'),
        (b) => _googleFree = b);
    _fireSection(generation, _service.getDoabBooks('technology science'),
        (b) => _doabBooks = b);
    _fireSection(
        generation, _service.getFreeAudiobooks(), (b) => _audiobooks = b);

    _fireSection(generation, _service.getFreeBooksByTopic('science fiction'),
        (b) => _sciFi = b);
    _fireSection(
        generation, _service.getFreeBooksByTopic('mystery'), (b) => _mystery = b);
    _fireSection(
        generation, _service.getFreeBooksByTopic('fantasy'), (b) => _fantasy = b);
    _fireSection(generation, _service.getOpenLibrarySubject('history'),
        (b) => _history = b);
    _fireSection(generation, _service.getOpenLibrarySubject('philosophy'),
        (b) => _philosophy = b);
    _fireSection(generation, _service.getFreeBooksByTopic('adventure'),
        (b) => _adventure = b);
    _fireSection(
        generation, _service.getFreeBooksByTopic('romance'), (b) => _romance = b);
  }

  bool get _hasAnyRemoteBooks =>
      _popular.isNotEmpty ||
      _trending.isNotEmpty ||
      _archiveClassics.isNotEmpty ||
      _standardEbooks.isNotEmpty ||
      _googleFree.isNotEmpty ||
      _doabBooks.isNotEmpty ||
      _audiobooks.isNotEmpty ||
      _sciFi.isNotEmpty ||
      _mystery.isNotEmpty ||
      _fantasy.isNotEmpty ||
      _history.isNotEmpty ||
      _philosophy.isNotEmpty ||
      _adventure.isNotEmpty ||
      _romance.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top + 74;
    final showcaseSource = _popular.isNotEmpty
        ? _popular
        : (_standardEbooks.isNotEmpty
            ? _standardEbooks
            : (_trending.isNotEmpty ? _trending : _archiveClassics));
    final showcaseBooks = showcaseSource.take(3).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(18, topPad, 18, 120),
        children: [
          Column(
            children: [
              Text(
                _greeting(),
                textAlign: TextAlign.center,
                style: GoogleFonts.newsreader(
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  color: kInk,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Obx(() {
                final count = _service.savedBooks.length;
                return Text(
                  count > 0
                      ? 'You have $count books in your library'
                      : 'Discover timeless classics & modern reads',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: kInk.withValues(alpha: 0.55),
                  ),
                );
              }),
            ],
          ).animate().fadeIn(duration: 280.ms).slideY(begin: 0.08, end: 0),

          const SizedBox(height: 22),

          if (showcaseBooks.isNotEmpty) ...[
            _FannedBookShowcase(books: showcaseBooks)
                .animate()
                .fadeIn(delay: 80.ms, duration: 360.ms)
                .scale(begin: const Offset(0.95, 0.95), end: const Offset(1, 1)),
            const SizedBox(height: 26),
          ],

          Obx(() {
            final saved = _service.savedBooks;
            final downloaded = saved.where((b) => b.isDownloaded).length;
            final finished =
                saved.where((b) => b.readingStatus == 'finished').length;
            final goal = _service.readingGoal.value;
            return Column(
              children: [
                _ReadingStatsCard(
                  savedCount: saved.length,
                  downloadedCount: downloaded,
                  inProgressCount: finished,
                  onTap: widget.onSeeAllLibrary,
                ),
                const SizedBox(height: 12),
                _ReadingGoalCard(
                  finished: finished,
                  goal: goal,
                  onEditGoal: () => _showGoalDialog(context, goal),
                ),
              ],
            );
          }).animate().fadeIn(delay: 140.ms, duration: 320.ms),

          const SizedBox(height: 24),

          Obx(() {
            final started = _service.savedBooks
                .where((b) =>
                    b.readingStatus == 'reading' || b.lastChapterIndex > 0)
                .toList();
            if (started.isEmpty) return const SizedBox.shrink();
            return _BookShelf(title: 'Continue Reading', books: started);
          }),

          if (_pendingSections > 0 && !_hasAnyRemoteBooks)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: CircularProgressIndicator(color: kAccent),
              ),
            ),

          if (_pendingSections == 0 && !_hasAnyRemoteBooks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: kGrouped,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Unable to load books. Check your connection.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14.5),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _load,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),

          if (_popular.isNotEmpty) ...[
            _SectionHeaderRow(
              title: 'Popular Free E-Books',
              subtitle: '${_popular.length} books',
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < math.min(4, _popular.length); i++)
              _EditorialBookRow(book: _popular[i])
                  .animate()
                  .fadeIn(delay: (i * 40).ms, duration: 240.ms)
                  .slideX(begin: 0.03, end: 0),
            const SizedBox(height: 22),
          ],

          if (_trending.isNotEmpty)
            _BookShelf(title: 'Trending on Open Library', books: _trending),
          if (_standardEbooks.isNotEmpty)
            _BookShelf(title: 'Standard Ebooks', books: _standardEbooks),
          if (_archiveClassics.isNotEmpty)
            _BookShelf(title: 'Archive Classics', books: _archiveClassics),
          if (_googleFree.isNotEmpty)
            _BookShelf(title: 'Google Free E-Books', books: _googleFree),
          if (_doabBooks.isNotEmpty)
            _BookShelf(title: 'Open Access Academic', books: _doabBooks),
          if (_audiobooks.isNotEmpty)
            _BookShelf(title: 'Free Audiobooks', books: _audiobooks),
          if (_romance.isNotEmpty)
            _BookShelf(title: 'Romance & Drama', books: _romance),
          if (_sciFi.isNotEmpty)
            _BookShelf(title: 'Science Fiction & Space', books: _sciFi),
          if (_mystery.isNotEmpty)
            _BookShelf(title: 'Mystery & Thrillers', books: _mystery),
          if (_fantasy.isNotEmpty)
            _BookShelf(title: 'Fantasy & Magic', books: _fantasy),
          if (_history.isNotEmpty)
            _BookShelf(title: 'History & Biographies', books: _history),
          if (_philosophy.isNotEmpty)
            _BookShelf(title: 'Philosophy & Classics', books: _philosophy),
          if (_adventure.isNotEmpty)
            _BookShelf(title: 'Adventure & Epics', books: _adventure),
        ],
      ),
    );
  }

  void _showGoalDialog(BuildContext context, int currentGoal) {
    final ctrl = TextEditingController(text: '$currentGoal');
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: kGrouped,
        title: const Text('Yearly Reading Goal'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Number of books',
            hintText: 'e.g. 12',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final parsed = int.tryParse(ctrl.text.trim());
              if (parsed != null && parsed > 0) {
                _service.setReadingGoal(parsed);
              }
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _FannedBookShowcase extends StatelessWidget {
  const _FannedBookShowcase({required this.books});
  final List<Book> books;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 205,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (books.length > 1)
            Transform.translate(
              offset: const Offset(-72, 10),
              child: Transform.rotate(
                angle: -0.10,
                child: _ShowcaseCover(book: books[1], width: 112, height: 164),
              ),
            ),
          if (books.length > 2)
            Transform.translate(
              offset: const Offset(72, 10),
              child: Transform.rotate(
                angle: 0.10,
                child: _ShowcaseCover(book: books[2], width: 112, height: 164),
              ),
            ),
          Transform.translate(
            offset: const Offset(0, -4),
            child: _ShowcaseCover(
              book: books[0],
              width: 128,
              height: 186,
              elevated: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShowcaseCover extends StatelessWidget {
  const _ShowcaseCover({
    required this.book,
    required this.width,
    required this.height,
    this.elevated = false,
  });
  final Book book;
  final double width;
  final double height;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: GestureDetector(
        onTap: () => Get.to(() => BookDetailScreen(book: book)),
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: elevated ? 0.65 : 0.45),
                blurRadius: elevated ? 22 : 14,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: book.coverUrl != null
                ? CachedNetworkImage(
                    imageUrl: book.coverUrl!,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => Container(color: Colors.black12),
                  )
                : _FallbackCover(book: book),
          ),
        ),
      ),
    );
  }
}

class _ReadingStatsCard extends StatelessWidget {
  const _ReadingStatsCard({
    required this.savedCount,
    required this.downloadedCount,
    required this.inProgressCount,
    required this.onTap,
  });

  final int savedCount;
  final int downloadedCount;
  final int inProgressCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: kGrouped,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kInk.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            _StatTile(value: '$savedCount', label: 'Saved'),
            _StatDivider(),
            _StatTile(value: '$downloadedCount', label: 'Offline'),
            _StatDivider(),
            _StatTile(value: '$inProgressCount', label: 'Finished'),
          ],
        ),
      ),
    );
  }
}

class _ReadingGoalCard extends StatelessWidget {
  const _ReadingGoalCard({
    required this.finished,
    required this.goal,
    required this.onEditGoal,
  });

  final int finished;
  final int goal;
  final VoidCallback onEditGoal;

  @override
  Widget build(BuildContext context) {
    final pct = goal > 0 ? (finished / goal).clamp(0.0, 1.0) : 0.0;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onEditGoal,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: kGrouped,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kInk.withValues(alpha: 0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.flag_rounded, size: 16, color: kAccent),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Reading Challenge',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  '$finished / $goal books',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: kInk.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 6,
                backgroundColor: kInk.withValues(alpha: 0.08),
                color: kAccent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: GoogleFonts.newsreader(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: kInk,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: kInk.withValues(alpha: 0.55),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      color: kInk.withValues(alpha: 0.08),
    );
  }
}

class _SectionHeaderRow extends StatelessWidget {
  const _SectionHeaderRow({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.newsreader(
              fontSize: 21,
              fontWeight: FontWeight.w600,
              color: kInk,
            ),
          ),
        ),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 12.5,
            color: kInk.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }
}

String _bookSourceBadge(Book book) {
  final src = book.source.toLowerCase();
  if (book.audioListenUrl != null && book.audioListenUrl!.isNotEmpty) {
    return 'Audiobook';
  }
  if (src.contains('standard')) return 'Standard Ebooks';
  if (src.contains('google')) return 'Google Books';
  if (src.contains('doab')) return 'DOAB';
  if (src.contains('archive') || book.id.startsWith('ia_')) {
    return 'Internet Archive';
  }
  if (book.isFreeReadable) return 'Free E-Book';
  return 'Open Library';
}

class _EditorialBookRow extends StatelessWidget {
  const _EditorialBookRow({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PressScale(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Get.to(() => BookDetailScreen(book: book)),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: kGrouped,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kInk.withValues(alpha: 0.07)),
            ),
            child: Row(
              children: [
                Hero(
                  tag: 'book_${book.id}',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: book.coverUrl != null
                        ? CachedNetworkImage(
                            imageUrl: book.coverUrl!,
                            width: 52,
                            height: 76,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            width: 52,
                            height: 76,
                            color: Colors.black12,
                            child: const Icon(Icons.menu_book_rounded,
                                color: kAccent),
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.newsreader(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: kInk,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'by ${book.authorText}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: kInk.withValues(alpha: 0.55),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            book.audioListenUrl != null &&
                                    book.audioListenUrl!.isNotEmpty
                                ? Icons.headphones_rounded
                                : (book.isFreeReadable
                                    ? Icons.auto_stories_rounded
                                    : Icons.open_in_new_rounded),
                            size: 13,
                            color: kAccentDeep,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _bookSourceBadge(book),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: kAccentDeep,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Read Now',
                  onPressed: () => book.isFreeReadable
                      ? Get.to(() => BookReaderScreen(book: book))
                      : Get.to(() => BookDetailScreen(book: book)),
                  icon: Icon(
                    Icons.chevron_right_rounded,
                    color: kInk.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BookShelf extends StatelessWidget {
  const _BookShelf({required this.title, required this.books});
  final String title;
  final List<Book> books;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.newsreader(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: kInk,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 222,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: books.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, idx) => _BookCard(book: books[idx]),
            ),
          ),
        ],
      ),
    );
  }
}

class _BookCard extends StatelessWidget {
  const _BookCard({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Get.to(() => BookDetailScreen(book: book)),
        child: SizedBox(
          width: 118,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: book.coverUrl != null
                    ? CachedNetworkImage(
                        imageUrl: book.coverUrl!,
                        width: 118,
                        height: 166,
                        fit: BoxFit.cover,
                        placeholder: (_, __) =>
                            Container(color: Colors.black12),
                        errorWidget: (_, __, ___) => _FallbackCover(book: book),
                      )
                    : _FallbackCover(book: book),
              ),
              const SizedBox(height: 7),
              Text(
                book.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600),
              ),
              Text(
                book.authorText,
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
      ),
    );
  }
}

class _FallbackCover extends StatelessWidget {
  const _FallbackCover({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 118,
      height: 166,
      padding: const EdgeInsets.all(10),
      color: kInk.withValues(alpha: 0.08),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.menu_book_rounded, color: kAccent, size: 30),
          const SizedBox(height: 8),
          Text(
            book.title,
            maxLines: 3,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _BooksGenresTab extends StatefulWidget {
  const _BooksGenresTab({super.key});

  @override
  State<_BooksGenresTab> createState() => _BooksGenresTabState();
}

class _BooksGenresTabState extends State<_BooksGenresTab> {
  final _service = Get.find<BooksService>();
  static const _genres = [
    'Fiction',
    'Science Fiction',
    'Fantasy',
    'History',
    'Philosophy',
    'Mystery',
    'Biography',
    'Programming',
    'Poetry',
    'Adventure',
  ];

  String _selected = _genres.first;
  int _generation = 0;
  int _pending = 0;
  List<Book> _books = [];

  @override
  void initState() {
    super.initState();
    _load(_selected);
  }

  void _appendUnique(int gen, Future<List<Book>> future) {
    _pending++;
    future.then((list) {
      if (!mounted || gen != _generation) return;
      final seen = _books.map((b) => b.id).toSet();
      final fresh = list.where((b) => seen.add(b.id)).toList();
      setState(() {
        _books = [..._books, ...fresh];
        _pending = math.max(0, _pending - 1);
      });
    }).catchError((_) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _pending = math.max(0, _pending - 1);
      });
    });
  }

  void _load(String genre) {
    final gen = ++_generation;
    final topic = genre.toLowerCase();
    setState(() {
      _selected = genre;
      _books = [];
      _pending = 0;
    });
    _appendUnique(gen, _service.getFreeBooksByTopic(topic));
    _appendUnique(gen, _service.getOpenLibrarySubject(topic));
    _appendUnique(gen, _service.getGoogleFreeBooks(topic));
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top + 74;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: topPad),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            itemCount: _genres.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, idx) {
              final g = _genres[idx];
              final active = g == _selected;
              return InkWell(
                borderRadius: BorderRadius.circular(100),
                onTap: () => _load(g),
                child: AnimatedContainer(
                  duration: 180.ms,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active ? kInk : kInk.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    g,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: _books.isEmpty && _pending > 0
              ? const Center(child: CircularProgressIndicator(color: kAccent))
              : _books.isEmpty
                  ? Center(
                      child: Text(
                        'No books found for $_selected',
                        style: TextStyle(color: kInk.withValues(alpha: 0.55)),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
                      itemCount: _books.length + (_pending > 0 ? 1 : 0),
                      itemBuilder: (context, idx) {
                        if (idx >= _books.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: CircularProgressIndicator(color: kAccent),
                            ),
                          );
                        }
                        return _EditorialBookRow(book: _books[idx])
                            .animate()
                            .fadeIn(
                              delay: (idx * 25).clamp(0, 250).ms,
                              duration: 220.ms,
                            );
                      },
                    ),
        ),
      ],
    );
  }
}

class _BooksSearchTab extends StatefulWidget {
  const _BooksSearchTab({super.key});

  @override
  State<_BooksSearchTab> createState() => _BooksSearchTabState();
}

class _BooksSearchTabState extends State<_BooksSearchTab> {
  final _service = Get.find<BooksService>();
  final _ctrl = TextEditingController();
  static const _pageSize = 20;

  static const _sourceFilters = [
    'All',
    'Open Library',
    'Internet Archive',
    'Google Books',
    'DOAB',
  ];

  static const _topicChips = [
    'Fiction',
    'Science',
    'History',
    'Philosophy',
    'Technology',
    'Mystery',
    'Fantasy',
    'Biography',
  ];

  int _sourceFilter = 0;
  String? _activeTopic;
  int _pending = 0;
  int _generation = 0;
  int _page = 1;
  int _visibleCount = _pageSize;
  String _lastQuery = '';
  List<Book> _results = [];

  void _appendSearchResults(int gen, Future<List<Book>> future) {
    _pending++;
    future.then((items) {
      if (!mounted || gen != _generation) return;
      final seen = _results.map((b) => b.id).toSet();
      final fresh = items.where((b) => seen.add(b.id)).toList();
      setState(() {
        _results = [..._results, ...fresh];
        _pending = math.max(0, _pending - 1);
      });
    }).catchError((_) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _pending = math.max(0, _pending - 1);
      });
    });
  }

  void _search(String query, {bool resetPage = true}) {
    final q = query.trim();
    if (q.isEmpty) return;
    final gen = ++_generation;
    setState(() {
      _lastQuery = q;
      if (resetPage) {
        _page = 1;
        _visibleCount = _pageSize;
        _results = [];
      }
      _pending = 0;
    });

    _appendSearchResults(
      gen,
      _service.searchOpenLibrary(q, limit: 24 * _page),
    );
    _appendSearchResults(
      gen,
      _service.searchArchiveBooks(q, rows: 15 * _page),
    );
    if (resetPage) {
      _appendSearchResults(gen, _service.getGoogleFreeBooks(q));
      _appendSearchResults(gen, _service.getDoabBooks(q));
    }
  }

  void _loadNextPage(int filteredLength) {
    if (_visibleCount < filteredLength) {
      setState(() {
        _visibleCount += _pageSize;
      });
      return;
    }
    if (_lastQuery.isNotEmpty && _pending == 0) {
      setState(() {
        _page++;
        _visibleCount += _pageSize;
      });
      _search(_lastQuery, resetPage: false);
    }
  }

  bool _matchesSource(Book b) {
    final src = b.source.toLowerCase();
    return switch (_sourceFilter) {
      1 => src.contains('openlibrary') && !b.id.startsWith('ia_'),
      2 => src.contains('archive') || b.id.startsWith('ia_'),
      3 => src.contains('google'),
      4 => src.contains('doab'),
      _ => true,
    };
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top + 74;
    final filtered = _results.where(_matchesSource).toList();
    final displayed = filtered.take(_visibleCount).toList();
    final hasMore =
        _visibleCount < filtered.length || (_lastQuery.isNotEmpty && _results.length >= 20);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: topPad),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: TextField(
            controller: _ctrl,
            textInputAction: TextInputAction.search,
            onSubmitted: (val) {
              setState(() => _activeTopic = null);
              _search(val);
            },
            decoration: InputDecoration(
              hintText: 'Title, author, ISBN, or topic…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _ctrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _ctrl.clear();
                        setState(() {
                          _activeTopic = null;
                          _lastQuery = '';
                          _results = [];
                        });
                      },
                    )
                  : null,
              filled: true,
              fillColor: kGrouped,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              for (var i = 0; i < _sourceFilters.length; i++) ...[
                _FilterPill(
                  label: _sourceFilters[i],
                  active: _sourceFilter == i,
                  onTap: () => setState(() => _sourceFilter = i),
                ),
                if (i < _sourceFilters.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              for (var i = 0; i < _topicChips.length; i++) ...[
                _FilterPill(
                  label: _topicChips[i],
                  active: _activeTopic == _topicChips[i],
                  subtle: true,
                  onTap: () {
                    final topic = _topicChips[i];
                    _ctrl.text = topic;
                    setState(() => _activeTopic = topic);
                    _search(topic);
                  },
                ),
                if (i < _topicChips.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: displayed.isEmpty && _pending > 0
              ? const Center(child: CircularProgressIndicator(color: kAccent))
              : displayed.isEmpty
                  ? Center(
                      child: Text(
                        _lastQuery.isEmpty
                            ? 'Search Open Library, Archive, Google Books & DOAB'
                            : 'No matching books found',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: kInk.withValues(alpha: 0.55)),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
                      itemCount: displayed.length + (hasMore || _pending > 0 ? 1 : 0),
                      itemBuilder: (context, idx) {
                        if (idx >= displayed.length) {
                          if (_pending > 0) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: CircularProgressIndicator(color: kAccent),
                              ),
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Center(
                              child: OutlinedButton(
                                onPressed: () => _loadNextPage(filtered.length),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: kInk,
                                  shape: const StadiumBorder(),
                                ),
                                child: const Text('Load more results'),
                              ),
                            ),
                          );
                        }
                        return _EditorialBookRow(book: displayed[idx]);
                      },
                    ),
        ),
      ],
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.active,
    required this.onTap,
    this.subtle = false,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(100),
      onTap: onTap,
      child: AnimatedContainer(
        duration: 180.ms,
        padding: EdgeInsets.symmetric(
          horizontal: subtle ? 12 : 14,
          vertical: subtle ? 6 : 8,
        ),
        decoration: BoxDecoration(
          color: active
              ? (subtle ? kAccent : kInk)
              : kInk.withValues(alpha: subtle ? 0.05 : 0.08),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: subtle ? 12 : 12.5,
            fontWeight: FontWeight.w600,
            color: active
                ? (subtle ? kInk : Colors.white)
                : Colors.black87,
          ),
        ),
      ),
    );
  }
}

class _BooksLibraryTab extends StatelessWidget {
  const _BooksLibraryTab({super.key});

  @override
  Widget build(BuildContext context) {
    final service = Get.find<BooksService>();
    final topPad = MediaQuery.of(context).padding.top + 74;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: topPad),
        Expanded(
          child: Obx(() {
            final books = service.savedBooks;
            if (books.isEmpty) {
              return Center(
                child: Text(
                  'No saved or downloaded books yet.\nBookmark or download a book to see it here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kInk.withValues(alpha: 0.55)),
                ),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
              itemCount: books.length,
              itemBuilder: (context, idx) {
                final b = books[idx];
                return Dismissible(
                  key: ValueKey(b.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.delete_outline_rounded,
                        color: Colors.redAccent),
                  ),
                  onDismissed: (_) => service.removeFromLibrary(b.id),
                  child: _EditorialBookRow(book: b),
                );
              },
            );
          }),
        ),
      ],
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final _BookNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: TVFocusWrapper(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(100),
            color:
                selected ? kInk.withValues(alpha: 0.08) : Colors.transparent,
          ),
          child: Row(
            children: [
              Icon(
                selected ? item.activeIcon : item.icon,
                color: selected ? kInk : Colors.grey[500],
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                item.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? kInk : Colors.grey[500],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarSwitchButton extends StatelessWidget {
  const _SidebarSwitchButton({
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
              Text(
                label,
                style: const TextStyle(
                  color: kInk,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
