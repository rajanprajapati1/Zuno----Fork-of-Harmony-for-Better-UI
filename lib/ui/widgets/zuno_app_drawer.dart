import 'package:zuno/ui/utils/brand.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:zuno/ui/screens/Settings/settings_screen.dart';
import 'package:zuno/ui/widgets/motion.dart';

/// Icon-only shortcuts shared by the sliding and scaffold drawers.
class ZunoAppDrawer extends StatelessWidget {
  const ZunoAppDrawer({
    super.key,
    required this.currentMode,
    this.onExplore,
    this.onRecents,
  });

  static const railWidth = 76.0;
  static const _surface = Color(0xFFF2F3F5);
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
    void settings() {
      _closeDrawer(context);
      SettingsScreen.open(context, isMovies: currentMode == 'movies');
    }

    return Drawer(
      width: railWidth,
      backgroundColor: _surface,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        left: false,
        right: false,
        child: CustomScrollView(
          primary: false,
          physics: const ClampingScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.only(top: 12),
              sliver: SliverList.list(children: [
                _Shortcut(Icons.person_outline_rounded, 'Profile', settings),
                const _Separator(),
                for (final (mode, label, icon) in const [
                  ('music', 'Music', Icons.music_note_rounded),
                  ('movies', 'Movies', Icons.movie_outlined),
                  ('anime', 'Anime', Icons.auto_awesome_rounded),
                  ('kdrama', 'K-Drama', Icons.theater_comedy_rounded),
                  ('books', 'Books', Icons.menu_book_rounded),
                  ('podcasts', 'Podcasts', Icons.podcasts_rounded),
                  ('zunotube', 'ZunoTube', Icons.play_circle_outline_rounded),
                ])
                  _Shortcut(icon, label, () => _switchMode(context, mode),
                      active: mode == currentMode),
                if (onExplore != null || onRecents != null) const _Separator(),
                if (onExplore != null)
                  _Shortcut(Icons.bolt_rounded, "What's new", () {
                    _closeDrawer(context);
                    onExplore!();
                  }),
                if (onRecents != null)
                  _Shortcut(Icons.history_rounded, 'Recents', () {
                    _closeDrawer(context);
                    onRecents!();
                  }),
              ]),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child:
                  Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                const SizedBox(height: 12),
                _Shortcut(
                    Icons.settings_outlined, 'Settings and privacy', settings),
                _Shortcut(Icons.logout_rounded, 'Log out', () {
                  _closeDrawer(context);
                  SessionGuard.confirmLogout();
                }),
                const SizedBox(height: 10),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) => const Divider(
      height: 18,
      thickness: 1,
      indent: 22,
      endIndent: 22,
      color: Color(0x16000000));
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(this.icon, this.label, this.onTap, {this.active = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(active ? 16 : 24);
    return Semantics(
      selected: active,
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: SizedBox(
          height: 56,
          child: Stack(alignment: Alignment.center, children: [
            if (active)
              const Positioned(
                  left: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: kAccent,
                        borderRadius:
                            BorderRadius.horizontal(right: Radius.circular(4))),
                    child: SizedBox(width: 4, height: 26),
                  )),
            Tooltip(
              message: label,
              child: PressScale(
                  scale: .92,
                  child: Material(
                    color: active ? kInk : Colors.white,
                    borderRadius: radius,
                    child: InkWell(
                      onTap: onTap,
                      borderRadius: radius,
                      child: SizedBox.square(
                          dimension: 48,
                          child: Icon(icon,
                              color: active ? kAccent : kInk, size: 23)),
                    ),
                  )),
            ),
          ])),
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
    this.drawerWidth = ZunoAppDrawer.railWidth,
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
    _scrimFade = Tween<double>(begin: 0.0, end: 0.10).animate(_controller);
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
    _settle(1);
  }

  void _close() {
    _settle(0);
  }

  void _settle(double target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = target;
      return;
    }
    _controller.animateTo(target, curve: Curves.easeOutCubic);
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
          color: ZunoAppDrawer._surface,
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
                  child: ClipRRect(
                    clipBehavior:
                        _controller.value == 0 ? Clip.none : Clip.antiAlias,
                    borderRadius: BorderRadius.horizontal(
                        left: Radius.circular(22 * _controller.value)),
                    child: cached,
                  ),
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
