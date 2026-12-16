import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

import '../../../models/playlist.dart';
import '../../widgets/collection_controls.dart';
import '../../widgets/collection_tracks.dart';
import '../../widgets/create_playlist_dialog.dart';
import '../../widgets/image_widget.dart';
import '../../widgets/playlist_export_dialog.dart';
import '../../widgets/snackbar.dart';
import '../Library/library_controller.dart';
import 'playlist_screen_controller.dart';

class PlaylistScreen extends StatelessWidget {
  const PlaylistScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tag = key.hashCode.toString();
    final c = Get.isRegistered<PlaylistScreenController>(tag: tag)
        ? Get.find<PlaylistScreenController>(tag: tag)
        : Get.put(PlaylistScreenController(), tag: tag);
    void notify(String key) {
      if (context.mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(snackbar(context, key.tr, size: SanckBarSize.MEDIUM));
    }

    return Obx(() {
      final playlist = c.playlist.value;
      final id = playlist.playlistId;
      final builtIn = c.isDefaultPlaylist.value;
      final cloud = playlist.isCloudPlaylist;
      final piped = playlist.isPipedPlaylist;
      final add = !c.isAddedToLibrary.value;
      final hasCover = !builtIn &&
          playlist.thumbnailUrl.isNotEmpty &&
          playlist.thumbnailUrl != Playlist.thumbPlaceholderUrl;
      return CollectionTracks(
        controller: c,
        id: id,
        title: playlist.title,
        playlist: playlist,
        description: builtIn ? null : playlist.description,
        art: hasCover
            ? ImageWidget(
                playlist: playlist,
                size: 40,
                borderRadius: BorderRadius.circular(9))
            : null,
        actions: [
          if (!builtIn && !cloud && id.isNotEmpty) ...[
            CollectionAction(
                Icons.edit_outlined,
                'renamePlaylist'.tr,
                () => showDialog(
                    context: context,
                    builder: (_) => CreateNRenamePlaylistPopup(
                        renamePlaylist: true, playlist: playlist))),
            CollectionAction(Icons.delete_outline, 'removePlaylist'.tr,
                () async {
              final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialog) => AlertDialog(
                          title: Text('removePlaylist'.tr),
                          content: Text(playlist.title),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(dialog, false),
                                child: Text(MaterialLocalizations.of(dialog)
                                    .cancelButtonLabel)),
                            TextButton(
                                onPressed: () => Navigator.pop(dialog, true),
                                child: Text('removePlaylist'.tr)),
                          ]));
              if (confirmed != true || !context.mounted) return;
              final ok = await c.addNremoveFromLibrary(playlist, add: false);
              notify(ok ? 'playlistRemovedAlert' : 'operationFailed');
              if (ok && context.mounted) Navigator.pop(context);
            }),
          ],
          if (cloud && !piped && c.isContentFetched.value)
            CollectionAction(
                add ? Icons.add_circle_outline : Icons.check_circle_outline,
                (add ? 'addToLibrary' : 'removeFromLibrary').tr, () async {
              final ok = await c.addNremoveFromLibrary(playlist, add: add);
              notify(ok
                  ? add
                      ? 'playlistBookmarkAddAlert'
                      : 'listBookmarkRemoveAlert'
                  : 'operationFailed');
            }),
          if (!add)
            CollectionAction(Icons.cloud_sync_outlined, 'syncPlaylistSongs'.tr,
                c.syncPlaylistSongs),
          if (piped)
            CollectionAction(Icons.block, 'blacklistPipedPlaylist'.tr, () {
              Get.find<LibraryPlaylistsController>()
                  .blacklistPipedPlaylist(playlist);
              notify('playlistBlacklistAlert');
              Navigator.pop(context);
            }),
          if (cloud && id.isNotEmpty)
            CollectionAction(Icons.ios_share_rounded, 'sharePlaylist'.tr, () {
              final youtubeId = id.startsWith('VL') ? id.substring(2) : id;
              Share.share(piped
                  ? 'https://piped.video/playlist?list=$id'
                  : 'https://youtube.com/playlist?list=$youtubeId');
            }),
          if (c.isContentFetched.value)
            CollectionAction(
                Icons.file_upload_outlined,
                'exportPlaylist'.tr,
                () => showDialog(
                    context: context,
                    builder: (_) => PlaylistExportDialog(
                        controller: c, parentContext: context))),
        ],
      );
    });
  }
}
