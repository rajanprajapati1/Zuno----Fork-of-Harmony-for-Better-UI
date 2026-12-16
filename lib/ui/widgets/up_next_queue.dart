import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:zuno/ui/player/player_controller.dart';

import '../utils/brand.dart';
import 'image_widget.dart';
import 'frosted_surface.dart';
import 'loader.dart';
import 'motion.dart';
import 'sleep_timer_bottom_sheet.dart';
import 'snackbar.dart';
import 'songinfo_bottom_sheet.dart';

/// Queue list: "Queue" header, compact rows, the playing song highlighted in
/// the accent colour with a play/pause button, drag handles to reorder and
/// swipe to remove.
class UpNextQueue extends StatelessWidget {
  const UpNextQueue(
      {super.key,
      this.onReorderEnd,
      this.onReorderStart,
      this.isQueueInSlidePanel = true});
  final void Function(int)? onReorderStart;
  final void Function(int)? onReorderEnd;
  final bool isQueueInSlidePanel;

  @override
  Widget build(BuildContext context) {
    final pc = Get.find<PlayerController>();
    return FrostedSurface(
      radius: isQueueInSlidePanel ? 28 : 0,
      blur: isQueueInSlidePanel ? 14 : 0,
      opacity: .88,
      child: Obx(() {
        final currentIndex = pc.currentSongIndex.value;
        return ReorderableListView.builder(
          buildDefaultDragHandles: false,
          header: _QueueHeader(pc: pc, showHandle: isQueueInSlidePanel),
          footer: SizedBox(height: Get.mediaQuery.padding.bottom),
          scrollController: isQueueInSlidePanel ? pc.scrollController : null,
          onReorder: (int oldIndex, int newIndex) {
            if (pc.isShuffleModeEnabled.isTrue) {
              ScaffoldMessenger.of(Get.context!).showSnackBar(snackbar(
                  Get.context!, "queuerearrangingDeniedMsg".tr,
                  size: SanckBarSize.BIG));
              return;
            }
            pc.onReorder(oldIndex, newIndex);
          },
          onReorderStart: onReorderStart,
          onReorderEnd: onReorderEnd,
          itemCount: pc.currentQueue.length,
          padding: EdgeInsets.only(bottom: isQueueInSlidePanel ? 110 : 0),
          physics: const AlwaysScrollableScrollPhysics(),
          itemBuilder: (context, index) {
            final song = pc.currentQueue[index];
            return Material(
              key: Key('$index'),
              color: Colors.transparent,
              child: Dismissible(
                key: Key(song.id),
                direction: currentIndex == index
                    ? DismissDirection.none
                    : DismissDirection.horizontal,
                confirmDismiss: (direction) async =>
                    pc.currentSongIndex.value != index,
                onDismissed: (direction) => pc.removeFromQueue(song),
                background: const _RemoveBackground(Alignment.centerLeft),
                secondaryBackground:
                    const _RemoveBackground(Alignment.centerRight),
                child: _QueueRow(
                  index: index,
                  isCurrent: currentIndex == index,
                  pc: pc,
                ),
              ),
            );
          },
        );
      }),
    );
  }
}

class _RemoveBackground extends StatelessWidget {
  const _RemoveBackground(this.alignment);
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          color: kAccentDeep,
          borderRadius: BorderRadius.circular(18),
        ),
        alignment: alignment,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      );
}

class _QueueHeader extends StatelessWidget {
  const _QueueHeader({required this.pc, required this.showHandle});
  final PlayerController pc;
  final bool showHandle;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final top = showHandle ? MediaQuery.paddingOf(context).top : 0.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 10 + top, 16, 14),
      child: Column(
        children: [
          if (showHandle)
            Center(
                child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                  color: ink.withValues(alpha: .22),
                  borderRadius: BorderRadius.circular(4)),
            )),
          Row(children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Queue', style: headerFont(color: ink)),
                  const SizedBox(height: 5),
                  Obx(() {
                    final count = pc.currentQueue.length;
                    final source = pc.playinfrom.value.nameString;
                    return Text(
                        [
                          '$count ${count == 1 ? 'song' : 'songs'}',
                          if (count > 0 && source.isNotEmpty) source,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14, color: ink.withValues(alpha: .65)));
                  }),
                ])),
            if (showHandle)
              IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: pc.queuePanelController.close,
                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 26),
              ),
            IconButton.filledTonal(
              tooltip: 'Clear queue',
              style: IconButton.styleFrom(
                  backgroundColor: ink.withValues(alpha: .07),
                  foregroundColor: ink),
              icon: const Icon(Icons.playlist_remove_rounded, size: 23),
              onPressed: pc.currentQueue.isEmpty ? null : pc.clearQueue,
            ),
          ]),
        ],
      ),
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow(
      {required this.index, required this.isCurrent, required this.pc});
  final int index;
  final bool isCurrent;
  final PlayerController pc;

  @override
  Widget build(BuildContext context) {
    final song = pc.currentQueue[index];
    final ink = Theme.of(context).colorScheme.onSurface;
    final accent = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFFF8299)
        : kAccentDeep;
    return PressScale(
        scale: 0.98,
        child: InkWell(
          onTap: () => pc.seekByIndex(index),
          onLongPress: () {
            showModalBottomSheet(
              constraints: const BoxConstraints(maxWidth: 500),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(10.0)),
              ),
              isScrollControlled: true,
              context: pc.homeScaffoldkey.currentState!.context,
              barrierColor: Colors.transparent.withAlpha(100),
              builder: (context) =>
                  SongInfoBottomSheet(song, calledFromQueue: true),
            ).whenComplete(() => Get.delete<SongInfoController>());
          },
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : Motion.fast,
            curve: Motion.curve,
            margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: isCurrent
                  ? accent.withValues(alpha: .11)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            padding: const EdgeInsets.fromLTRB(10, 8, 2, 8),
            child: Row(
              children: [
                ImageWidget(
                    size: 48,
                    song: song,
                    borderRadius: BorderRadius.circular(10)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (isCurrent) ...[
                            Icon(Icons.graphic_eq_rounded,
                                size: 16, color: accent),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: isCurrent ? accent : ink,
                                    fontSize: 16,
                                    fontWeight: isCurrent
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    letterSpacing: -0.2)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(song.artist ?? "",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: ink.withValues(alpha: .62), fontSize: 13)),
                    ],
                  ),
                ),
                if (isCurrent)
                  _PlayPauseDot(pc: pc)
                else ...[
                  if (GetPlatform.isDesktop)
                    IconButton(
                      tooltip: "Remove",
                      icon: Icon(Icons.close_rounded,
                          size: 20, color: ink.withValues(alpha: .5)),
                      onPressed: () => pc.removeFromQueue(song),
                    ),
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Icon(Icons.drag_handle_rounded,
                          color: ink.withValues(alpha: .62)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ));
  }
}

/// Accent play/pause circle for the playing row.
class _PlayPauseDot extends StatelessWidget {
  const _PlayPauseDot({required this.pc});
  final PlayerController pc;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Obx(() {
        final state = pc.buttonState.value;
        return Material(
          color: kAccent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: state == PlayButtonState.playing ? pc.pause : pc.play,
            child: SizedBox(
              width: 38,
              height: 38,
              child: Center(
                child: PopSwitcher(
                  child: state == PlayButtonState.loading
                      ? const LoadingIndicator(
                          key: ValueKey("l"),
                          dimension: 18,
                          strokeWidth: 2.5,
                          color: Colors.white)
                      : Icon(
                          state == PlayButtonState.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          key: ValueKey(state),
                          size: 24,
                          color: Colors.white),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// Bottom action tiles for the queue sheet: Shuffle, Repeat, Timer.
class QueueActionsBar extends StatelessWidget {
  const QueueActionsBar({super.key});

  @override
  Widget build(BuildContext context) {
    final pc = Get.find<PlayerController>();
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 8, 16, 12 + MediaQuery.paddingOf(context).bottom),
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(34),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x18000018),
                      blurRadius: 18,
                      offset: Offset(0, 5))
                ],
              ),
              child: FrostedSurface(
                  radius: 34,
                  blur: 12,
                  opacity: .84,
                  child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Row(
                        children: [
                          Expanded(
                            child: _ActionTile(
                              icon: Icons.shuffle_rounded,
                              label: "shuffle".tr.capitalizeFirst ?? "Shuffle",
                              onTap: () {
                                if (pc.isShuffleModeEnabled.isTrue) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      snackbar(
                                          context, "queueShufflingDeniedMsg".tr,
                                          size: SanckBarSize.BIG));
                                  return;
                                }
                                pc.shuffleQueue();
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Obx(() => _ActionTile(
                                  icon: Icons.repeat_rounded,
                                  label: "Repeat",
                                  active: pc.isQueueLoopModeEnabled.isTrue,
                                  onTap: pc.toggleQueueLoopMode,
                                )),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Obx(() => _ActionTile(
                                  icon: Icons.timer_outlined,
                                  label: "Timer",
                                  active: pc.isSleepTimerActive.isTrue,
                                  onTap: () => showModalBottomSheet(
                                    constraints:
                                        const BoxConstraints(maxWidth: 500),
                                    shape: const RoundedRectangleBorder(
                                      borderRadius: BorderRadius.vertical(
                                          top: Radius.circular(10.0)),
                                    ),
                                    isScrollControlled: true,
                                    context: pc
                                        .homeScaffoldkey.currentState!.context,
                                    barrierColor:
                                        Colors.transparent.withAlpha(100),
                                    builder: (context) =>
                                        const SleepTimerBottomSheet(),
                                  ),
                                )),
                          ),
                        ],
                      ))))),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.active = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color =
        active ? Colors.white : Theme.of(context).colorScheme.onSurface;
    return Material(
      color: active ? kAccent : Colors.transparent,
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 4),
              Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: color,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500))),
            ],
          ),
        ),
      ),
    );
  }
}
