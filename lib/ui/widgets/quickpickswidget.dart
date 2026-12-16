import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:zuno/models/quick_picks.dart';
import '../player/player_controller.dart';
import '../utils/brand.dart';
import 'image_widget.dart';
import 'now_playing_overlay.dart';
import 'songinfo_bottom_sheet.dart';

class QuickPicksWidget extends StatelessWidget {
  const QuickPicksWidget(
      {super.key, required this.content, this.showPlayAll = false});

  final QuickPicks content;
  final bool showPlayAll;

  void _showOptions(PlayerController player, MediaItem song) {
    showModalBottomSheet<void>(
      constraints: const BoxConstraints(maxWidth: 500),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      isScrollControlled: true,
      context: player.homeScaffoldkey.currentState!.context,
      barrierColor: Colors.black.withAlpha(100),
      builder: (_) => SongInfoBottomSheet(song),
    ).whenComplete(() => Get.delete<SongInfoController>());
  }

  @override
  Widget build(BuildContext context) {
    final songs = content.songList;
    if (songs.isEmpty) return const SizedBox.shrink();
    final player = Get.find<PlayerController>();
    final ink = Theme.of(context).colorScheme.onSurface;
    final key = content.title.toLowerCase().removeAllWhitespace;
    final label = key.tr;
    final rows = songs.length.clamp(1, 4);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label == key ? content.title : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: sectionFont(color: ink)),
            ),
            if (showPlayAll)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: ink,
                  side: BorderSide(color: ink.withValues(alpha: .18)),
                  shape: const StadiumBorder(),
                  minimumSize: const Size(64, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  textStyle: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600),
                ),
                onPressed: () => player.playPlayListSong(List.of(songs), 0),
                child: const Text('Play all'),
              ),
          ],
        ),
        if (!showPlayAll) const SizedBox(height: 10),
        SizedBox(
          height: rows * 64.0,
          child: LayoutBuilder(builder: (context, constraints) {
            final width = constraints.maxWidth;
            final peek = songs.length > rows && width > 250 ? 36.0 : 0.0;
            return GridView.builder(
              physics: const BouncingScrollPhysics(),
              scrollDirection: Axis.horizontal,
              padding: EdgeInsetsDirectional.only(end: peek),
              itemCount: songs.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: rows,
                mainAxisExtent: (width - peek).clamp(1.0, 380.0),
                mainAxisSpacing: 12,
              ),
              itemBuilder: (_, index) {
                final song = songs[index];
                void options() => _showOptions(player, song);
                return InkWell(
                  onTap: () => player.pushSongToQueue(song),
                  onLongPress: options,
                  onSecondaryTap: options,
                  borderRadius: BorderRadius.circular(8),
                  child: Row(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: Stack(children: [
                        ImageWidget(song: song, size: 52),
                        NowPlayingOverlay(songId: song.id, size: 52),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: ink)),
                          if (song.artist?.isNotEmpty == true) ...[
                            const SizedBox(height: 3),
                            Text(song.artist!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 13,
                                    color: ink.withValues(alpha: .62))),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip:
                          MaterialLocalizations.of(context).moreButtonTooltip,
                      onPressed: options,
                      icon: Icon(Icons.more_vert_rounded, size: 21, color: ink),
                    ),
                  ]),
                );
              },
            );
          }),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}
