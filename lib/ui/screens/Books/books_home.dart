import 'dart:math' as math;
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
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
    _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    _NavItem(Icons.explore_outlined, Icons.explore_rounded, 'Explore'),
    _NavItem(Icons.search_outlined, Icons.search_rounded, 'Search'),
    _NavItem(Icons.bookmarks_outlined, Icons.bookmarks_rounded, 'Library'),
  ];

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

    return Theme(
      data: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D0D10),
        colorScheme: const ColorScheme.dark(
          primary: kAccent,
          secondary: kAccentDeep,
          surface: Color(0xFF16161B),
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
          backgroundColor: const Color(0xFF0D0D10),
          extendBody: !isWide,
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
              : AnimatedSwitcher(
                  duration: 240.ms,
                  switchInCurve: Curves.easeOutCubic,
                  child: page,
                ),
          bottomNavigationBar: isWide ? null : _buildGlassBottomBar(),
        ),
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
                  _SidebarTile(
                    item: _navItems[i],
                    selected: _selectedIndex == i,
                    onTap: () => setState(() => _selectedIndex = i),
                  ),
                _SidebarTile(
                  item: const _NavItem(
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
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

class _BooksDiscoverTab extends StatefulWidget {
  const _BooksDiscoverTab({super.key, required this.onSeeAllLibrary});
  final VoidCallback onSeeAllLibrary;

  @override
  State<_BooksDiscoverTab> createState() => _BooksDiscoverTabState();
}

class _BooksDiscoverTabState extends State<_BooksDiscoverTab> {
  final _service = Get.find<BooksService>();
  bool _loading = true;
  String? _error;
  List<Book> _popular = [];
  List<Book> _trending = [];
  List<Book> _audiobooks = [];
  List<Book> _sciFi = [];
  List<Book> _mystery = [];
  List<Book> _psychology = [];
  List<Book> _history = [];
  List<Book> _philosophy = [];
  List<Book> _programming = [];
  List<Book> _modern = [];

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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.getPopularFreeBooks().catchError((_) => <Book>[]),
        _service.getTrendingOpenLibrary().catchError((_) => <Book>[]),
        _service.getFreeAudiobooks().catchError((_) => <Book>[]),
        _service.getFreeBooksByTopic('science fiction').catchError((_) => <Book>[]),
        _service.getFreeBooksByTopic('mystery').catchError((_) => <Book>[]),
        _service.getOpenLibrarySubject('psychology').catchError((_) => <Book>[]),
        _service.getOpenLibrarySubject('history').catchError((_) => <Book>[]),
        _service.getFreeBooksByTopic('philosophy').catchError((_) => <Book>[]),
        _service.getOpenLibrarySubject('programming').catchError((_) => <Book>[]),
        _service.getOpenLibrarySubject('fiction').catchError((_) => <Book>[]),
      ]);
      if (!mounted) return;
      final anyLoaded = results.any((list) => list.isNotEmpty);
      setState(() {
        _popular = results[0];
        _trending = results[1];
        _audiobooks = results[2];
        _sciFi = results[3];
        _mystery = results[4];
        _psychology = results[5];
        _history = results[6];
        _philosophy = results[7];
        _programming = results[8];
        _modern = results[9];
        _error =
            anyLoaded ? null : 'Unable to load books. Check your connection.';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load books';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top + 18;
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: kAccent));
    }
    if (_error != null && _popular.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }

    final showcaseBooks = _popular.take(3).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(18, topPad, 18, 120),
        children: [
          // Editorial Oku-style greeting header
          Column(
            children: [
              Text(
                _greeting(),
                textAlign: TextAlign.center,
                style: GoogleFonts.newsreader(
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Obx(() {
                final count = _service.savedBooks.length;
                return Text(
                  count > 0
                      ? "You have $count books in your library"
                      : "Discover timeless classics & modern reads",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                );
              }),
            ],
          ).animate().fadeIn(duration: 280.ms).slideY(begin: 0.08, end: 0),

          const SizedBox(height: 22),

          // Fanned 3-book showcase (inspired by Oku)
          if (showcaseBooks.isNotEmpty)
            _FannedBookShowcase(books: showcaseBooks)
                .animate()
                .fadeIn(delay: 80.ms, duration: 360.ms)
                .scale(begin: const Offset(0.95, 0.95), end: const Offset(1, 1)),

          const SizedBox(height: 26),

          // Reading Stats & Yearly Goal card (openreads + Oku inspired)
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

          // Continue Reading rail (BulBul)
          Obx(() {
            final started = _service.savedBooks
                .where((b) =>
                    b.readingStatus == 'reading' || b.lastChapterIndex > 0)
                .toList();
            if (started.isEmpty) return const SizedBox.shrink();
            return _BookShelf(title: 'Continue Reading', books: started);
          }),

          // Editorial "To Read / Popular" list cards (Oku-style)
          if (_popular.isNotEmpty) ...[
            _SectionHeaderRow(
              title: 'Popular Free E-Books',
              subtitle: '${_popular.length} books',
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < math.min(4, _popular.length); i++)
              _EditorialBookRow(book: _popular[i])
                  .animate()
                  .fadeIn(delay: (160 + i * 50).ms, duration: 280.ms)
                  .slideX(begin: 0.04, end: 0),
          ],

          const SizedBox(height: 22),
          if (_trending.isNotEmpty)
            _BookShelf(title: 'Trending Today', books: _trending),
          if (_audiobooks.isNotEmpty)
            _BookShelf(title: 'Free Audiobooks (LibriVox)', books: _audiobooks),
          if (_modern.isNotEmpty)
            _BookShelf(title: 'Open Library Picks', books: _modern),
          if (_sciFi.isNotEmpty)
            _BookShelf(title: 'Science Fiction & Space', books: _sciFi),
          if (_mystery.isNotEmpty)
            _BookShelf(title: 'Mystery & Thrillers', books: _mystery),
          if (_psychology.isNotEmpty)
            _BookShelf(title: 'Self-Help & Psychology', books: _psychology),
          if (_history.isNotEmpty)
            _BookShelf(title: 'History & Biographies', books: _history),
          if (_philosophy.isNotEmpty)
            _BookShelf(title: 'Philosophy & Classics', books: _philosophy),
          if (_programming.isNotEmpty)
            _BookShelf(title: 'Programming & Tech', books: _programming),
        ],
      ),
    );
  }

  void _showGoalDialog(BuildContext context, int currentGoal) {
    final ctrl = TextEditingController(text: '$currentGoal');
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A20),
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
                    placeholder: (_, __) => Container(color: Colors.white10),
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
          color: const Color(0xFF16161B),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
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
          color: const Color(0xFF16161B),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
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
                    color: Colors.white.withValues(alpha: 0.6),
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
                backgroundColor: Colors.white.withValues(alpha: 0.08),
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
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.55),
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
      color: Colors.white.withValues(alpha: 0.08),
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
              color: Colors.white,
            ),
          ),
        ),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 12.5,
            color: Colors.white.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }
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
              color: const Color(0xFF16161B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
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
                            color: Colors.white10,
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
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'by ${book.authorText}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            book.isFreeReadable
                                ? Icons.auto_stories_rounded
                                : Icons.open_in_new_rounded,
                            size: 13,
                            color: kAccent,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            book.isFreeReadable ? 'Free E-Book' : 'Open Library',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: kAccent,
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
                    color: Colors.white.withValues(alpha: 0.5),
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
              color: Colors.white,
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
                            Container(color: Colors.white10),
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
                  color: Colors.white.withValues(alpha: 0.55),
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
      color: Colors.white.withValues(alpha: 0.08),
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
  bool _loading = true;
  List<Book> _books = [];

  @override
  void initState() {
    super.initState();
    _load(_selected);
  }

  Future<void> _load(String genre) async {
    setState(() {
      _selected = genre;
      _loading = true;
    });
    try {
      final res = await Future.wait([
        _service
            .getFreeBooksByTopic(genre.toLowerCase())
            .catchError((_) => <Book>[]),
        _service
            .getOpenLibrarySubject(genre.toLowerCase())
            .catchError((_) => <Book>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _books = [...res[0], ...res[1]];
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top + 18;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(18, topPad, 18, 12),
          child: Text(
            'Explore',
            style: GoogleFonts.newsreader(
              fontSize: 32,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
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
                    color: active
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    g,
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
        const SizedBox(height: 14),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kAccent))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
                  itemCount: _books.length,
                  itemBuilder: (context, idx) => _EditorialBookRow(
                    book: _books[idx],
                  )
                      .animate()
                      .fadeIn(delay: (idx * 25).clamp(0, 250).ms, duration: 220.ms),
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
  int _filter = 0; // 0: All, 1: Free E-Books, 2: Open Library
  bool _loading = false;
  List<Book> _results = [];

  Future<void> _search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        _service.searchFreeBooks(q).catchError((_) => <Book>[]),
        _service.searchArchiveBooks(q).catchError((_) => <Book>[]),
        _service.searchOpenLibrary(q).catchError((_) => <Book>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _results = [...res[0], ...res[1], ...res[2]];
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top + 18;
    final filtered = _results.where((b) {
      if (_filter == 1) return b.isFreeReadable;
      if (_filter == 2) return b.source == 'openlibrary';
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(18, topPad, 18, 12),
          child: Text(
            'Search',
            style: GoogleFonts.newsreader(
              fontSize: 32,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: TextField(
            controller: _ctrl,
            textInputAction: TextInputAction.search,
            onSubmitted: _search,
            decoration: InputDecoration(
              hintText: 'Title, author, ISBN, or topic…',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: const Color(0xFF16161B),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              _FilterPill(
                label: 'All',
                active: _filter == 0,
                onTap: () => setState(() => _filter = 0),
              ),
              const SizedBox(width: 8),
              _FilterPill(
                label: 'Free Downloadable',
                active: _filter == 1,
                onTap: () => setState(() => _filter = 1),
              ),
              const SizedBox(width: 8),
              _FilterPill(
                label: 'Open Library',
                active: _filter == 2,
                onTap: () => setState(() => _filter = 2),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kAccent))
              : filtered.isEmpty
                  ? Center(
                      child: Text(
                        _ctrl.text.isEmpty
                            ? 'Search millions of free & catalog books'
                            : 'No matching books found',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55)),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
                      itemCount: filtered.length,
                      itemBuilder: (context, idx) =>
                          _EditorialBookRow(book: filtered[idx]),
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
  });
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(100),
      onTap: onTap,
      child: AnimatedContainer(
        duration: 180.ms,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: active ? Colors.black : Colors.white70,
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
    final topPad = MediaQuery.of(context).padding.top + 18;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(18, topPad, 18, 12),
          child: Text(
            'Library',
            style: GoogleFonts.newsreader(
              fontSize: 32,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
        Expanded(
          child: Obx(() {
            final books = service.savedBooks;
            if (books.isEmpty) {
              return Center(
                child: Text(
                  'No saved or downloaded books yet.\nBookmark or download a book to see it here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.55)),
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

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const _NavItem(this.icon, this.activeIcon, this.label);
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final _NavItem item;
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
            color: selected
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.transparent,
          ),
          child: Row(
            children: [
              Icon(
                selected ? item.activeIcon : item.icon,
                color: selected ? Colors.white : Colors.grey[500],
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                item.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : Colors.grey[500],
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
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: kAccent, size: 17),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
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
