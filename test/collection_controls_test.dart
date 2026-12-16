import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zuno/models/playlist.dart';
import 'package:zuno/ui/screens/Library/library_controller.dart';
import 'package:zuno/ui/widgets/collection_controls.dart';
import 'package:zuno/ui/widgets/sort_widget.dart';

void main() {
  test('built-in collections stay out of saved playlists after filtering', () {
    final library = LibraryPlaylistsController();
    final saved =
        Playlist(title: 'Favorites', playlistId: 'mine', thumbnailUrl: '');
    library.libraryPlaylists.value = [
      ...LibraryPlaylistsController.initPlst,
      saved,
    ];
    expect(library.savedPlaylists, [saved]);
    library.libraryPlaylists.value = [saved];
    expect(library.savedPlaylists, [saved]);
    library.textInputController.dispose();
  });

  testWidgets('play, shuffle, menu and sort work on a narrow collection page',
      (tester) async {
    addTearDown(Get.reset);
    final calls = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: SizedBox(
              width: 300,
              child: Column(children: [
                CollectionPlayback(
                    play: () => calls.add('play'),
                    shuffle: () => calls.add('shuffle')),
                CollectionMenu([
                  CollectionAction(
                      Icons.queue_music, 'Enqueue', () => calls.add('queue'))
                ]),
                SortWidget(
                    tag: 'collection',
                    screenController: Object(),
                    itemCountTitle: '120',
                    itemIcon: Icons.music_note,
                    requiredSortTypes: buildSortTypeSet(true, true),
                    isAdditionalOperationRequired: false,
                    onSort: (type, ascending) =>
                        calls.add('${type.name} $ascending')),
              ]))),
    ));
    for (final icon in [
      Icons.play_arrow_rounded,
      Icons.shuffle_rounded,
      Icons.more_horiz_rounded
    ]) {
      await tester.tap(find.byIcon(icon));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Enqueue'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.sort_rounded));
    await tester.pumpAndSettle();
    await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<SortType>, 'sortByDuration'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_downward_rounded));
    await tester.pumpAndSettle();
    expect(
        calls, ['play', 'shuffle', 'queue', 'Duration true', 'Duration false']);
  });
}
