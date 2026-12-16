import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../mixins/additional_opeartion_mixin.dart';
import '../../models/playling_from.dart';
import '../../models/playlist.dart';
import '../../services/downloader.dart';
import '../player/player_controller.dart';
import 'collection_controls.dart';
import '../utils/brand.dart';
import 'featured_header.dart';
import 'loader.dart';
import 'snackbar.dart';
import 'song_list_tile.dart';
import 'sort_widget.dart';

/// Album tracks use numbers. Playlist tracks use their own artwork.
class CollectionTracks extends StatelessWidget {
  const CollectionTracks(
      {super.key,
      required this.controller,
      required this.id,
      required this.title,
      required this.actions,
      this.playlist,
      this.coverUrl,
      this.subtitle,
      this.description});
  final AdditionalOpeartionMixin controller;
  final String title;
  final String id;
  final Playlist? playlist;
  final String? coverUrl;
  final String? subtitle;
  final String? description;
  final List<CollectionAction> actions;

  @override
  Widget build(BuildContext context) {
    final player = Get.find<PlayerController>();
    final album = playlist == null;
    final local = playlist?.isCloudPlaylist == false;
    final c = controller;
    void play(int index, {bool shuffle = false}) {
      final songs = List<MediaItem>.from(c.songList);
      if (index >= songs.length) return;
      if (shuffle) songs.shuffle();
      player.playPlayListSong(songs, index,
          playfrom: PlaylingFrom(
              name: title,
              type:
                  album ? PlaylingFromType.ALBUM : PlaylingFromType.PLAYLIST));
    }

    return Scaffold(
        body: Center(
            child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 800),
      child: Obx(() {
        final count = c.songList.length;
        final loading = !c.isContentFetched.value;
        final searching = c.isSearchingOn.value;
        final downloader = Get.find<Downloader>();
        final queued = downloader.playlistQueue.containsKey(id);
        final detail = description?.trim() ?? '';
        final redundant = {
          '',
          'album',
          'playlist',
          title.toLowerCase(),
          subtitle?.toLowerCase()
        }.contains(detail.toLowerCase());
        final featured = coverUrl != null && !searching;
        final menu = [
          ...actions.where((action) => !featured || !action.primary),
          if (count > 0) ...[
            CollectionAction(Icons.playlist_add_rounded,
                (album ? 'enqueueAlbumSongs' : 'enqueueSongs').tr, () async {
              await player.enqueueSongList(c.songList.toList());
              if (context.mounted)
                ScaffoldMessenger.of(context).showSnackBar(snackbar(
                    context, 'songEnqueueAlert'.tr,
                    size: SanckBarSize.MEDIUM));
            }),
            if (!c.isDownloaded.value)
              CollectionAction(
                  queued ? Icons.cancel_outlined : Icons.download_rounded,
                  queued
                      ? 'Cancel download'
                      : (album ? 'downloadAlbumSongs' : 'downloadPlaylist').tr,
                  () {
                if (queued == downloader.playlistQueue.containsKey(id)) {
                  downloader.downloadPlaylist(id, c.songList.toList());
                }
              }),
          ],
        ];
        return Stack(children: [
          CustomScrollView(
              physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics()),
              slivers: [
                if (featured)
                  FeaturedHeader(
                    title: title,
                    imageUrl: coverUrl!.isNotEmpty
                        ? coverUrl!
                        : count > 0
                            ? c.songList.first.artUri?.toString() ?? ''
                            : '',
                    detail: [
                      if (subtitle?.isNotEmpty == true) subtitle!,
                      if (!redundant) detail
                    ].join(' · '),
                    meta:
                        '${album ? "Album" : "Playlist"}  ·  $count ${"songs".tr}',
                    play: count == 0 ? null : () => play(0),
                    shuffle: count == 0 ? null : () => play(0, shuffle: true),
                    actions: [
                      for (final action
                          in actions.where((action) => action.primary))
                        IconButton(
                            tooltip: action.label,
                            onPressed: action.run,
                            icon: Icon(action.icon,
                                color: action.icon == Icons.favorite_rounded
                                    ? kAccent
                                    : Colors.white)),
                      if (menu.isNotEmpty) CollectionMenu(menu),
                    ],
                  ),
                SliverPadding(
                    key: const ValueKey("tracks"),
                    padding: EdgeInsets.fromLTRB(
                        14,
                        featured ? 0 : CollectionBar.inset(context),
                        14,
                        170 + MediaQuery.paddingOf(context).bottom),
                    sliver: SliverList.builder(
                      itemCount: count == 0 ? 3 : count + 2,
                      itemBuilder: (context, i) {
                        if (i == 0) {
                          if (searching || count == 0)
                            return const SizedBox.shrink();
                          return Column(children: [
                            if (!featured && !redundant)
                              Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(4, 2, 4, 10),
                                  child: Text(detail,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium)),
                            if (!featured)
                              CollectionPlayback(
                                  play: () => play(0),
                                  shuffle: () => play(0, shuffle: true)),
                            GetX<Downloader>(builder: (d) {
                              if (!d.playlistQueue.containsKey(id))
                                return const SizedBox.shrink();
                              return LinearProgressIndicator(
                                value: d.currentPlaylistId.value == id
                                    ? (d.playlistDownloadingProgress.value /
                                            count)
                                        .clamp(0.0, 1.0)
                                    : null,
                                color: Theme.of(context).colorScheme.primary,
                              );
                            }),
                          ]);
                        }
                        if (i == 1) {
                          if (loading) return const SizedBox.shrink();
                          return SortWidget(
                            tag: id,
                            featured: featured,
                            screenController: c,
                            isSearchFeatureRequired: true,
                            isPlaylistRearrageFeatureRequired: local &&
                                !const ['LIBRP', 'SongDownloads', 'SongsCache']
                                    .contains(id),
                            isSongDeletetioFeatureRequired: local,
                            itemCountTitle: '$count',
                            itemIcon: Icons.music_note_rounded,
                            titleLeftPadding: 4,
                            requiredSortTypes: buildSortTypeSet(false, true),
                            onSort: c.onSort,
                            onSearch: c.onSearch,
                            onSearchClose: c.onSearchClose,
                            onSearchStart: c.onSearchStart,
                            startAdditionalOperation:
                                c.startAdditionalOperation,
                            selectAll: c.selectAll,
                            performAdditionalOperation:
                                c.performAdditionalOperation,
                            cancelAdditionalOperation:
                                c.cancelAdditionalOperation,
                          );
                        }
                        if (count == 0) {
                          return SizedBox(
                              height: 180,
                              child: Center(
                                  child: loading
                                      ? const LoadingIndicator()
                                      : Text('emptyPlaylist'.tr)));
                        }
                        final index = i - 2;
                        return SongListTile(
                            song: c.songList[index],
                            onTap: () => play(index),
                            isPlaylistOrAlbum: true,
                            showFavorite: featured,
                            playlist: playlist,
                            thumbReplacementWithIndex: album,
                            index: album ? index + 1 : null);
                      },
                    )),
              ]),
          if (!featured)
            CollectionBar(title,
                subtitle: subtitle,
                trailing: menu.isEmpty ? null : CollectionMenu(menu)),
        ]);
      }),
    )));
  }
}
