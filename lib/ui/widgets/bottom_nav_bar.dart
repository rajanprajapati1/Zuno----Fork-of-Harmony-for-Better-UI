import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../player/player_controller.dart';
import '../utils/brand.dart';
import 'image_widget.dart';
import 'mini_player_progress_bar.dart';

class MusicDock extends StatefulWidget {
  const MusicDock({
    super.key,
    required this.enabled,
    required this.selected,
    required this.onSelect,
    required this.reduceMotion,
    required this.player,
    required this.child,
  });

  final bool enabled;
  final int selected;
  final ValueChanged<int> onSelect;
  final bool reduceMotion;
  final Widget player;
  final Widget child;

  @override
  State<MusicDock> createState() => _MusicDockState();
}

class _MusicDockState extends State<MusicDock> {
  bool compact = false;
  double travel = 0;

  @override
  void didUpdateWidget(MusicDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected != oldWidget.selected || !widget.enabled) {
      compact = false;
      travel = 0;
    }
  }

  bool _scroll(ScrollNotification event) {
    if (!widget.enabled || event.metrics.axis != Axis.vertical) return false;
    if (event is ScrollStartNotification) travel = 0;
    if (event is! ScrollUpdateNotification || event.metrics.outOfRange) {
      return false;
    }
    final delta = event.scrollDelta ?? 0;
    if (delta * travel < 0) travel = 0;
    travel += delta;
    if (event.metrics.extentBefore < 8 || travel < -16) {
      if (compact) setState(() => compact = false);
    } else if (!compact && travel > 28) {
      setState(() => compact = true);
    }
    return false;
  }

  void _select(int index) {
    if (compact) setState(() => compact = false);
    widget.onSelect(index);
  }

  @override
  Widget build(BuildContext context) {
    final instant =
        widget.reduceMotion || MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _scroll,
          child: widget.child,
        ),
        if (widget.enabled && MediaQuery.viewInsetsOf(context).bottom == 0)
          Positioned(
            left: 14,
            right: 14,
            bottom: 8,
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: compact ? 1 : 0),
                    duration: instant
                        ? Duration.zero
                        : const Duration(milliseconds: 360),
                    curve: Curves.easeInOutCubic,
                    child: widget.player,
                    builder: (context, t, player) {
                      final fade = (1 - t * 2).clamp(0.0, 1.0);
                      return SizedBox(
                        height: 124,
                        child: Stack(children: [
                          if (fade > 0)
                            Positioned(
                              bottom: 0,
                              left: 0,
                              right: 0,
                              height: 62,
                              child: IgnorePointer(
                                ignoring: compact,
                                child: Opacity(
                                  opacity: fade,
                                  child: DockGlass(
                                    child: Row(children: [
                                      for (var i = 0; i < 4; i++)
                                        Expanded(child: _tab(i, true)),
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                          if (t > 0.5)
                            for (final i in [0, 1])
                              Positioned(
                                left: i == 0 ? 0 : null,
                                right: i == 1 ? 0 : null,
                                bottom: 2,
                                width: 52,
                                height: 52,
                                child: Opacity(
                                  opacity: 2 * t - 1,
                                  child: DockGlass(child: _tab(i, false)),
                                ),
                              ),
                          Positioned(
                            left: 60 * t,
                            right: 60 * t,
                            bottom: 68 * (1 - t),
                            height: 56,
                            child: DockGlass(child: player!),
                          ),
                        ]),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _tab(int index, bool expanded) {
    const names = ['home', 'search', 'library', 'favourites'];
    const labels = ['home', 'search', 'library', 'favorites'];
    final selected = widget.selected == index;
    const ink = kInk;
    return Semantics(
      selected: selected,
      button: true,
      label: labels[index].tr,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _select(index),
        child: ExcludeSemantics(
          child: Container(
            margin: const EdgeInsets.all(4),
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: selected ? kAccent : Colors.transparent,
            ),
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              SvgPicture.asset('assets/icons/nav_${names[index]}.svg',
                  width: 24,
                  height: 24,
                  colorFilter: ColorFilter.mode(ink, BlendMode.srcIn)),
              if (expanded)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(labels[index].tr,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 11,
                            color: ink,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class DockGlass extends StatelessWidget {
  const DockGlass({super.key, required this.child, this.dark = false});
  final bool dark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      quality: GlassQuality.premium,
      shape: const LiquidRoundedRectangle(borderRadius: 32),
      settings: LiquidGlassSettings(
        glassColor: dark ? const Color(0x8A26272D) : const Color(0xd9ffffff),
        thickness: 14,
        blur: dark ? 20 : 14,
        saturation: 1.15,
        lightIntensity: 0.7,
      ),
      child: child,
    );
  }
}

class DockPlayer extends StatelessWidget {
  const DockPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<PlayerController>();
    return LayoutBuilder(builder: (context, constraints) {
      final full = constraints.maxWidth > 250;
      return Obx(() {
        final song = controller.currentSong.value;
        final state = controller.buttonState.value;
        final playing = state == PlayButtonState.playing;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: song == null ? null : controller.playerPanelController.open,
          onVerticalDragEnd: song == null
              ? null
              : (details) {
                  if ((details.primaryVelocity ?? 0) < 0) {
                    controller.playerPanelController.open();
                  }
                },
          onHorizontalDragEnd: song == null
              ? null
              : (details) {
                  final velocity = details.primaryVelocity ?? 0;
                  if (velocity < 0) controller.next();
                  if (velocity > 0) controller.prev();
                },
          child: Stack(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(children: [
                if (constraints.maxWidth >= 144) ...[
                  if (song?.artUri == null &&
                      song?.extras?["url"]?.toString().startsWith("file") !=
                          true)
                    const Icon(Icons.music_note_rounded,
                        size: 32, color: Colors.black54)
                  else
                    ImageWidget(
                        song: song!,
                        size: 36,
                        borderRadius: BorderRadius.circular(10)),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(song?.title ?? 'Not Playing',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Color(0xff18181c),
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                      if (song?.artist?.isNotEmpty == true &&
                          MediaQuery.textScalerOf(context).scale(14) < 20)
                        Text(song!.artist!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Color(0xa6000000), fontSize: 12)),
                    ],
                  ),
                ),
                IconButton(
                  color: Colors.black,
                  disabledColor: Colors.black38,
                  onPressed: song == null ? null : controller.playPause,
                  tooltip: playing ? 'Pause' : 'Play',
                  icon: state == PlayButtonState.loading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.black))
                      : Icon(
                          playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 30),
                ),
                if (full)
                  IconButton(
                    color: Colors.black,
                    disabledColor: Colors.black38,
                    tooltip: 'Next',
                    onPressed: song == null ? null : controller.next,
                    icon: const Icon(Icons.skip_next_rounded, size: 28),
                  ),
              ]),
            ),
            if (song != null)
              Positioned(
                bottom: 2,
                left: 24,
                right: 24,
                child: Obx(() => MiniPlayerProgressBar(
                      progressBarStatus: controller.progressBarStatus.value,
                      progressBarColor: kAccent,
                    )),
              ),
          ]),
        );
      });
    });
  }
}
