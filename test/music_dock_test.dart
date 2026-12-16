import 'package:audio_service/audio_service.dart';
import 'package:get/get.dart';
import 'package:zuno/models/durationstate.dart';
import 'package:zuno/ui/player/player_controller.dart';
import 'package:zuno/ui/widgets/sliding_up_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/ui/widgets/bottom_nav_bar.dart';

class _Player extends GetxController implements PlayerController {
  @override
  final currentSong = Rxn<MediaItem>();
  @override
  final buttonState = PlayButtonState.paused.obs;
  @override
  final progressBarStatus = ProgressBarState(
          current: Duration.zero, buffered: Duration.zero, total: Duration.zero)
      .obs;
  @override
  PanelController playerPanelController = PanelController();
  @override
  void playPause() => buttonState.value = PlayButtonState.playing;
  @override
  Future<void> next() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
      'scroll collapses the player between Home and Search and reverses',
      (tester) async {
    final controller = Get.put<PlayerController>(_Player());
    addTearDown(() => Get.reset());
    int? selected;
    const player = Key('player');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
            width: 320,
            child: MusicDock(
              enabled: true,
              selected: 0,
              onSelect: (index) => selected = index,
              reduceMotion: false,
              player: const DockPlayer(key: player),
              child: ListView(children: [
                SizedBox(
                    height: 120,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: const [SizedBox(width: 1000)],
                    )),
                const SizedBox(height: 2000),
              ]),
            )),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Not Playing'), findsOneWidget);
    controller.currentSong.value =
        const MediaItem(id: '1', title: 'A long track title', artist: 'Artist');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Next'), findsOneWidget);
    final expanded = tester.getRect(find.byKey(player));
    await tester.dragFrom(const Offset(200, 60), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(player)), expanded);
    await tester.dragFrom(const Offset(160, 400), const Offset(0, -180));
    await tester.pumpAndSettle();
    final compact = tester.getRect(find.byKey(player));
    expect(compact.center.dx, expanded.center.dx);
    expect(compact.top, greaterThan(expanded.top));
    expect(compact.width, lessThan(expanded.width));
    expect(find.text('library'), findsNothing);
    expect(find.byTooltip('Next'), findsNothing);
    await tester.tap(find.byTooltip('Play'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Pause'), findsOneWidget);
    await tester.dragFrom(const Offset(160, 220), const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(player)), expanded);
    await tester.dragFrom(const Offset(160, 400), const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tapAt(Offset(280, compact.center.dy));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(find.text('library'), findsOneWidget);
  });
}
