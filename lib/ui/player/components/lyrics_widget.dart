import 'package:flutter/material.dart';
import 'package:flutter_lyric/lyrics_reader.dart';
import 'package:get/get.dart';

import '../../widgets/loader.dart';
import '../player_controller.dart';

class LyricsWidget extends StatelessWidget {
  final EdgeInsetsGeometry padding;
  const LyricsWidget({super.key, required this.padding});

  @override
  Widget build(BuildContext context) {
    final playerController = Get.find<PlayerController>();
    return Obx(
      () {
        final synced = playerController.lyrics['synced']?.toString() ?? '';
        final plain = playerController.lyrics['plainLyrics']?.toString() ?? '';
        final showPlain = playerController.lyricsMode.toInt() == 1 ||
            (synced.isEmpty && plain.isNotEmpty && plain != 'NA');
        return playerController.isLyricsLoading.isTrue
            ? const Center(
                child: LoadingIndicator(),
              )
            : showPlain
                ? Center(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: padding,
                      child: Obx(
                        () => TextSelectionTheme(
                          data: Theme.of(context).textSelectionTheme,
                          child: SelectableText(
                            (playerController.lyrics["plainLyrics"] ?? "NA") ==
                                    "NA"
                                ? "lyricsNotAvailable".tr
                                : playerController.lyrics["plainLyrics"]
                                    .toString(),
                            textAlign: TextAlign.center,
                            style: playerController.isDesktopLyricsDialogOpen
                                ? Theme.of(context).textTheme.titleMedium!
                                : Theme.of(context)
                                    .textTheme
                                    .titleMedium!
                                    .copyWith(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  )
                : IgnorePointer(
                    child: LyricsReader(
                      padding: const EdgeInsets.only(left: 5, right: 5),
                      lyricUi: playerController.lyricUi,
                      position: playerController
                          .progressBarStatus.value.current.inMilliseconds,
                      model: LyricsModelBuilder.create()
                          .bindLyricToMain(synced)
                          .getModel(),
                      emptyBuilder: () => Center(
                        child: Text(
                          "syncedLyricsNotAvailable".tr,
                          style: playerController.isDesktopLyricsDialogOpen
                              ? Theme.of(context).textTheme.titleMedium!
                              : Theme.of(context)
                                  .textTheme
                                  .titleMedium!
                                  .copyWith(color: Colors.white),
                        ),
                      ),
                    ),
                  );
      },
    );
  }
}
