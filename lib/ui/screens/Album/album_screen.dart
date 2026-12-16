import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

import '../../widgets/collection_controls.dart';
import '../../widgets/collection_tracks.dart';
import '../../widgets/image_widget.dart';
import '../../widgets/snackbar.dart';
import 'album_screen_controller.dart';

class AlbumScreen extends StatelessWidget {
  const AlbumScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tag = key.hashCode.toString();
    final c = Get.isRegistered<AlbumScreenController>(tag: tag)
        ? Get.find<AlbumScreenController>(tag: tag)
        : Get.put(AlbumScreenController(), tag: tag);
    return Obx(() {
      final album = c.album.value;
      final artists = album.artists?.map((artist) => artist['name']).join(', ');
      final subtitle = [artists, album.year]
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .join(' · ');
      final add = !c.isAddedToLibrary.value;
      return CollectionTracks(
        controller: c,
        title: album.title,
        id: album.browseId,
        subtitle: subtitle,
        description: album.description,
        art: album.thumbnailUrl.isEmpty
            ? null
            : ImageWidget(
                album: album, size: 40, borderRadius: BorderRadius.circular(9)),
        actions: [
          if (c.isContentFetched.value)
            CollectionAction(
                add ? Icons.add_circle_outline : Icons.check_circle_outline,
                (add ? 'addToLibrary' : 'removeFromLibrary').tr, () async {
              final ok = await c.addNremoveFromLibrary(album, add: add);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(snackbar(
                  context,
                  (ok
                          ? add
                              ? 'albumBookmarkAddAlert'
                              : 'albumBookmarkRemoveAlert'
                          : 'operationFailed')
                      .tr,
                  size: SanckBarSize.MEDIUM));
            }),
          if (album.audioPlaylistId?.isNotEmpty == true)
            CollectionAction(
                Icons.ios_share_rounded,
                'shareAlbum'.tr,
                () => Share.share(
                    'https://youtube.com/playlist?list=${album.audioPlaylistId}')),
        ],
      );
    });
  }
}
