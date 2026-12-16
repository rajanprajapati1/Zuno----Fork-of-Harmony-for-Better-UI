import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/ui/widgets/zuno_app_drawer.dart';

void main() {
  testWidgets('edge swipe reveals only icons and preserves page state',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    const page = Key('page');
    var visits = 0;
    await tester.pumpWidget(MaterialApp(
      home: ZunoSyncDrawerHost(
        drawer: ZunoAppDrawer(currentMode: 'music', onExplore: () => visits++),
        child: const Scaffold(key: page, body: SizedBox.expand()),
      ),
    ));
    final state = tester.state(find.byKey(page));
    Future<void> open() async {
      await tester.dragFrom(const Offset(4, 210), const Offset(110, 0));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(page)).dx, ZunoAppDrawer.railWidth);
      expect(find.byType(Text), findsNothing);
      expect(find.byTooltip('Music'), findsOneWidget);
      expect(find.byTooltip('Settings and privacy'), findsOneWidget);
    }

    await open();
    await tester.dragFrom(const Offset(140, 230), const Offset(-110, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(page)).dx, 0);
    await open();
    await tester.tap(find.byTooltip("What's new"));
    await tester.pumpAndSettle();
    expect(visits, 1);
    expect(tester.getTopLeft(find.byKey(page)).dx, 0);
    expect(tester.state(find.byKey(page)), same(state));
    await open();
    tester.view.physicalSize = const Size(740, 320);
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(38, 290), const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.logout_rounded).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
