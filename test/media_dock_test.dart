import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/ui/widgets/bottom_nav_bar.dart';
import 'package:zuno/ui/widgets/media_dock.dart';

void main() {
  const tabs = [
    MediaDockItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    MediaDockItem(Icons.search, Icons.search_rounded, 'Search'),
    MediaDockItem(Icons.library_books_outlined, Icons.library_books, 'Library'),
    MediaDockItem(Icons.history, Icons.history_rounded, 'Activity'),
  ];

  for (final count in [3, 4]) {
    testWidgets('Floating dock with $count tabs handles selection and keyboard',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var selected = 0;
      await tester.pumpWidget(MaterialApp(
        home: StatefulBuilder(
            builder: (context, update) => Scaffold(
                  extendBody: true,
                  bottomNavigationBar: MediaDock(
                    items: tabs.take(count).toList(),
                    selected: selected,
                    onSelect: (index) => update(() => selected = index),
                  ),
                )),
      ));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(DockGlass)),
          const Rect.fromLTWH(14, 570, 292, 62));
      await tester.tap(find.text(tabs[count - 1].label));
      await tester.pumpAndSettle();
      expect(selected, count - 1);
      expect(find.byIcon(tabs[selected].activeIcon), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(find.byType(DockGlass), findsNothing);
    });
  }
}
