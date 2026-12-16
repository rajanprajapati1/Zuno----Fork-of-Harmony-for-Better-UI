import 'dart:ui';

import 'package:audio_video_progress_bar/audio_video_progress_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

import '../../widgets/add_to_playlist.dart';
import '../../widgets/image_widget.dart';
import '../../widgets/loader.dart';
import '../../widgets/sleep_timer_bottom_sheet.dart';
import '../../widgets/songinfo_bottom_sheet.dart';
import '../player_controller.dart';
import 'backgroud_image.dart';
import 'lyrics_widget.dart';
import '../../widgets/motion.dart';

class ModernPlayer extends StatelessWidget {
  const ModernPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final pc = Get.find<PlayerController>();
    final media = MediaQuery.of(context);
    final duration = media.disableAnimations ? Duration.zero : Motion.medium;
    final short = media.size.height - media.padding.vertical < 620;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Material(
        color: const Color(0xff24232c),
        child: Stack(fit: StackFit.expand, children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(
                sigmaX: 36, sigmaY: 36, tileMode: TileMode.clamp),
            child: const BackgroudImage(cacheHeight: 220),
          ),
          Obx(() {
            final video = pc.isVideoMode.value;
            final ready = video &&
                !pc.isVideoLoading.value &&
                pc.videoError.value == null &&
                pc.videoController != null;
            return AnimatedSwitcher(
              duration: duration,
              child: ready
                  ? SizedBox.expand(
                      key: ValueKey(pc.videoController),
                      child: IgnorePointer(
                          child: Video(
                        controller: pc.videoController!,
                        fit: BoxFit.cover,
                        controls: NoVideoControls,
                      )),
                    )
                  : const SizedBox.expand(),
            );
          }),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x95000000),
                  Color(0x40000000),
                  Color(0x99000000),
                  Color(0xED06060A)
                ],
                stops: [0, .32, .64, 1],
              ),
            ),
          ),
          SafeArea(
            minimum:
                EdgeInsets.fromLTRB(short ? 12 : 20, 6, short ? 12 : 20, 8),
            child: Obx(() {
              final lyrics = pc.showLyricsflag.value;
              final video = pc.isVideoMode.value;
              return Column(children: [
                Row(children: [
                  IconButton(
                    tooltip: 'Minimize',
                    icon: const Icon(Icons.keyboard_arrow_down_rounded,
                        size: 32, color: Colors.white),
                    onPressed: pc.playerPanelController.close,
                  ),
                  Expanded(
                      child: Center(
                    child: lyrics
                        ? _SwitchBar(
                            labels: ['synced'.tr, 'plain'.tr],
                            selected: pc.lyricsMode.value,
                            onSelect: pc.changeLyricsMode,
                          )
                        : _SwitchBar(
                            labels: const ['Audio', 'Video'],
                            selected: video ? 1 : 0,
                            onSelect: (_) => pc.toggleVideoMode(),
                          ),
                  )),
                  IconButton(
                    tooltip: 'More',
                    icon: const Icon(Icons.more_horiz_rounded,
                        size: 26, color: Colors.white),
                    onPressed: () => _songMenu(pc),
                  ),
                ]),
                if (lyrics) ...[
                  const SizedBox(height: 10),
                  _TitleRow(pc: pc, compact: true),
                ],
                Expanded(
                  child: AnimatedSwitcher(
                    duration: duration,
                    switchInCurve: Motion.curve,
                    child: lyrics
                        ? const LyricsWidget(
                            immersive: true,
                            padding: EdgeInsets.symmetric(vertical: 24))
                        : _Artwork(key: ValueKey(video), pc: pc, video: video),
                  ),
                ),
                if (!lyrics) _TitleRow(pc: pc, compact: video),
                SizedBox(height: short ? 10 : 18),
                _Progress(pc: pc),
                SizedBox(height: short ? 0 : 8),
                _Controls(pc: pc),
                if (lyrics && !short) _Volume(pc: pc),
                SizedBox(height: short ? 4 : 16),
                _Actions(pc: pc),
              ]);
            }),
          ),
        ]),
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      shape: const LiquidRoundedRectangle(borderRadius: 28),
      quality: GlassQuality.premium,
      settings: const LiquidGlassSettings(
          glassColor: Color(0x35FFFFFF),
          blur: 12,
          thickness: 10,
          lightIntensity: .6,
          saturation: 1.15),
      child: child,
    );
  }
}

class _SwitchBar extends StatelessWidget {
  const _SwitchBar(
      {required this.labels, required this.selected, required this.onSelect});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168,
      height: 42,
      child: _Glass(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Stack(children: [
            AnimatedAlign(
              alignment: selected == 0
                  ? AlignmentDirectional.centerStart
                  : AlignmentDirectional.centerEnd,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : Motion.medium,
              curve: Motion.curve,
              child: const FractionallySizedBox(
                widthFactor: .5,
                heightFactor: 1,
                child: DecoratedBox(
                    decoration: ShapeDecoration(
                        shape: StadiumBorder(), color: Colors.white)),
              ),
            ),
            Row(children: [
              for (var i = 0; i < 2; i++)
                Expanded(
                    child: Semantics(
                  selected: selected == i,
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (i != selected) onSelect(i);
                    },
                    child: Center(
                        child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(labels[i],
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: selected == i ? Colors.black : Colors.white,
                          )),
                    )),
                  ),
                )),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({super.key, required this.pc, required this.video});
  final PlayerController pc;
  final bool video;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => _songMenu(pc),
      onHorizontalDragEnd: (d) {
        final velocity = d.primaryVelocity ?? 0;
        if (velocity < 0) pc.next();
        if (velocity > 0) pc.prev();
      },
      child: SizedBox.expand(
        child: Center(
          child: Obx(() {
            final song = pc.currentSong.value;
            if (song == null) return const SizedBox.shrink();
            if (video) {
              if (pc.isVideoLoading.value) {
                return const CircularProgressIndicator(
                    color: Colors.white, strokeWidth: 2);
              }
              final error = pc.videoError.value;
              if (error == null) return const SizedBox.shrink();
              return _Glass(
                  child: TextButton.icon(
                onPressed: pc.retryVideo,
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                icon: const Icon(Icons.refresh_rounded),
                label: Text('$error · Retry'),
              ));
            }
            final paused = pc.buttonState.value == PlayButtonState.paused;
            return LayoutBuilder(builder: (context, bounds) {
              final side = bounds.biggest.shortestSide * .94;
              return AnimatedScale(
                scale: paused ? .86 : 1,
                duration: Motion.medium,
                curve: Motion.curve,
                child: AnimatedSwitcher(
                  duration: Motion.medium,
                  child: Container(
                    key: ValueKey(song.id),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: const [
                        BoxShadow(
                            color: Colors.black38,
                            blurRadius: 28,
                            offset: Offset(0, 12))
                      ],
                    ),
                    child: ImageWidget(
                        size: side,
                        song: song,
                        isPlayerArtImage: true,
                        borderRadius: BorderRadius.circular(18)),
                  ),
                ),
              );
            });
          }),
        ),
      ),
    );
  }
}

void _songMenu(PlayerController pc) {
  final song = pc.currentSong.value;
  if (song == null) return;
  showModalBottomSheet(
    constraints: const BoxConstraints(maxWidth: 500),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(10.0)),
    ),
    isScrollControlled: true,
    context: pc.homeScaffoldkey.currentState!.context,
    barrierColor: Colors.transparent.withAlpha(100),
    builder: (context) => SongInfoBottomSheet(song, calledFromPlayer: true),
  ).whenComplete(() => Get.delete<SongInfoController>());
}

class _TitleRow extends StatelessWidget {
  const _TitleRow({required this.pc, required this.compact});
  final bool compact;
  final PlayerController pc;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final song = pc.currentSong.value;
      return Row(
        children: [
          if (compact && song != null) ...[
            ImageWidget(
                song: song, size: 46, borderRadius: BorderRadius.circular(8)),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(song?.title ?? "",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 17 : 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5)),
                const SizedBox(height: 3),
                Text(song?.artist ?? "",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 15,
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ),
          IconButton(
            tooltip: "favorites".tr,
            onPressed: pc.toggleFavourite,
            icon: PopSwitcher(
              child: Icon(
                  pc.isCurrentSongFav.isTrue
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  key: ValueKey(pc.isCurrentSongFav.isTrue),
                  size: 28,
                  color: pc.isCurrentSongFav.isTrue
                      ? const Color(0xFFFF7595)
                      : Colors.white),
            ),
          ),
          IconButton(
            tooltip: "addToPlaylist".tr,
            onPressed: song == null
                ? null
                : () => showDialog(
                      context: context,
                      builder: (context) => AddToPlaylist([song]),
                    ).whenComplete(() => Get.delete<AddToPlaylistController>()),
            icon: const Icon(Icons.add_circle_outline_rounded,
                size: 28, color: Colors.white),
          ),
        ],
      );
    });
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.pc});
  final PlayerController pc;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final s = pc.progressBarStatus.value;
      return ProgressBar(
        progress: s.current,
        total: s.total,
        buffered: s.buffered,
        onSeek: pc.seek,
        barHeight: 3.5,
        thumbRadius: 6,
        thumbGlowRadius: 14,
        baseBarColor: Colors.white.withValues(alpha: 0.22),
        bufferedBarColor: Colors.white.withValues(alpha: 0.35),
        progressBarColor: Colors.white,
        thumbColor: Colors.white,
        timeLabelPadding: 6,
        timeLabelType: TimeLabelType.remainingTime,
        timeLabelTextStyle: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 12,
            fontFeatures: const [FontFeature.tabularFigures()]),
      );
    });
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.pc});
  final PlayerController pc;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final state = pc.buttonState.value;
      final isLast = pc.currentQueue.isEmpty ||
          (!(pc.isShuffleModeEnabled.isTrue ||
                  pc.isQueueLoopModeEnabled.isTrue) &&
              pc.currentQueue.last.id == pc.currentSong.value?.id);
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _ModeButton(
            icon: Icons.shuffle_rounded,
            active: pc.isShuffleModeEnabled.isTrue,
            onTap: pc.toggleShuffleMode,
          ),
          IconButton(
            tooltip: 'Previous',
            iconSize: 40,
            onPressed: pc.prev,
            icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
          ),
          PressScale(
              scale: 0.9,
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: state == PlayButtonState.loading
                      ? null
                      : state == PlayButtonState.playing
                          ? pc.pause
                          : pc.play,
                  child: SizedBox(
                    width: 68,
                    height: 68,
                    child: Center(
                      child: PopSwitcher(
                        child: state == PlayButtonState.loading
                            ? const LoadingIndicator(
                                key: ValueKey('loading'),
                                dimension: 28,
                                strokeWidth: 3,
                                color: Colors.black)
                            : Icon(
                                state == PlayButtonState.playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                key: ValueKey(state),
                                semanticLabel: state == PlayButtonState.playing
                                    ? 'Pause'
                                    : 'Play',
                                size: 40,
                                color: Colors.black),
                      ),
                    ),
                  ),
                ),
              )),
          IconButton(
            tooltip: 'Next',
            iconSize: 40,
            onPressed: isLast ? null : pc.next,
            icon: Icon(Icons.skip_next_rounded,
                color: isLast ? Colors.white38 : Colors.white),
          ),
          _ModeButton(
            icon: Icons.repeat_rounded,
            active: pc.isLoopModeEnabled.isTrue,
            onTap: pc.toggleLoopMode,
          ),
        ],
      );
    });
  }
}

/// The dot also indicates the active state without relying on color.
class _ModeButton extends StatelessWidget {
  const _ModeButton(
      {required this.icon, required this.active, required this.onTap});
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 26,
      child: SizedBox(
        width: 44,
        height: 48,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 26,
                color: active ? const Color(0xFFFF7595) : Colors.white),
            const SizedBox(height: 3),
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                  color: active ? const Color(0xFFFF7595) : Colors.transparent,
                  shape: BoxShape.circle),
            ),
          ],
        ),
      ),
    );
  }
}

class _Volume extends StatelessWidget {
  const _Volume({required this.pc});
  final PlayerController pc;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      const Icon(Icons.volume_mute_rounded, color: Colors.white70, size: 20),
      Expanded(
          child: Obx(() => Slider(
                value: pc.volume.value.toDouble(),
                max: 100,
                activeColor: Colors.white70,
                inactiveColor: Colors.white24,
                onChanged: (value) => pc.setVolume(value.round()),
              ))),
      const Icon(Icons.volume_up_rounded, color: Colors.white70, size: 20),
    ]);
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.pc});
  final PlayerController pc;

  @override
  Widget build(BuildContext context) {
    return _Glass(
        child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: Row(children: [
        Expanded(
          child: Obx(() => TextButton.icon(
                style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: pc.showLyricsflag.value
                        ? Colors.white24
                        : Colors.transparent,
                    shape: const StadiumBorder()),
                onPressed: () {
                  if (pc.isVideoMode.value) pc.closeVideo();
                  pc.showLyrics();
                },
                icon: Icon(
                    pc.showLyricsflag.value
                        ? Icons.album_outlined
                        : Icons.lyrics_outlined,
                    size: 21),
                label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child:
                        Text(pc.showLyricsflag.value ? 'Artwork' : 'Lyrics')),
              )),
        ),
        Obx(() => IconButton(
              tooltip: 'Sleep timer',
              icon: Icon(Icons.bedtime_outlined,
                  size: 21,
                  color: pc.isSleepTimerActive.value
                      ? const Color(0xffff7595)
                      : Colors.white),
              onPressed: () => showModalBottomSheet(
                constraints: const BoxConstraints(maxWidth: 500),
                shape: const RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(16))),
                isScrollControlled: true,
                context: pc.homeScaffoldkey.currentState!.context,
                builder: (_) => const SleepTimerBottomSheet(),
              ),
            )),
        IconButton(
          tooltip: 'share'.tr,
          icon: const Icon(Icons.ios_share_rounded,
              size: 21, color: Colors.white),
          onPressed: () {
            final id = pc.currentSong.value?.id;
            if (id != null) Share.share('https://youtube.com/watch?v=$id');
          },
        ),
        IconButton(
          tooltip: 'Queue',
          icon: const Icon(Icons.queue_music_rounded,
              size: 25, color: Colors.white),
          onPressed: pc.queuePanelController.open,
        ),
      ]),
    ));
  }
}
