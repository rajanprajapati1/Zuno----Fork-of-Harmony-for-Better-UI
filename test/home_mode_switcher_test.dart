import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/ui/widgets/made_by_refresh.dart';

Future<void> _pullDown(WidgetTester tester, double distance) async {
  await tester.dragFrom(const Offset(150, 180), Offset(0, distance));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  for (final isMovies in [false, true]) {
    final currentMode = isMovies ? 'Movies' : 'Music';
    final otherMode = isMovies ? 'Music' : 'Movies';
    testWidgets('pulling down on $currentMode can switch to $otherMode',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.reset);

      var switches = 0;
      var settingsOpens = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MadeByRefresh(
              isMovies: isMovies,
              onSwitch: () => switches++,
              onSettings: () => settingsOpens++,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                children: const [Text('Home feed')],
              ),
            ),
          ),
        ),
      );

      await _pullDown(tester, 45);
      expect(find.text(otherMode), findsNothing);

      await _pullDown(tester, 185);
      expect(find.textContaining('Rajan'), findsNothing);
      expect(find.byTooltip('Refresh homepage'), findsNothing);
      final tiles = [
        for (final label in ['Music', 'Movies', 'Settings'])
          tester.getRect(find.widgetWithText(TextButton, label)),
      ];
      expect(tiles.first.left, 0);
      expect(tiles.last.right, 360);
      for (final tile in tiles) {
        expect(tile.top, 24);
        expect(tile.bottom, 92);
        expect(tile.width, closeTo(tiles.first.width, 0.01));
      }

      // Tapping the feed dismisses the panel.
      await tester.tapAt(const Offset(150, 300));
      await tester.pumpAndSettle();
      expect(find.text(otherMode), findsNothing);
      expect(switches, 0);

      await _pullDown(tester, 185);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(settingsOpens, 1);
      expect(switches, 0);
      expect(find.text('Settings'), findsNothing);

      await _pullDown(tester, 185);
      await tester.tap(find.text(otherMode));
      await tester.pumpAndSettle();
      expect(switches, 1);
      expect(find.text(otherMode), findsNothing);
    });
  }
}
