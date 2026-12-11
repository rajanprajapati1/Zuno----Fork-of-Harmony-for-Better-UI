import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:zuno/ui/screens/Settings/settings_screen.dart';
import 'package:zuno/ui/widgets/motion.dart';

/// Spotify-style gesture-driven left drawer (swipe from left edge — no
/// hamburger button) showing profile, Music / Movies / Books mode switchers,
/// Settings, and Sign Out.
class ZunoAppDrawer extends StatelessWidget {
  const ZunoAppDrawer({
    super.key,
    required this.currentMode,
    this.onExplore,
    this.onRecents,
  });

  /// 'music' | 'movies' | 'books'
  final String currentMode;
  final VoidCallback? onExplore;
  final VoidCallback? onRecents;

  /// Enables mouse click-and-drag from the left edge on desktop in addition
  /// to touch edge-swipes on mobile.
  static Widget edgeDetector({required Widget child}) {
    return Builder(
      builder: (ctx) => Stack(
        children: [
          child,
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 28,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragUpdate: (d) {
                if (d.delta.dx > 5) Scaffold.of(ctx).openDrawer();
              },
            ),
          ),
        ],
      ),
    );
  }

  void _closeDrawer(BuildContext context) {
    final sync = ZunoSyncDrawerScope.maybeOf(context);
    if (sync != null) {
      sync.close();
    } else {
      Navigator.of(context).pop();
    }
  }

  void _switchMode(BuildContext context, String mode) {
    _closeDrawer(context);
    if (currentMode == mode) return;
    Hive.box('AppPrefs').put('appMode', mode);
    Get.offAllNamed('/');
  }

  @override
  Widget build(BuildContext context) {
    final user =
        Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser;
    final prefs = Hive.box('AppPrefs');
    final rawName = user?.displayName?.trim();
    final displayName = (rawName != null && rawName.isNotEmpty)
        ? rawName
        : (user?.email?.split('@').first ?? 'Zuno');
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'Z';
    final subLabel = user?.email ??
        (prefs.get('isDemoSession') == true ? 'Demo session' : 'View profile');

    return Drawer(
      width: 300,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Profile header (exact Spotify drawer layout)
            InkWell(
              onTap: () {
                _closeDrawer(context);
                SettingsScreen.open(context, isMovies: currentMode == 'movies');
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: const Color(0xFFE06D3B),
                      child: Text(
                        initial,
                        style: const TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.55),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ).animate().fadeIn(duration: 200.ms).slideX(begin: -0.06, end: 0),
            Divider(
              height: 1,
              thickness: 0.6,
              color: Colors.white.withValues(alpha: 0.08),
            ),

            // Mode switchers row (circular avatars matching Spotify account row)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              child: Row(
                children: [
                  _ModeBubble(
                    icon: Icons.music_note_rounded,
                    label: 'Music',
                    color: const Color(0xFF1ED760),
                    active: currentMode == 'music',
                    onTap: () => _switchMode(context, 'music'),
                  ),
                  const SizedBox(width: 14),
                  _ModeBubble(
                    icon: Icons.movie_rounded,
                    label: 'Movies',
                    color: const Color(0xFFE50914),
                    active: currentMode == 'movies',
                    onTap: () => _switchMode(context, 'movies'),
                  ),
                  const SizedBox(width: 14),
                  _ModeBubble(
                    icon: Icons.menu_book_rounded,
                    label: 'Books',
                    color: const Color(0xFFF3C307),
                    active: currentMode == 'books',
                    onTap: () => _switchMode(context, 'books'),
                  ),
                  const SizedBox(width: 14),
                  _ModeBubble(
                    icon: Icons.podcasts_rounded,
                    label: 'Podcasts',
                    color: const Color(0xFF9B6BFF),
                    active: currentMode == 'podcasts',
                    onTap: () => _switchMode(context, 'podcasts'),
                  ),
                  const SizedBox(width: 14),
                  _ModeBubble(
                    icon: Icons.play_circle_filled_rounded,
                    label: 'ZunoTube',
                    color: const Color(0xFFFF0033),
                    active: currentMode == 'zunotube',
                    onTap: () => _switchMode(context, 'zunotube'),
                  ),
                ],
              ),
            ).animate().fadeIn(delay: 50.ms, duration: 220.ms).slideX(begin: -0.06, end: 0),

            const SizedBox(height: 4),
            if (onExplore != null)
              _DrawerMenuTile(
                icon: Icons.bolt_rounded,
                label: "What's new",
                onTap: () {
                  _closeDrawer(context);
                  onExplore!();
                },
              ).animate().fadeIn(delay: 90.ms, duration: 220.ms).slideX(begin: -0.05, end: 0),
            if (onRecents != null)
              _DrawerMenuTile(
                icon: Icons.history_rounded,
                label: 'Recents',
                onTap: () {
                  _closeDrawer(context);
                  onRecents!();
                },
              ).animate().fadeIn(delay: 120.ms, duration: 220.ms).slideX(begin: -0.05, end: 0),
            _DrawerMenuTile(
              icon: Icons.settings_outlined,
              label: 'Settings and privacy',
              onTap: () {
                _closeDrawer(context);
                SettingsScreen.open(context, isMovies: currentMode == 'movies');
              },
            ).animate().fadeIn(delay: 150.ms, duration: 220.ms).slideX(begin: -0.05, end: 0),
            const Spacer(),
            Divider(
              height: 1,
              thickness: 0.6,
              color: Colors.white.withValues(alpha: 0.08),
            ),
            _DrawerMenuTile(
              icon: Icons.logout_rounded,
              label: 'Log out',
              onTap: () {
                _closeDrawer(context);
                SessionGuard.confirmLogout();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _ModeBubble extends StatelessWidget {
  const _ModeBubble({
    required this.icon,
    required this.label,
    required this.color,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: active ? Colors.white : Colors.transparent,
                width: 2,
              ),
            ),
            child: CircleAvatar(
              radius: 22,
              backgroundColor: active
                  ? color
                  : Colors.white.withValues(alpha: 0.1),
              child: Icon(
                icon,
                size: 21,
                color: active ? Colors.black : Colors.white70,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? Colors.white : Colors.white60,
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerMenuTile extends StatelessWidget {
  const _DrawerMenuTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      leading: Icon(icon, color: Colors.white, size: 24),
      title: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      onTap: onTap,
    );
  }
}

/// Smoothly slides and scales the main screen body aside when the left
/// [ZunoAppDrawer] opens, and restores it to full-screen when closed.
class ZunoSlideBody extends StatelessWidget {
  const ZunoSlideBody({
    super.key,
    required this.isOpen,
    required this.child,
  });

  final bool isOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Motion.medium,
      curve: Motion.curve,
      transform: Matrix4.identity()
        ..translateByDouble(
          isOpen ? 260.0 : 0.0,
          isOpen ? 16.0 : 0.0,
          0.0,
          1.0,
        )
        ..scaleByDouble(
          isOpen ? 0.92 : 1.0,
          isOpen ? 0.92 : 1.0,
          1.0,
          1.0,
        ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(isOpen ? 24 : 0),
        child: child,
      ),
    );
  }
}

/// Inherited scope exposed by [ZunoSyncDrawerHost] so [ZunoAppDrawer] can
/// open/close the synchronized drawer without popping navigation routes.
class ZunoSyncDrawerScope extends InheritedWidget {
  const ZunoSyncDrawerScope({
    super.key,
    required this.open,
    required this.close,
    required this.toggle,
    required super.child,
  });

  final VoidCallback open;
  final VoidCallback close;
  final VoidCallback toggle;

  static ZunoSyncDrawerScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ZunoSyncDrawerScope>();

  @override
  bool updateShouldNotify(ZunoSyncDrawerScope oldWidget) => false;
}

/// ChatGPT / Claude mobile-style synchronized push drawer:
/// dragging from the left edge moves both the drawer and the main screen
/// finger-for-finger in real time, and releasing snaps smoothly.
class ZunoSyncDrawerHost extends StatefulWidget {
  const ZunoSyncDrawerHost({
    super.key,
    required this.drawer,
    required this.child,
    this.drawerWidth = 285.0,
    this.enabled = true,
  });

  final Widget drawer;
  final Widget child;
  final double drawerWidth;
  final bool enabled;

  @override
  State<ZunoSyncDrawerHost> createState() => _ZunoSyncDrawerHostState();
}

class _ZunoSyncDrawerHostState extends State<ZunoSyncDrawerHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _drawerSlide;
  late final Animation<double> _scrimFade;
  final ValueNotifier<bool> _isOpen = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..addListener(_syncOpenFlag);
    _drawerSlide = Tween<Offset>(
      begin: const Offset(-0.22, 0),
      end: Offset.zero,
    ).animate(_controller);
    _scrimFade = Tween<double>(begin: 0.0, end: 0.28).animate(_controller);
  }

  void _syncOpenFlag() {
    final open = _controller.value > 0.001;
    if (_isOpen.value != open) _isOpen.value = open;
  }

  @override
  void dispose() {
    _controller.removeListener(_syncOpenFlag);
    _controller.dispose();
    _isOpen.dispose();
    super.dispose();
  }

  void _open() {
    if (!widget.enabled) return;
    _controller.animateTo(1.0, curve: Curves.easeOutCubic);
  }

  void _close() {
    _controller.animateTo(0.0, curve: Curves.easeOutCubic);
  }

  void _toggle() {
    if (_controller.value > 0.5) {
      _close();
    } else {
      _open();
    }
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    _controller.value =
        (_controller.value + details.delta.dx / widget.drawerWidth)
            .clamp(0.0, 1.0);
  }

  void _onDragEnd(DragEndDetails details) {
    if (!widget.enabled) return;
    final vx = details.velocity.pixelsPerSecond.dx;
    if (vx > 350 || (vx.abs() <= 350 && _controller.value > 0.42)) {
      _open();
    } else {
      _close();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    final bodyStack = RepaintBoundary(
      child: Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: ValueListenableBuilder<bool>(
              valueListenable: _isOpen,
              builder: (context, open, child) => IgnorePointer(
                ignoring: !open,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _close,
                  onHorizontalDragUpdate: _onDragUpdate,
                  onHorizontalDragEnd: _onDragEnd,
                  child: child,
                ),
              ),
              child: FadeTransition(
                opacity: _scrimFade,
                child: const ColoredBox(color: Colors.black),
              ),
            ),
          ),
        ],
      ),
    );

    return ZunoSyncDrawerScope(
      open: _open,
      close: _close,
      toggle: _toggle,
      child: ValueListenableBuilder<bool>(
        valueListenable: _isOpen,
        builder: (context, open, child) => PopScope(
          canPop: !open,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && open) _close();
          },
          child: child!,
        ),
        child: ColoredBox(
          color: const Color(0xFF1E1E1E),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: widget.drawerWidth,
                child: ValueListenableBuilder<bool>(
                  valueListenable: _isOpen,
                  builder: (context, open, child) => Offstage(
                    offstage: !open,
                    child: child,
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragUpdate: _onDragUpdate,
                    onHorizontalDragEnd: _onDragEnd,
                    child: SlideTransition(
                      position: _drawerSlide,
                      child: RepaintBoundary(child: widget.drawer),
                    ),
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: _controller,
                child: bodyStack,
                builder: (context, cached) => Transform.translate(
                  offset: Offset(widget.drawerWidth * _controller.value, 0),
                  child: cached,
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 28,
                child: ValueListenableBuilder<bool>(
                  valueListenable: _isOpen,
                  builder: (context, open, child) => IgnorePointer(
                    ignoring: open,
                    child: child,
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragUpdate: _onDragUpdate,
                    onHorizontalDragEnd: _onDragEnd,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
