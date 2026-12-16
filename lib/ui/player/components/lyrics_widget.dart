import 'package:flutter/material.dart';
import 'package:flutter_lyric/lyrics_reader.dart';
import 'package:get/get.dart';

import '../../widgets/loader.dart';
import '../player_controller.dart';

class _PlayerLyricsStyle extends UINetease {
  _PlayerLyricsStyle()
      : super(
            lyricAlign: LyricAlign.LEFT,
            bias: .38,
            lineGap: 20,
            defaultSize: 25,
            otherMainSize: 25,
            highlight: false);

  @override
  TextStyle getPlayingMainTextStyle() => const TextStyle(
      color: Colors.white,
      fontSize: 25,
      height: 1.18,
      fontWeight: FontWeight.w800);

  @override
  TextStyle getOtherMainTextStyle() =>
      getPlayingMainTextStyle().copyWith(color: Colors.white54);
}

class LyricsWidget extends StatelessWidget {
  final EdgeInsetsGeometry padding;
  final bool immersive;
  const LyricsWidget(
      {super.key, required this.padding, this.immersive = false});

  @override
  Widget build(BuildContext context) {
    final pc = Get.find<PlayerController>();
    final style = immersive ? _PlayerLyricsStyle() : pc.lyricUi;
    final text = Theme.of(context)
        .textTheme
        .titleMedium
        ?.copyWith(color: pc.isDesktopLyricsDialogOpen ? null : Colors.white);
    return Obx(() {
      if (pc.isLyricsLoading.value) {
        return const Center(child: LoadingIndicator(color: Colors.white));
      }
      final synced = pc.lyrics['synced']?.toString() ?? '';
      final plain = pc.lyrics['plainLyrics']?.toString() ?? '';
      final hasPlain = plain.isNotEmpty && plain != 'NA';
      if (pc.lyricsMode.value == 1 || synced.isEmpty) {
        if (!hasPlain)
          return Center(child: Text('lyricsNotAvailable'.tr, style: text));
        return SingleChildScrollView(
          padding: padding,
          physics: const BouncingScrollPhysics(),
          child: SelectableText(plain,
              textAlign: immersive ? TextAlign.start : TextAlign.center,
              style: immersive
                  ? style.getPlayingMainTextStyle().copyWith(height: 1.55)
                  : text),
        );
      }

      // Parse once per lyrics change. Position ticks only update the reader.
      final model =
          LyricsModelBuilder.create().bindLyricToMain(synced).getModel();
      return IgnorePointer(
        ignoring: !immersive,
        child: Obx(() => LyricsReader(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              lyricUi: style,
              playing: pc.buttonState.value == PlayButtonState.playing,
              position: pc.progressBarStatus.value.current.inMilliseconds,
              model: model,
              emptyBuilder: () => Center(
                  child: Text('syncedLyricsNotAvailable'.tr, style: text)),
            )),
      );
    });
  }
}
