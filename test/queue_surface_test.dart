import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zuno/ui/player/player_controller.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/page_system_bars.dart';
import 'package:zuno/ui/widgets/up_next_queue.dart';

class _Player extends GetxController implements PlayerController {
  @override
  final isQueueLoopModeEnabled = false.obs;
  @override
  final isSleepTimerActive = false.obs;
  @override
  Future<void> toggleQueueLoopMode({bool showMessage = true}) async {
    isQueueLoopModeEnabled.toggle();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('compact queue keeps actions usable with accessibility settings',
      (tester) async {
    final player = Get.put<PlayerController>(_Player());
    addTearDown(Get.reset);
    for (final accessible in [false, true]) {
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            highContrast: accessible,
            disableAnimations: accessible,
            textScaler: TextScaler.linear(accessible ? 1.5 : 1),
          ),
          child: const PageSystemBars(
            child: Center(
              child: SizedBox(
                width: 320,
                child: PressScale(child: QueueActionsBar()),
              ),
            ),
          ),
        ),
      ));
      final bars = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.descendant(
              of: find.byType(PageSystemBars),
              matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>)));
      expect(bars.value.statusBarIconBrightness, Brightness.dark);
      expect(find.byType(BackdropFilter),
          accessible ? findsNothing : findsOneWidget);
      expect(find.byType(AnimatedScale),
          accessible ? findsNothing : findsOneWidget);
      final before = player.isQueueLoopModeEnabled.value;
      await tester.tap(find.byIcon(Icons.repeat_rounded));
      await tester.pumpAndSettle();
      expect(player.isQueueLoopModeEnabled.value, !before);
      expect(tester.takeException(), isNull);
    }
  });
}
