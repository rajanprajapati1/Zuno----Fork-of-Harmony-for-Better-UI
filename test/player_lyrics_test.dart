import 'package:flutter/material.dart';
import 'package:flutter_lyric/lyrics_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zuno/models/durationstate.dart';
import 'package:zuno/ui/player/components/lyrics_widget.dart';
import 'package:zuno/ui/player/player_controller.dart';

class _LyricsPlayer extends GetxController implements PlayerController {
  @override
  final lyrics = <String, dynamic>{
    'synced':
        '[00:00.00]First line\n[00:04.00]Second line\n[00:08.00]Last line',
    'plainLyrics': 'First line\nSecond line\nLast line',
  }.obs;
  @override
  final lyricsMode = 0.obs;
  @override
  final isLyricsLoading = false.obs;
  @override
  bool isDesktopLyricsDialogOpen = false;
  @override
  final buttonState = PlayButtonState.playing.obs;
  @override
  final progressBarStatus = ProgressBarState(
    current: Duration.zero,
    buffered: Duration.zero,
    total: const Duration(seconds: 12),
  ).obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
      'immersive lyrics follow seeks without reparsing and support plain text',
      (tester) async {
    final player = Get.put<PlayerController>(_LyricsPlayer());
    addTearDown(() => Get.reset());
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
          body: LyricsWidget(padding: EdgeInsets.zero, immersive: true)),
    ));
    await tester.pumpAndSettle();
    LyricsReader reader() =>
        tester.widget<LyricsReader>(find.byType(LyricsReader));
    final model = reader().model;
    player.progressBarStatus
        .update((state) => state!.current = const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(reader().model, same(model));
    expect(reader().position, 5000);
    expect(model!.getCurrentLine(reader().position), 1);
    player.lyricsMode.value = 1;
    await tester.pumpAndSettle();
    expect(find.byType(LyricsReader), findsNothing);
    expect(find.text('First line\nSecond line\nLast line'), findsOneWidget);
  });
}
