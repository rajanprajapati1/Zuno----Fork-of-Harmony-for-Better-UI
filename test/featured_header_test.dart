import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/ui/widgets/featured_header.dart';

void main() {
  testWidgets(
      'featured art collapses on a narrow screen and retains navigation',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 680);
    addTearDown(tester.view.reset);
    var plays = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: MediaQuery(
                data: const MediaQueryData(
                    size: Size(320, 680),
                    padding: EdgeInsets.only(top: 24),
                    textScaler: TextScaler.linear(1.3),
                    disableAnimations: true),
                child: CustomScrollView(slivers: [
                  FeaturedHeader(
                      title: 'Old Is Gold and other songs from the 1960s',
                      detail:
                          'A long description of the music and singers in this playlist.',
                      imageUrl: '',
                      meta: 'Playlist · 50 songs',
                      play: () => plays++,
                      shuffle: () {},
                      actions: const [Icon(Icons.ios_share_rounded)]),
                  const SliverToBoxAdapter(child: SizedBox(height: 1200)),
                ])))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    expect(plays, 1);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.arrow_back_rounded).hitTestable(), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded).hitTestable(), findsNothing);
  });
}
