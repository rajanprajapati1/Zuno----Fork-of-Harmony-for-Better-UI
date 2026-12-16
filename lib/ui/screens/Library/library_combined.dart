import 'package:flutter/material.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:get/get.dart';

import 'package:zuno/ui/widgets/frosted_surface.dart';
import 'package:zuno/ui/navigator.dart';
import 'package:zuno/ui/screens/Settings/settings_screen_controller.dart';
import 'package:zuno/ui/widgets/content_list_widget_item.dart';
import 'package:zuno/ui/widgets/page_title.dart';
import 'package:zuno/ui/widgets/piped_sync_widget.dart';
import '../../widgets/create_playlist_dialog.dart';
import '../../widgets/music_page.dart';
import 'library.dart';
import 'library_controller.dart';

class CombinedLibrary extends StatelessWidget {
  const CombinedLibrary({super.key});

  @override
  Widget build(BuildContext context) {
    final settingscrnController = Get.find<SettingsScreenController>();
    final songsCon = Get.find<LibrarySongsController>();
    final playlistsCon = Get.find<LibraryPlaylistsController>();
    final albumsCon = Get.find<LibraryAlbumsController>();
    final artistsCon = Get.find<LibraryArtistsController>();
    final defaultIds =
        LibraryPlaylistsController.initPlst.map((e) => e.playlistId).toSet();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        key: const PageStorageKey('library-hub'),
        physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics()),
        padding:
            EdgeInsets.only(bottom: 180 + MediaQuery.paddingOf(context).bottom),
        children: [
          PageTitle(
            'library'.tr,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Obx(() => (settingscrnController.isLinkedWithPiped.isTrue)
                    ? const PipedSyncWidget(padding: EdgeInsets.zero)
                    : const SizedBox.shrink()),
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                      backgroundColor: kAccent.withValues(alpha: .09),
                      foregroundColor: kAccent),
                  tooltip: "CreateNewPlaylist".tr,
                  icon: const Icon(Icons.add_rounded, size: 24),
                  onPressed: () => showDialog(
                      context: context,
                      builder: (context) => const CreateNRenamePlaylistPopup()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Obx(() {
            final userPlaylists = playlistsCon.libraryPlaylists
                .where((p) => !defaultIds.contains(p.playlistId))
                .length;
            return _LibraryGroup(children: [
              _LibraryRow(
                label: "songs".tr,
                count: songsCon.librarySongsList.length,
                icon: Icons.music_note_rounded,
                onTap: () => _open(context, "songs".tr,
                    const SongsLibraryWidget(isBottomNavActive: true)),
              ),
              _LibraryRow(
                label: "playlists".tr,
                count: userPlaylists,
                icon: Icons.queue_music_rounded,
                onTap: () => _open(
                    context,
                    "playlists".tr,
                    const PlaylistNAlbumLibraryWidget(
                        isAlbumContent: false, isBottomNavActive: true)),
              ),
              _LibraryRow(
                label: "albums".tr,
                count: albumsCon.libraryAlbums.length,
                icon: Icons.album_outlined,
                onTap: () => _open(context, "albums".tr,
                    const PlaylistNAlbumLibraryWidget(isBottomNavActive: true)),
              ),
              _LibraryRow(
                label: "artists".tr,
                count: artistsCon.libraryArtists.length,
                icon: Icons.people_alt_outlined,
                onTap: () => _open(context, "artists".tr,
                    const LibraryArtistWidget(isBottomNavActive: true)),
              ),
            ]);
          }),
          const SizedBox(height: 16),
          _LibraryGroup(children: [
            for (final (id, icon) in const [
              ("LIBFAV", Icons.favorite_border_rounded),
              ("SongDownloads", Icons.download_rounded),
              ("LIBRP", Icons.history_rounded),
              ("SongsCache", Icons.offline_pin_outlined),
            ])
              _collection(id, icon),
          ]),
          Obx(() {
            // These collections are sorted independently and have no shared
            // date field. Give both a place in the preview.
            final albums = albumsCon.libraryAlbums.reversed.take(6).toList();
            final playlists = playlistsCon.libraryPlaylists.reversed
                .where((p) => !defaultIds.contains(p.playlistId))
                .take(6)
                .toList();
            final preview = [
              for (var i = 0; i < 6; i++) ...[
                if (i < albums.length) albums[i],
                if (i < playlists.length) playlists[i],
              ],
            ].take(6);
            if (preview.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 30, bottom: 14, left: 2),
                  child: Text(
                      [
                        if (albums.isNotEmpty) "albums".tr,
                        if (playlists.isNotEmpty) "playlists".tr,
                      ].join('  ·  '),
                      style: sectionFont(
                          color:
                              Theme.of(context).textTheme.titleMedium?.color)),
                ),
                LayoutBuilder(builder: (context, c) {
                  final columns = (c.maxWidth / 165).round().clamp(2, 6);
                  final w = (c.maxWidth - 14 * (columns - 1)) / columns;
                  return Wrap(
                    spacing: 14,
                    runSpacing: 16,
                    children: [
                      for (final item in preview)
                        SizedBox(
                          width: w,
                          child: FittedBox(
                            fit: BoxFit.fitWidth,
                            child: ContentListItem(
                                content: item, isLibraryItem: true),
                          ),
                        ),
                    ],
                  );
                }),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _collection(String id, IconData icon) {
    final playlist = LibraryPlaylistsController.initPlst
        .firstWhere((p) => p.playlistId == id);
    return _LibraryRow(
        label: playlist.title,
        icon: icon,
        onTap: () => Get.toNamed(ScreenNavigationSetup.playlistScreen,
            id: ScreenNavigationSetup.id, arguments: [playlist, id]));
  }

  void _open(BuildContext context, String title, Widget child) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            MusicPage(child: _LibrarySectionPage(title: title, child: child))));
  }
}

class _LibraryGroup extends StatelessWidget {
  const _LibraryGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // The page behind the groups is flat, so no backdrop pass is needed.
    return FrostedSurface(
        blur: 0,
        radius: 22,
        child: Column(children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0)
              const Divider(
                  height: 1, thickness: .5, indent: 54, endIndent: 16),
            child,
          ],
        ]));
  }
}

class _LibraryRow extends StatelessWidget {
  const _LibraryRow(
      {required this.label,
      required this.icon,
      required this.onTap,
      this.count});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = scheme.onSurface;
    final accent = scheme.brightness == Brightness.dark
        ? const Color(0xFFFF6985)
        : kAccent;
    return PressScale(
        scale: .985,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                Icon(icon, size: 24, color: accent),
                const SizedBox(width: 14),
                Expanded(
                    child: Text(label,
                        style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w500,
                            fontSize: 17,
                            letterSpacing: -.25))),
                if (count != null) ...[
                  const SizedBox(width: 8),
                  Text('$count',
                      style: TextStyle(
                          fontSize: 15, color: ink.withValues(alpha: .6))),
                ],
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded,
                    size: 21, color: ink.withValues(alpha: .35)),
              ]),
            ),
          ),
        ));
  }
}

/// Full page for one library section, opened from a library row.
class _LibrarySectionPage extends StatelessWidget {
  const _LibrarySectionPage({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: MediaQuery.of(context).padding.top + 8),
          Row(
            children: [
              IconButton(
                tooltip: "back".tr,
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 22),
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 4),
              Expanded(
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: headerFont(
                          size: 27,
                          color:
                              Theme.of(context).textTheme.titleMedium?.color))),
            ],
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}
