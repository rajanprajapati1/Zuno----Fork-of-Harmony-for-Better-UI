import 'package:flutter/material.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:flutter/services.dart';
import '../../widgets/series_showcase.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

import '../../utils/brand.dart';
import '../../widgets/motion.dart';

class _Mode {
  final String id;
  final String label;
  final String chip;
  final String? image;
  final IconData icon;
  final Color accent;

  const _Mode({
    required this.id,
    required this.label,
    required this.chip,
    this.image,
    required this.icon,
    required this.accent,
  });
}

const _modes = [
  _Mode(
    id: 'music',
    label: 'Music',
    chip: 'Songs, albums & lyrics',
    image: 'assets/onboarding/music.jpg',
    icon: Icons.music_note_rounded,
    accent: kAccent,
  ),
  _Mode(
    id: 'movies',
    label: 'Movies & TV',
    chip: 'Films, series & live TV',
    image: 'assets/onboarding/movies.jpg',
    icon: Icons.movie_rounded,
    accent: Color(0xff86ceff),
  ),
  _Mode(
    id: 'books',
    label: 'Books',
    chip: 'E-books and classics',
    icon: Icons.menu_book_rounded,
    accent: Color(0xffffcb85),
  ),
  _Mode(
    id: 'podcasts',
    label: 'Podcasts',
    chip: 'Audio and video shows',
    icon: Icons.podcasts_rounded,
    accent: Color(0xff85e5cb),
  ),
  _Mode(
    id: 'zunotube',
    label: 'ZunoTube',
    chip: 'Videos and channels',
    icon: Icons.play_circle_filled_rounded,
    accent: Color(0xffff9184),
  ),
  _Mode(
    id: 'anime',
    label: 'Anime',
    chip: 'Subbed and dubbed series',
    icon: Icons.auto_awesome_rounded,
    accent: animeAccent,
  ),
  _Mode(
    id: 'kdrama',
    label: 'K-Drama',
    chip: 'Korean and Asian dramas',
    icon: Icons.theater_comedy_rounded,
    accent: dramaAccent,
  ),
];

class ModeSelectionScreen extends StatefulWidget {
  const ModeSelectionScreen({super.key, this.currentMode});
  final String? currentMode;

  @override
  State<ModeSelectionScreen> createState() => _ModeSelectionScreenState();
}

class _ModeSelectionScreenState extends State<ModeSelectionScreen> {
  int? _selected;

  Future<void> _pick(int i) async {
    if (_selected != null) return;
    setState(() => _selected = i);
    if (widget.currentMode == _modes[i].id) {
      Navigator.of(context).pop(true);
      return;
    }
    await Hive.box('AppPrefs').put('appMode', _modes[i].id);
    if (mounted) Get.offAllNamed('/');
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: const Color(0xff08080b),
          body: SafeArea(
              child: Center(
                  child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 680;
              return ListView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                  children: [
                    Row(children: [
                      Expanded(
                          child: Text('Choose a mode',
                              style: const TextStyle(
                                  fontSize: 29,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.8,
                                  color: Colors.white))),
                      if (widget.currentMode != null)
                        IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.maybePop(context),
                            icon: const Icon(Icons.close_rounded,
                                color: Colors.white))
                      else
                        IconButton(
                            tooltip: 'Log out',
                            onPressed: SessionGuard.confirmLogout,
                            icon: const Icon(Icons.logout_rounded,
                                color: Colors.white70)),
                    ]),
                    const SizedBox(height: 4),
                    const Text('Switch anytime from the side menu.',
                        style: TextStyle(color: Colors.white60, fontSize: 15)),
                    const SizedBox(height: 22),
                    Wrap(spacing: 12, runSpacing: 10, children: [
                      for (final (i, mode) in _modes.indexed)
                        SizedBox(
                          width: wide
                              ? (box.maxWidth - 48) / 2
                              : box.maxWidth - 36,
                          child: _ModeCard(
                              mode: mode,
                              selected: _selected == null
                                  ? mode.id == widget.currentMode
                                  : _selected == i,
                              onTap: () => _pick(i)),
                        ),
                    ]),
                  ]);
            }),
          ))),
        ),
      );
}

class _ModeCard extends StatelessWidget {
  const _ModeCard(
      {required this.mode, required this.selected, required this.onTap});
  final _Mode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PressScale(
          child: Material(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: selected ? mode.accent : Colors.white10)),
        color: const Color(0xff19191f),
        child: InkWell(
            onTap: onTap,
            child: Stack(children: [
              if (mode.image != null)
                Positioned.fill(
                    child: Ink.image(
                        image: AssetImage(mode.image!), fit: BoxFit.cover)),
              Positioned.fill(
                  child: Ink(
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                colors: [
                  const Color(0xff18181e),
                  const Color(0xf218181e),
                  Color.alphaBlend(
                      mode.accent.withValues(alpha: .22), Colors.black54)
                ],
                stops: const [0, .36, 1],
              )))),
              if (mode.image == null)
                Positioned(
                    right: 14,
                    top: -19,
                    child: Transform.rotate(
                        angle: -.24,
                        child: Icon(mode.icon,
                            size: 128,
                            color: mode.accent.withValues(alpha: .09)))),
              Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
                  child: Row(children: [
                    CircleAvatar(
                        backgroundColor: mode.accent.withValues(alpha: .15),
                        radius: 22,
                        child: Icon(mode.icon, size: 24, color: mode.accent)),
                    const SizedBox(width: 14),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(mode.label,
                              style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -.45,
                                  color: Colors.white)),
                          const SizedBox(height: 3),
                          Text(mode.chip,
                              style: const TextStyle(
                                  fontSize: 13, color: Colors.white70)),
                        ])),
                    Icon(
                        selected
                            ? Icons.check_rounded
                            : Icons.chevron_right_rounded,
                        color: selected ? mode.accent : Colors.white70),
                  ])),
            ])),
      ));
}
